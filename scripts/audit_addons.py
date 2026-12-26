#!/usr/bin/env python3
"""
Read-only offline audit for Elder Scrolls Online (ESO) AddOns and SavedVariables.

Reads .txt / .addon manifests directly from disk (outside ESO's Lua sandbox) to:
  1. Compute exact transitive library usage (Required vs Optional-only vs Unused,
     including dead library-only dependency chains).
  2. Flag missing or below-minimum required dependencies and misplaced nested folders.
  3. Audit live/SavedVariables for orphaned .lua files, top disk usage / bloat, and
     non-.lua backup or sync clutter.

Never modifies or deletes any files.
"""

from __future__ import annotations

import argparse
from collections import deque
from dataclasses import asdict, dataclass, field
import json
import os
from pathlib import Path
import platform
import re
import sys
import textwrap
from typing import Any


HEADER_RE = re.compile(r"^\s*##\s*([A-Za-z0-9_]+)\s*:\s*(.*?)\s*$")
TOP_LEVEL_LUA_VAR_RE = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)\s*=")
MANIFEST_SIGNATURE_RE = re.compile(
    r"^\s*##\s*(?:Title|APIVersion|Author|Version|AddOnVersion|IsLibrary|DependsOn|OptionalDependsOn|SavedVariables)\s*:",
    re.IGNORECASE | re.MULTILINE,
)
COLOR_TAG_RE = re.compile(r"\|[cC][0-9a-fA-F]{6,8}|\|[rR]")
DEP_NAME_RE = re.compile(r"^([^<>=\s(]+)")
MIN_VER_RE = re.compile(r">=\s*(\d+)")
MAX_VER_RE = re.compile(r"<=\s*(\d+)")
SYNC_CLUTTER_RE = re.compile(
    r"(?:-\s*copy|\(\d+\)|-desktop-|-laptop-|\.bak$|\.old$|\.tmp$)",
    re.IGNORECASE,
)


@dataclass
class DepSpec:
    name: str
    raw: str
    min_version: int | None = None
    max_version: int | None = None


@dataclass
class AddOnManifest:
    folder: str
    manifest_path: str
    title: str
    version: str = ""
    addon_version: int | None = None
    api_version: str = ""
    is_library: bool = False
    is_library_explicit: bool = False
    is_bundled: bool = False
    parent_folder: str | None = None
    rel_dir: str = ""
    depends_on: list[DepSpec] = field(default_factory=list)
    optional_depends_on: list[DepSpec] = field(default_factory=list)
    saved_variables: list[str] = field(default_factory=list)


def default_addons_dir() -> Path:
    """Match scripts/deploy_steam_eso_addons.sh path resolution."""
    env_override = os.environ.get("ESO_ADDONS_DIR") or os.environ.get("ESO_ADDONS")
    if env_override:
        return Path(env_override).expanduser()

    system = platform.system()
    if system == "Darwin":
        return Path.home() / "Documents" / "Elder Scrolls Online" / "live" / "AddOns"
    if system == "Windows" or os.name == "nt":
        win_home = Path(os.environ.get("USERPROFILE") or str(Path.home()))
        return win_home / "Documents" / "Elder Scrolls Online" / "live" / "AddOns"
    return (
        Path.home()
        / ".steam"
        / "steam"
        / "steamapps"
        / "compatdata"
        / "306130"
        / "pfx"
        / "drive_c"
        / "users"
        / "steamuser"
        / "Documents"
        / "Elder Scrolls Online"
        / "live"
        / "AddOns"
    )


def strip_eso_colors(text: str) -> str:
    return COLOR_TAG_RE.sub("", text or "").strip()


def parse_dep_token(token: str) -> DepSpec | None:
    token = token.strip()
    if not token:
        return None
    m_name = DEP_NAME_RE.match(token)
    if not m_name:
        return None
    name = m_name.group(1).strip()
    if not name:
        return None
    m_min = MIN_VER_RE.search(token)
    m_max = MAX_VER_RE.search(token)
    return DepSpec(
        name=name,
        raw=token,
        min_version=int(m_min.group(1)) if m_min else None,
        max_version=int(m_max.group(1)) if m_max else None,
    )


def is_eso_manifest_file(path: Path) -> bool:
    """Verify a .txt / .addon file contains at least one ESO ## header."""
    try:
        text = path.read_text(encoding="utf-8-sig", errors="replace")
    except OSError:
        return False
    return bool(MANIFEST_SIGNATURE_RE.search(text))


def find_manifest(folder_dir: Path, allow_generic_manifest: bool = True) -> Path | None:
    """Locate <Folder>.txt, <Folder>.addon, or (at top level) manifest.txt."""
    folder_name = folder_dir.name
    preferred = [
        f"{folder_name}.txt",
        f"{folder_name}.addon",
    ]
    if allow_generic_manifest:
        preferred.append("manifest.txt")

    for filename in preferred:
        candidate = folder_dir / filename
        if candidate.is_file() and is_eso_manifest_file(candidate):
            return candidate

    lower_targets = {name.lower(): idx for idx, name in enumerate(preferred)}
    matches: list[tuple[int, Path]] = []
    try:
        for entry in folder_dir.iterdir():
            if entry.is_file():
                rank = lower_targets.get(entry.name.lower())
                if rank is not None and is_eso_manifest_file(entry):
                    matches.append((rank, entry))
    except OSError:
        return None
    if matches:
        matches.sort(key=lambda item: item[0])
        return matches[0][1]
    return None


def discover_nested_manifests(
    root_dir: Path,
    addons_dir: Path,
    max_depth: int = 4,
) -> list[tuple[Path, Path]]:
    """
    Find nested sub-addon / bundled library manifests under a top-level AddOns folder.

    ESO loads nested manifests such as:
      - CombatMetrics/CombatMetricsFightData/CombatMetricsFightData.txt (depth 2)
      - EssentialHousingTools/HousingHub/HousingHub.txt (depth 2)
      - MasterMerchant/libs/LibGuildStore/LibGuildStore.txt (depth 3)
    """
    found: list[tuple[Path, Path]] = []
    queue: deque[tuple[Path, int]] = deque([(root_dir, 1)])
    while queue:
        cur, depth = queue.popleft()
        if depth >= max_depth:
            continue
        try:
            children = sorted(cur.iterdir(), key=lambda p: p.name.lower())
        except OSError:
            continue
        for child in children:
            if not child.is_dir() or child.name.startswith("."):
                continue
            manifest = find_manifest(child, allow_generic_manifest=False)
            if manifest is not None:
                found.append((child, manifest))
            if depth + 1 < max_depth:
                queue.append((child, depth + 1))
    return found


def parse_manifest(
    folder_name: str,
    manifest_path: Path,
    *,
    is_bundled: bool = False,
    parent_folder: str | None = None,
    rel_dir: str = "",
) -> AddOnManifest:
    text = manifest_path.read_text(encoding="utf-8-sig", errors="replace")
    headers: dict[str, list[str]] = {}
    for line in text.splitlines():
        m = HEADER_RE.match(line)
        if not m:
            continue
        key = m.group(1).lower()
        val = m.group(2).strip()
        if val:
            headers.setdefault(key, []).append(val)

    raw_title = headers.get("title", [""])[0]
    title = strip_eso_colors(raw_title) or folder_name
    version = headers.get("version", [""])[0]
    api_version = " ".join(headers.get("apiversion", []))

    addon_version: int | None = None
    raw_addon_ver = headers.get("addonversion", [""])[0]
    if raw_addon_ver:
        m_int = re.match(r"^\d+", raw_addon_ver)
        if m_int:
            addon_version = int(m_int.group(0))

    is_lib_vals = headers.get("islibrary")
    if is_lib_vals is not None:
        is_library = is_lib_vals[-1].strip().lower() in ("true", "1", "yes")
        is_library_explicit = True
    else:
        is_library = folder_name.lower().startswith("lib")
        is_library_explicit = False

    def collect_deps(keys: tuple[str, ...]) -> list[DepSpec]:
        seen: dict[str, DepSpec] = {}
        order: list[str] = []
        for k in keys:
            for line_val in headers.get(k, []):
                for tok in line_val.split():
                    spec = parse_dep_token(tok)
                    if not spec:
                        continue
                    lk = spec.name.lower()
                    if lk not in seen:
                        seen[lk] = spec
                        order.append(lk)
                    else:
                        # Keep stricter min_version if declared twice.
                        prev = seen[lk]
                        if spec.min_version is not None and (
                            prev.min_version is None or spec.min_version > prev.min_version
                        ):
                            prev.min_version = spec.min_version
        return [seen[k] for k in order]

    depends_on = collect_deps(("dependson", "pcdependson"))
    optional_depends_on = collect_deps(("optionaldependson", "pcoptionaldependson"))

    saved_vars: list[str] = []
    for line_val in headers.get("savedvariables", []):
        for tok in line_val.split():
            if tok and tok not in saved_vars:
                saved_vars.append(tok)

    return AddOnManifest(
        folder=folder_name,
        manifest_path=str(manifest_path),
        title=title,
        version=version,
        addon_version=addon_version,
        api_version=api_version,
        is_library=is_library,
        is_library_explicit=is_library_explicit,
        is_bundled=is_bundled,
        parent_folder=parent_folder,
        rel_dir=rel_dir or folder_name,
        depends_on=depends_on,
        optional_depends_on=optional_depends_on,
        saved_variables=saved_vars,
    )


def scan_addons(addons_dir: Path) -> tuple[dict[str, AddOnManifest], list[dict[str, Any]]]:
    addons: dict[str, AddOnManifest] = {}
    seen_lower: dict[str, str] = {}
    misplaced: list[dict[str, Any]] = []
    nested_candidates: list[tuple[Path, Path, str, bool]] = []

    for entry in sorted(addons_dir.iterdir(), key=lambda p: p.name.lower()):
        if not entry.is_dir() or entry.name.startswith("."):
            continue
        manifest = find_manifest(entry, allow_generic_manifest=True)
        nested = discover_nested_manifests(entry, addons_dir)
        if manifest is None:
            misplaced.append(
                {
                    "folder": entry.name,
                    "nested_manifests": [
                        str(m.relative_to(addons_dir)).replace("\\", "/")
                        for _, m in nested
                    ],
                }
            )
            for child_dir, child_manifest in nested:
                nested_candidates.append((child_dir, child_manifest, entry.name, False))
            continue

        addons[entry.name] = parse_manifest(entry.name, manifest, rel_dir=entry.name)
        seen_lower[entry.name.lower()] = entry.name
        for child_dir, child_manifest in nested:
            nested_candidates.append((child_dir, child_manifest, entry.name, True))

    # Register nested sub-addons / bundled libraries without overriding top-level standalone copies.
    for child_dir, child_manifest, parent_name, parent_has_manifest in nested_candidates:
        rel_dir = str(child_dir.relative_to(addons_dir)).replace("\\", "/")
        parsed = parse_manifest(
            child_dir.name,
            child_manifest,
            is_bundled=parent_has_manifest,
            parent_folder=parent_name,
            rel_dir=rel_dir,
        )
        key_lower = child_dir.name.lower()
        if key_lower not in seen_lower:
            addons[child_dir.name] = parsed
            seen_lower[key_lower] = child_dir.name
        else:
            existing = addons[seen_lower[key_lower]]
            # Preserve top-level entry; merge any extra SavedVariables names from bundled copy.
            for sv in parsed.saved_variables:
                if sv not in existing.saved_variables:
                    existing.saved_variables.append(sv)
            if (
                parsed.addon_version is not None
                and (existing.addon_version is None or parsed.addon_version > existing.addon_version)
            ):
                existing.addon_version = parsed.addon_version

    return addons, misplaced


def analyze_dependencies(addons: dict[str, AddOnManifest]) -> dict[str, Any]:
    by_lower: dict[str, str] = {name.lower(): name for name in addons}

    req_edges: dict[str, list[str]] = {name: [] for name in addons}
    opt_edges: dict[str, list[str]] = {name: [] for name in addons}
    required_by: dict[str, list[str]] = {name: [] for name in addons}
    optional_by: dict[str, list[str]] = {name: [] for name in addons}
    broken_deps: list[dict[str, Any]] = []

    for name, manifest in sorted(addons.items(), key=lambda kv: kv[0].lower()):
        for dep in manifest.depends_on:
            target = by_lower.get(dep.name.lower())
            if target is None:
                broken_deps.append(
                    {
                        "addon": name,
                        "dependency": dep.name,
                        "reason": "missing",
                        "min_version": dep.min_version,
                        "installed_version": None,
                    }
                )
            else:
                req_edges[name].append(target)
                required_by[target].append(name)
                target_manifest = addons[target]
                if (
                    dep.min_version is not None
                    and target_manifest.addon_version is not None
                    and target_manifest.addon_version < dep.min_version
                ):
                    broken_deps.append(
                        {
                            "addon": name,
                            "dependency": target,
                            "reason": "version_too_low",
                            "min_version": dep.min_version,
                            "installed_version": target_manifest.addon_version,
                        }
                    )

        for dep in manifest.optional_depends_on:
            target = by_lower.get(dep.name.lower())
            if target is not None:
                opt_edges[name].append(target)
                optional_by[target].append(name)

    roots = sorted(
        (name for name, m in addons.items() if not m.is_library),
        key=str.lower,
    )

    # Pass 1: required-only reachability from non-library add-ons.
    required_reachable: set[str] = set(roots)
    q: deque[str] = deque(roots)
    while q:
        cur = q.popleft()
        for nxt in req_edges[cur]:
            if nxt not in required_reachable:
                required_reachable.add(nxt)
                q.append(nxt)

    # Pass 2: combined (required + optional) reachability from non-library add-ons.
    all_reachable: set[str] = set(roots)
    q = deque(roots)
    while q:
        cur = q.popleft()
        for nxt in req_edges[cur] + opt_edges[cur]:
            if nxt not in all_reachable:
                all_reachable.add(nxt)
                q.append(nxt)

    libraries = sorted(
        (name for name, m in addons.items() if m.is_library),
        key=str.lower,
    )

    required_libs: list[dict[str, Any]] = []
    optional_only_libs: list[dict[str, Any]] = []
    unused_libs: list[dict[str, Any]] = []

    for lib in libraries:
        m = addons[lib]
        req_users = sorted(required_by[lib], key=str.lower)
        opt_users = sorted(optional_by[lib], key=str.lower)
        entry = {
            "folder": lib,
            "title": m.title,
            "version": m.version,
            "is_library_explicit": m.is_library_explicit,
            "is_bundled": m.is_bundled,
            "parent_folder": m.parent_folder,
            "rel_dir": m.rel_dir,
            "required_by": req_users,
            "optional_by": opt_users,
        }
        if lib in required_reachable:
            required_libs.append(entry)
        elif lib in all_reachable:
            optional_only_libs.append(entry)
        elif not m.is_bundled:
            # Never flag libraries bundled inside a parent add-on folder as standalone deletion candidates.
            dead_refs = sorted(
                {u for u in (req_users + opt_users) if u not in all_reachable},
                key=str.lower,
            )
            entry["referenced_by_unused"] = dead_refs
            unused_libs.append(entry)

    bundled_count = sum(1 for m in addons.values() if m.is_bundled)

    return {
        "addon_count": len(roots),
        "library_count": len(libraries),
        "bundled_count": bundled_count,
        "required_libraries": required_libs,
        "optional_only_libraries": optional_only_libs,
        "unused_libraries": unused_libs,
        "broken_dependencies": broken_deps,
    }


def detect_top_level_lua_globals(lua_path: Path, limit: int = 5) -> list[str]:
    """Scan column-0 assignments in a SavedVariables .lua file to find top-level table names."""
    found: list[str] = []
    try:
        with lua_path.open("r", encoding="utf-8-sig", errors="replace") as f:
            for line in f:
                if not line:
                    continue
                first = line[0]
                if not (first.isalpha() or first == "_"):
                    continue
                m = TOP_LEVEL_LUA_VAR_RE.match(line)
                if m:
                    name = m.group(1)
                    if name not in found:
                        found.append(name)
                        if len(found) >= limit:
                            break
    except OSError:
        return []
    return found


def format_owner_label(manifest: AddOnManifest) -> str:
    if manifest.parent_folder and manifest.parent_folder.lower() != manifest.folder.lower():
        return f"{manifest.parent_folder} ({manifest.folder})"
    return manifest.folder


def audit_saved_variables(
    savedvars_dir: Path,
    addons: dict[str, AddOnManifest],
    top_n: int = 10,
    bloat_mb: float = 10.0,
) -> dict[str, Any]:
    if not savedvars_dir.is_dir():
        return {
            "exists": False,
            "path": str(savedvars_dir),
            "total_lua_files": 0,
            "total_bytes": 0,
            "total_mb": 0.0,
            "orphans": [],
            "orphan_bytes": 0,
            "orphan_mb": 0.0,
            "largest": [],
            "clutter": [],
        }

    owner_by_folder: dict[str, AddOnManifest] = {}
    owner_by_sv: dict[str, AddOnManifest] = {}
    known_stems: set[str] = set()
    for folder, manifest in addons.items():
        fl = folder.lower()
        owner_by_folder[fl] = manifest
        known_stems.add(fl)
        for sv in manifest.saved_variables:
            svl = sv.lower()
            owner_by_sv.setdefault(svl, manifest)
            known_stems.add(svl)

    lua_entries: list[dict[str, Any]] = []
    orphans: list[dict[str, Any]] = []
    clutter: list[dict[str, Any]] = []
    total_bytes = 0
    orphan_bytes = 0

    for entry in sorted(savedvars_dir.iterdir(), key=lambda p: p.name.lower()):
        if not entry.is_file():
            continue
        try:
            size = entry.stat().st_size
        except OSError:
            size = 0
        mb = round(size / (1024 * 1024), 3)

        if entry.suffix.lower() != ".lua":
            clutter.append({"name": entry.name, "bytes": size, "mb": mb})
            continue

        total_bytes += size
        stem_lower = entry.stem.lower()
        is_builtin = stem_lower.startswith("zo_")
        is_orphan = (not is_builtin) and (stem_lower not in known_stems)
        looks_like_sync = bool(SYNC_CLUTTER_RE.search(entry.name))

        owner: str | None = None
        owner_confirmed = False
        owner_source = "unconfirmed"
        detected_globals: list[str] = []

        if is_builtin:
            owner = "ESO Built-in"
            owner_confirmed = True
            owner_source = "builtin"
        elif stem_lower in owner_by_folder:
            owner = format_owner_label(owner_by_folder[stem_lower])
            owner_confirmed = True
            owner_source = "manifest_folder"
        elif stem_lower in owner_by_sv:
            owner = format_owner_label(owner_by_sv[stem_lower])
            owner_confirmed = True
            owner_source = "manifest_savedvars"
        else:
            # Unconfirmed / orphan: peek at top-level Lua globals as a hint only.
            detected_globals = detect_top_level_lua_globals(entry)

        item = {
            "name": entry.name,
            "bytes": size,
            "mb": mb,
            "is_builtin": is_builtin,
            "is_orphan": is_orphan,
            "is_bloated": mb >= bloat_mb,
            "sync_suspect": looks_like_sync,
            "owner": owner,
            "owner_confirmed": owner_confirmed,
            "owner_source": owner_source,
            "detected_globals": detected_globals,
        }
        lua_entries.append(item)
        if is_orphan:
            orphan_bytes += size
            orphans.append(item)

    orphans.sort(key=lambda x: (-x["bytes"], x["name"].lower()))
    largest = sorted(lua_entries, key=lambda x: (-x["bytes"], x["name"].lower()))[: max(0, top_n)]
    clutter.sort(key=lambda x: (-x["bytes"], x["name"].lower()))

    return {
        "exists": True,
        "path": str(savedvars_dir),
        "total_lua_files": len(lua_entries),
        "total_bytes": total_bytes,
        "total_mb": round(total_bytes / (1024 * 1024), 3),
        "orphans": orphans,
        "orphan_bytes": orphan_bytes,
        "orphan_mb": round(orphan_bytes / (1024 * 1024), 3),
        "largest": largest,
        "clutter": clutter,
    }


def run_audit(
    addons_dir: Path,
    savedvars_dir: Path | None = None,
    top_n: int = 10,
    bloat_mb: float = 10.0,
) -> dict[str, Any]:
    sv_dir = savedvars_dir if savedvars_dir is not None else (addons_dir.parent / "SavedVariables")
    addons, misplaced = scan_addons(addons_dir)
    deps = analyze_dependencies(addons)
    sv = audit_saved_variables(sv_dir, addons, top_n=top_n, bloat_mb=bloat_mb)
    return {
        "addons_dir": str(addons_dir),
        "savedvars_dir": str(sv_dir),
        "misplaced_folders": misplaced,
        "dependencies": deps,
        "saved_variables": sv,
    }


class Palette:
    """Catppuccin Mocha ANSI accents matching scripts/lib/mocha.sh."""

    def __init__(self, enabled: bool) -> None:
        if enabled:
            self.rst = "\033[0m"
            self.mauve = "\033[38;2;203;166;247m"
            self.blue = "\033[38;2;137;180;250m"
            self.green = "\033[38;2;166;227;161m"
            self.peach = "\033[38;2;250;179;135m"
            self.red = "\033[38;2;243;139;168m"
            self.yellow = "\033[38;2;249;226;175m"
            self.sub = "\033[38;2;166;173;200m"
            self.text = "\033[38;2;205;214;244m"
        else:
            self.rst = ""
            self.mauve = self.blue = self.green = self.peach = ""
            self.red = self.yellow = self.sub = self.text = ""


def should_use_color(no_color_flag: bool) -> bool:
    if no_color_flag or os.environ.get("NO_COLOR"):
        return False
    if sys.stdout.isatty():
        return True
    fc = os.environ.get("FORCE_COLOR", "")
    return bool(fc) and fc != "0"


def fmt_size(num_bytes: int) -> str:
    if num_bytes >= 1024 * 1024:
        return f"{num_bytes / (1024 * 1024):.2f} MB"
    if num_bytes >= 1024:
        return f"{num_bytes / 1024:.1f} KB"
    return f"{num_bytes} B"


def format_wrapped_list(
    prefix: str,
    items: list[str],
    *,
    width: int = 92,
    continuation_indent: str = "      ",
) -> list[str]:
    joined = ", ".join(items)
    if len(prefix) + len(joined) <= width:
        return [f"{prefix}{joined}"]
    wrapped = textwrap.wrap(
        joined,
        width=max(24, width - len(continuation_indent)),
        break_long_words=False,
        break_on_hyphens=False,
    )
    if not wrapped:
        return [prefix.rstrip()]
    lines = [f"{prefix}{wrapped[0]}"]
    for part in wrapped[1:]:
        lines.append(f"{continuation_indent}{part}")
    return lines


def print_report(
    result: dict[str, Any],
    section: str = "all",
    show_used: bool = False,
    bloat_mb: float = 10.0,
    use_color: bool = False,
) -> None:
    c = Palette(use_color)
    deps = result["dependencies"]
    sv = result["saved_variables"]
    misplaced = result["misplaced_folders"]

    rule = f"{c.mauve}{'─' * 56}{c.rst}"
    print(rule)
    print(f"{c.mauve}  ▶  {c.text}ESO Add-On & SavedVariables Audit{c.rst}")
    print(f"     {c.sub}AddOns:         {result['addons_dir']}{c.rst}")
    print(f"     {c.sub}SavedVariables: {result['savedvars_dir']}{c.rst}")
    bundled_note = (
        f" {c.sub}(including {c.peach}{deps['bundled_count']}{c.sub} bundled sub-module(s)){c.rst}"
        if deps.get("bundled_count", 0) > 0
        else ""
    )
    print(
        f"     {c.sub}Found {c.peach}{deps['addon_count']}{c.sub} add-on(s) and "
        f"{c.peach}{deps['library_count']}{c.sub} library/libraries{c.rst}{bundled_note}"
    )
    print(rule)

    if section in ("all", "libs"):
        unused = deps["unused_libraries"]
        opt_only = deps["optional_only_libraries"]
        req_libs = deps["required_libraries"]

        print(f"\n{c.yellow}Unused Libraries ({len(unused)}){c.rst}")
        print(f"{c.sub}  Not referenced by any installed add-on via DependsOn or OptionalDependsOn.{c.rst}")
        if not unused:
            print(f"  {c.green}✔ None.{c.rst}")
        else:
            for lib in unused:
                notes: list[str] = []
                if not lib["is_library_explicit"]:
                    notes.append("inferred ^Lib")
                if lib.get("referenced_by_unused"):
                    refs = ", ".join(lib["referenced_by_unused"])
                    notes.append(f"only referenced by unused lib(s): {refs}")
                suffix = f" {c.sub}({'; '.join(notes)}){c.rst}" if notes else ""
                print(f"  {c.yellow}- {lib['folder']}{c.rst}{suffix}")

        print(f"\n{c.blue}Optional-Only Libraries ({len(opt_only)}){c.rst}")
        print(f"{c.sub}  Used only through OptionalDependsOn (safe to keep if you want optional features).{c.rst}")
        if not opt_only:
            print(f"  {c.sub}(none){c.rst}")
        else:
            for lib in opt_only:
                users = lib["optional_by"] + lib["required_by"]
                via_items = users if users else ["transitive optional"]
                plain_prefix = f"  - {lib['folder']} <- "
                wrapped = format_wrapped_list(plain_prefix, via_items)
                first_tail = wrapped[0][len(plain_prefix):]
                print(f"  {c.blue}- {lib['folder']}{c.rst} {c.sub}<- {first_tail}{c.rst}")
                for cont in wrapped[1:]:
                    print(f"{c.sub}{cont}{c.rst}")

        if show_used:
            print(f"\n{c.green}Required Libraries ({len(req_libs)}){c.rst}")
            if not req_libs:
                print(f"  {c.sub}(none){c.rst}")
            else:
                for lib in req_libs:
                    entries = list(lib["required_by"])
                    if lib["optional_by"]:
                        entries.append(f"opt: {', '.join(lib['optional_by'])}")
                    plain_prefix = f"  - {lib['folder']} <- "
                    wrapped = format_wrapped_list(plain_prefix, entries)
                    first_tail = wrapped[0][len(plain_prefix):]
                    print(f"  {c.green}- {lib['folder']}{c.rst} {c.sub}<- {first_tail}{c.rst}")
                    for cont in wrapped[1:]:
                        print(f"{c.sub}{cont}{c.rst}")

    if section in ("all", "deps"):
        broken = deps["broken_dependencies"]
        print(f"\n{c.red}Broken Required Dependencies ({len(broken)}){c.rst}")
        if not broken:
            print(f"  {c.green}✔ None detected.{c.rst}")
        else:
            for item in broken:
                if item["reason"] == "missing":
                    min_s = f">={item['min_version']}" if item["min_version"] is not None else ""
                    print(
                        f"  {c.red}- {item['addon']}{c.rst} requires missing "
                        f"{c.peach}{item['dependency']}{min_s}{c.rst}"
                    )
                else:
                    print(
                        f"  {c.red}- {item['addon']}{c.rst} requires "
                        f"{c.peach}{item['dependency']}>={item['min_version']}{c.rst} "
                        f"{c.sub}(installed: {item['installed_version']}){c.rst}"
                    )

        if misplaced:
            print(f"\n{c.yellow}Folders Without Top-Level Manifest ({len(misplaced)}){c.rst}")
            for mp in misplaced:
                folder = mp["folder"]
                nested = mp["nested_manifests"]
                prefix = f"{folder}/"
                if nested:
                    count = len(nested)
                    noun = "manifest" if count == 1 else "manifests"
                    # Single direct child manifest (Folder/Sub/Sub.txt) often means double-extracted zip.
                    is_possible_double_zip = count == 1 and nested[0].count("/") == 2
                    if is_possible_double_zip:
                        note = f"{c.red}({count} nested {noun} — possible double-extracted zip){c.rst}"
                    else:
                        note = f"{c.blue}({count} nested {noun} loaded){c.rst}"
                    print(f"  {c.yellow}- {folder}/{c.rst}  {note}")
                    for rel_manifest in nested:
                        short_path = (
                            rel_manifest[len(prefix):]
                            if rel_manifest.startswith(prefix)
                            else rel_manifest
                        )
                        print(f"      {c.sub}• {short_path}{c.rst}")
                else:
                    print(f"  {c.yellow}- {folder}/{c.rst}  {c.sub}(no manifest found){c.rst}")

    if section in ("all", "savedvars"):
        print(f"\n{c.mauve}SavedVariables Audit{c.rst}")
        if not sv["exists"]:
            print(f"  {c.sub}SavedVariables directory not found: {sv['path']}{c.rst}")
        else:
            print(
                f"  {c.sub}Total: {c.peach}{sv['total_lua_files']}{c.sub} .lua file(s), "
                f"{c.peach}{fmt_size(sv['total_bytes'])}{c.rst}"
            )
            def format_sv_owner(item: dict[str, Any]) -> str:
                if item.get("owner_confirmed") and item.get("owner"):
                    return f"{c.sub}<- {item['owner']}{c.rst}"
                globs = item.get("detected_globals") or []
                if globs:
                    shown = ", ".join(globs[:2]) + ("…" if len(globs) > 2 else "")
                    return f"{c.yellow}<- unconfirmed{c.rst} {c.sub}(vars: {shown}){c.rst}"
                return f"{c.yellow}<- unconfirmed{c.rst}"

            orphans = sv["orphans"]
            print(
                f"\n  {c.yellow}Orphaned SavedVariables ({len(orphans)}, "
                f"{fmt_size(sv['orphan_bytes'])} reclaimable){c.rst}"
            )
            if not orphans:
                print(f"    {c.green}✔ None.{c.rst}")
            else:
                for item in orphans:
                    tag = f"  {c.red}[sync/backup?]{c.rst}" if item["sync_suspect"] else ""
                    print(
                        f"    {c.yellow}- {item['name']:<40}{c.rst} {fmt_size(item['bytes']):>10}"
                        f"  {format_sv_owner(item)}{tag}"
                    )

            largest = sv["largest"]
            print(f"\n  {c.blue}Largest SavedVariables (top {len(largest)}, bloat >= {bloat_mb:g} MB){c.rst}")
            for item in largest:
                tags: list[str] = []
                if item["is_bloated"]:
                    tags.append("BLOAT")
                if item["is_orphan"]:
                    tags.append("orphan")
                if item["is_builtin"]:
                    tags.append("ZOS")
                color = c.red if item["is_bloated"] else (c.yellow if item["is_orphan"] else c.text)
                tag_str = f"  {c.sub}[{', '.join(tags)}]{c.rst}" if tags else ""
                print(
                    f"    {color}{item['name']:<42}{c.rst} {fmt_size(item['bytes']):>10}"
                    f"  {format_sv_owner(item)}{tag_str}"
                )

            clutter = sv["clutter"]
            if clutter:
                print(f"\n  {c.yellow}Non-.lua Clutter ({len(clutter)}){c.rst}")
                for item in clutter:
                    print(f"    {c.yellow}- {item['name']:<40}{c.rst} {fmt_size(item['bytes']):>10}")

    print(f"\n{rule}")


def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(
        description="Read-only audit of ESO AddOns (unused libraries, missing deps) and SavedVariables (orphans, bloat)."
    )
    ap.add_argument(
        "--addons-dir",
        type=Path,
        default=None,
        help="Path to ESO live/AddOns (defaults to ESO_ADDONS_DIR / ESO_ADDONS / OS default).",
    )
    ap.add_argument(
        "--savedvars-dir",
        type=Path,
        default=None,
        help="Path to ESO live/SavedVariables (defaults to <addons-dir>/../SavedVariables).",
    )
    ap.add_argument(
        "--section",
        choices=("all", "libs", "deps", "savedvars"),
        default="all",
        help="Limit output to a single audit section (default: all).",
    )
    ap.add_argument(
        "--top",
        type=int,
        default=10,
        help="Number of largest SavedVariables files to show (default: 10).",
    )
    ap.add_argument(
        "--bloat-mb",
        type=float,
        default=10.0,
        help="Highlight SavedVariables files at or above this size in MB (default: 10.0).",
    )
    ap.add_argument(
        "--show-used",
        action="store_true",
        help="Also list all required libraries with their reverse dependencies.",
    )
    ap.add_argument(
        "--json",
        action="store_true",
        help="Emit machine-readable JSON instead of the formatted report.",
    )
    ap.add_argument(
        "--no-color",
        action="store_true",
        help="Disable ANSI colors.",
    )
    return ap


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    addons_dir = (args.addons_dir or default_addons_dir()).expanduser().resolve()
    savedvars_dir = args.savedvars_dir.expanduser().resolve() if args.savedvars_dir else None

    if not addons_dir.is_dir():
        print(
            f"Error: ESO AddOns directory not found: {addons_dir}\n"
            "Pass --addons-dir PATH or set ESO_ADDONS_DIR.",
            file=sys.stderr,
        )
        return 2

    result = run_audit(
        addons_dir=addons_dir,
        savedvars_dir=savedvars_dir,
        top_n=args.top,
        bloat_mb=args.bloat_mb,
    )

    if args.json:
        print(json.dumps(result, indent=2))
        return 0

    print_report(
        result,
        section=args.section,
        show_used=args.show_used,
        bloat_mb=args.bloat_mb,
        use_color=should_use_color(args.no_color),
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
