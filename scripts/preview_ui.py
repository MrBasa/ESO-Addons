#!/usr/bin/env python3
"""Offline ESO Add-on XML Geometry Auditor & Interactive Web UI Previewer.

Stdlib-only Python 3 tool that:
  1. Parses the 5 real XML layout files in the ESO-Addons repo:
       - BasaTools/BasaTools.xml
       - BasaTools/BasaToolsLootTrack.xml
       - MaterialWorld/MaterialWorld.xml
       - PortAuthority/PortAuthority.xml
       - DungeonDash/DungeonDash.xml
  2. Resolves anchor geometry at target container dimensions and reports
     layout overflows, overlaps, clipped widths, and missing chrome.
  3. Generates a self-contained offline HTML preview studio at
     dist/ui-preview/index.html (zero external CDN requests) so you can
     visually review Current vs. Proposed layouts, drag-resize windows,
     and tune the suite theme palette without launching ESO.

Usage:
  python3 scripts/preview_ui.py                         # build dist/ui-preview/index.html
  python3 scripts/preview_ui.py --out /tmp/preview.html # custom output path
  python3 scripts/preview_ui.py --check                 # print XML geometry audit
  python3 scripts/preview_ui.py --json                  # emit audit JSON
  python3 scripts/preview_ui.py --serve --port 8765     # live HTTP server (re-parses on GET /)
"""

from __future__ import annotations

import argparse
import dataclasses
import html
import http.server
import json
import os
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

REPO_ROOT = Path(__file__).resolve().parent.parent

XML_FILES = [
    ("BasaTools", "BasaTools/BasaTools.xml"),
    ("BasaTools", "BasaTools/BasaToolsLootTrack.xml"),
    ("MaterialWorld", "MaterialWorld/MaterialWorld.xml"),
    ("PortAuthority", "PortAuthority/PortAuthority.xml"),
    ("DungeonDash", "DungeonDash/DungeonDash.xml"),
]

THEME_PRESETS: List[Dict[str, Any]] = [
    {
        "id": "basa-pink-slate",
        "name": "Basa Pink Slate",
        "surface": "#0D0F18",
        "card": "#141724",
        "border": "#343A52",
        "accent": "#FF69B4",
        "header": "#EEDB8C",
        "guildTag": "#6EE7A8",
        "opacity": 94,
    },
    {
        "id": "fury-indigo",
        "name": "Fury Indigo",
        "surface": "#101222",
        "card": "#171A30",
        "border": "#4C5496",
        "accent": "#7C8CFF",
        "header": "#9EB0FF",
        "guildTag": "#7CE6B8",
        "opacity": 94,
    },
    {
        "id": "obsidian-gold",
        "name": "Obsidian Gold",
        "surface": "#0E0E10",
        "card": "#16161B",
        "border": "#4C432F",
        "accent": "#E5B84B",
        "header": "#F2D57E",
        "guildTag": "#86EFAC",
        "opacity": 95,
    },
    {
        "id": "emerald-slate",
        "name": "Emerald Slate",
        "surface": "#0B1211",
        "card": "#121D1B",
        "border": "#2B4A42",
        "accent": "#3ED695",
        "header": "#EEDB8C",
        "guildTag": "#5EEAD4",
        "opacity": 94,
    },
    {
        "id": "eso-classic-dark",
        "name": "ESO Classic Dark",
        "surface": "#0B0A08",
        "card": "#14120F",
        "border": "#4E4638",
        "accent": "#C5B076",
        "header": "#EEDB8C",
        "guildTag": "#7AE582",
        "opacity": 92,
    },
]


# ---------------------------------------------------------------------------
# ESO XML Data Structures & Parser
# ---------------------------------------------------------------------------

@dataclasses.dataclass
class AnchorSpec:
    point: str = "TOPLEFT"
    relative_to: str = ""
    relative_point: str = ""
    offset_x: float = 0.0
    offset_y: float = 0.0


@dataclasses.dataclass
class ControlNode:
    tag: str
    name: str
    addon: str
    file: str
    virtual: bool = False
    inherits: str = ""
    hidden: bool = False
    width: Optional[float] = None
    height: Optional[float] = None
    min_x: Optional[float] = None
    min_y: Optional[float] = None
    max_x: Optional[float] = None
    max_y: Optional[float] = None
    anchor_fill: bool = False
    anchors: List[AnchorSpec] = dataclasses.field(default_factory=list)
    font: str = ""
    color: str = ""
    alpha: Optional[float] = None
    text: str = ""
    children: List["ControlNode"] = dataclasses.field(default_factory=list)

    def child_by_suffix(self, suffix: str) -> Optional["ControlNode"]:
        target = "$(parent)" + suffix
        for ch in self.children:
            if ch.name == target or ch.name == suffix or ch.name.endswith(suffix):
                return ch
        return None


def _float_attr(elem: ET.Element, attr: str) -> Optional[float]:
    raw = elem.attrib.get(attr)
    if raw is None or raw == "":
        return None
    try:
        return float(raw)
    except ValueError:
        return None


def _parse_control(elem: ET.Element, addon: str, rel_file: str) -> ControlNode:
    node = ControlNode(
        tag=elem.tag,
        name=elem.attrib.get("name", ""),
        addon=addon,
        file=rel_file,
        virtual=elem.attrib.get("virtual", "").lower() == "true",
        inherits=elem.attrib.get("inherits", ""),
        hidden=elem.attrib.get("hidden", "").lower() == "true",
        font=elem.attrib.get("font", ""),
        color=elem.attrib.get("color", ""),
        alpha=_float_attr(elem, "alpha"),
        text=elem.attrib.get("text", ""),
    )

    for child in elem:
        if child.tag == "Dimensions":
            w = _float_attr(child, "x")
            h = _float_attr(child, "y")
            if w is not None:
                node.width = w
            if h is not None:
                node.height = h
        elif child.tag == "DimensionConstraints":
            node.min_x = _float_attr(child, "minX")
            node.min_y = _float_attr(child, "minY")
            node.max_x = _float_attr(child, "maxX")
            node.max_y = _float_attr(child, "maxY")
        elif child.tag == "AnchorFill":
            node.anchor_fill = True
        elif child.tag == "Anchor":
            point = child.attrib.get("point", "TOPLEFT")
            node.anchors.append(
                AnchorSpec(
                    point=point,
                    relative_to=child.attrib.get("relativeTo", ""),
                    relative_point=child.attrib.get("relativePoint", point),
                    offset_x=_float_attr(child, "offsetX") or 0.0,
                    offset_y=_float_attr(child, "offsetY") or 0.0,
                )
            )
        elif child.tag == "Controls":
            for nested in child:
                node.children.append(_parse_control(nested, addon, rel_file))

    return node


def parse_xml_file(addon: str, rel_file: str, repo_root: Path = REPO_ROOT) -> List[ControlNode]:
    path = repo_root / rel_file
    tree = ET.parse(path)
    root = tree.getroot()
    controls: List[ControlNode] = []
    controls_elem = root.find("Controls")
    if controls_elem is None:
        return controls
    for elem in controls_elem:
        controls.append(_parse_control(elem, addon, rel_file))
    return controls


def parse_repo_xml(repo_root: Path = REPO_ROOT) -> Dict[str, ControlNode]:
    by_name: Dict[str, ControlNode] = {}
    for addon, rel_file in XML_FILES:
        for node in parse_xml_file(addon, rel_file, repo_root=repo_root):
            if node.name:
                by_name[node.name] = node
    return by_name


# ---------------------------------------------------------------------------
# Iterative Anchor Geometry Solver
# ---------------------------------------------------------------------------

def _short_name(name: str) -> str:
    if name.startswith("$(parent)"):
        return name[len("$(parent)"):]
    return name


def _is_left(pt: str) -> bool:
    return pt in ("LEFT", "TOPLEFT", "BOTTOMLEFT")


def _is_right(pt: str) -> bool:
    return pt in ("RIGHT", "TOPRIGHT", "BOTTOMRIGHT")


def _is_hcenter(pt: str) -> bool:
    return pt in ("CENTER", "TOP", "BOTTOM")


def _is_top(pt: str) -> bool:
    return pt in ("TOP", "TOPLEFT", "TOPRIGHT")


def _is_bottom(pt: str) -> bool:
    return pt in ("BOTTOM", "BOTTOMLEFT", "BOTTOMRIGHT")


def _is_vcenter(pt: str) -> bool:
    return pt in ("CENTER", "LEFT", "RIGHT")


def _default_child_height(node: ControlNode) -> float:
    if node.height is not None:
        return node.height
    if node.inherits == "ZO_CheckButton":
        return 24.0
    if node.tag == "Label":
        return 20.0
    if node.tag == "Button":
        return 26.0
    if node.tag == "Texture":
        return 4.0
    return 24.0


def resolve_children_boxes(
    parent: ControlNode,
    parent_w: float,
    parent_h: float,
) -> Dict[str, Dict[str, float]]:
    """Iteratively solve child (x, y, w, h) relative to parent top-left."""
    boxes: Dict[str, Dict[str, float]] = {}

    def ref_box(rel_to: str) -> Optional[Dict[str, float]]:
        if not rel_to or rel_to == "$(parent)" or rel_to == "GuiRoot":
            return {"x": 0.0, "y": 0.0, "w": parent_w, "h": parent_h}
        key = _short_name(rel_to)
        return boxes.get(key)

    def pt_xy(box: Dict[str, float], pt: str) -> Tuple[float, float]:
        if _is_left(pt):
            rx = box["x"]
        elif _is_right(pt):
            rx = box["x"] + box["w"]
        else:
            rx = box["x"] + box["w"] * 0.5
        if _is_top(pt):
            ry = box["y"]
        elif _is_bottom(pt):
            ry = box["y"] + box["h"]
        else:
            ry = box["y"] + box["h"] * 0.5
        return rx, ry

    for _ in range(12):
        changed = False
        for ch in parent.children:
            key = _short_name(ch.name)
            if ch.anchor_fill:
                cand = {"x": 0.0, "y": 0.0, "w": parent_w, "h": parent_h}
            else:
                left = right = top = bottom = cx = cy = None
                for a in ch.anchors:
                    rb = ref_box(a.relative_to)
                    if rb is None:
                        continue
                    rx, ry = pt_xy(rb, a.relative_point or a.point)
                    if _is_left(a.point):
                        left = rx + a.offset_x
                    elif _is_right(a.point):
                        right = rx + a.offset_x
                    elif _is_hcenter(a.point):
                        cx = rx + a.offset_x
                    if _is_top(a.point):
                        top = ry + a.offset_y
                    elif _is_bottom(a.point):
                        bottom = ry + a.offset_y
                    elif _is_vcenter(a.point):
                        cy = ry + a.offset_y

                w = ch.width
                h = _default_child_height(ch)
                if left is not None and right is not None:
                    x = left
                    w = right - left
                elif left is not None:
                    x = left
                    if w is None:
                        w = parent_w - x
                elif right is not None:
                    if w is None:
                        w = parent_w
                    x = right - w
                elif cx is not None:
                    if w is None:
                        w = parent_w
                    x = cx - w * 0.5
                else:
                    x = 0.0
                    if w is None:
                        w = parent_w

                if top is not None and bottom is not None:
                    y = top
                    h = bottom - top
                elif top is not None:
                    y = top
                elif bottom is not None:
                    y = bottom - h
                elif cy is not None:
                    y = cy - h * 0.5
                else:
                    y = 0.0

                cand = {"x": x, "y": y, "w": w, "h": h}

            prev = boxes.get(key)
            if prev is None or any(abs(prev[k] - cand[k]) > 0.01 for k in ("x", "y", "w", "h")):
                boxes[key] = cand
                changed = True
        if not changed:
            break

    return boxes


# ---------------------------------------------------------------------------
# Repo XML Audit Engine
# ---------------------------------------------------------------------------

def _finding(
    severity: str,
    addon: str,
    file: str,
    control: str,
    title: str,
    message: str,
    measured: float,
    limit: float,
    unit: str = "px",
    proposed: str = "",
) -> Dict[str, Any]:
    return {
        "severity": severity,
        "addon": addon,
        "file": file,
        "control": control,
        "title": title,
        "message": message,
        "measured": round(measured, 1),
        "limit": round(limit, 1),
        "unit": unit,
        "proposed": proposed,
    }


def _has_hover_highlight(ctrl: ControlNode) -> bool:
    for ch in ctrl.children:
        lname = _short_name(ch.name).lower()
        if "highlight" in lname or "hover" in lname:
            return True
    return False


def _has_backdrop_child(ctrl: ControlNode) -> bool:
    for ch in ctrl.children:
        if ch.tag == "Backdrop":
            return True
        if _has_backdrop_child(ch):
            return True
    return False


def audit_repo_xml(repo_root: Path = REPO_ROOT) -> Dict[str, Any]:
    controls = parse_repo_xml(repo_root=repo_root)
    findings: List[Dict[str, Any]] = []

    bt_win = controls.get("BasaToolsWindow")
    bt_def_w = (bt_win.width if bt_win and bt_win.width else 860.0)
    bt_def_h = (bt_win.height if bt_win and bt_win.height else 660.0)
    bt_min_w = (bt_win.min_x if bt_win and bt_win.min_x else 840.0)
    bt_min_h = (bt_win.min_y if bt_win and bt_win.min_y else 500.0)

    # Panel inside BasaToolsWindow: left=214, right=-20, top=58, bottom=-20
    bt_panel_def_w = bt_def_w - 214.0 - 20.0
    bt_panel_min_w = bt_min_w - 214.0 - 20.0
    bt_panel_min_h = bt_min_h - 58.0 - 20.0
    # ScrollList inside ListBackdrop (4px inset each side + ~16px scrollbar)
    bt_list_def_w = bt_panel_def_w - 8.0 - 16.0
    bt_list_min_w = bt_panel_min_w - 8.0 - 16.0

    # 1. BasaToolsLootTrack.xml — LootTrackRow overflow
    lt_row = controls.get("LootTrackRow")
    if lt_row:
        boxes = resolve_children_boxes(lt_row, bt_list_def_w, lt_row.height or 28.0)
        item_box = boxes.get("Item")
        if item_box:
            fixed_before_item = item_box["x"]
            # Estimate real right inset (~18px)
            right_inset = 18.0
            usable_def = bt_list_def_w - right_inset
            usable_min = bt_list_min_w - right_inset
            if item_box["w"] < 140.0:
                findings.append(
                    _finding(
                        severity="error",
                        addon="BasaTools",
                        file=lt_row.file,
                        control="LootTrackRow / Headers",
                        title="Severe horizontal table overflow clips Item column",
                        message=(
                            f"Fixed left-to-right columns before Item total {fixed_before_item:.0f}px "
                            f"vs. {bt_list_def_w:.0f}px usable list width at default BasaToolsWindow "
                            f"({bt_def_w:.0f}px) and {bt_list_min_w:.0f}px at min ({bt_min_w:.0f}px). "
                            f"Item collapses to {item_box['w']:.0f}px (avail before right inset: {usable_def:.0f}px / {usable_min:.0f}px)."
                        ),
                        measured=fixed_before_item,
                        limit=bt_list_def_w,
                        proposed="Right-anchor compact columns (Time, Source, From, Qty, Cat) with inline stolen badge so Item stays flexible (>=160px).",
                    )
                )

    # 2. MaterialWorld.xml — narrow Item width & Summary dead gap
    mw_row = controls.get("MaterialWorldRow")
    mw_win = controls.get("MaterialWorldWindow")
    mw_min_w = (mw_win.min_x if mw_win and mw_win.min_x else 660.0)
    mw_def_w = (mw_win.width if mw_win and mw_win.width else 780.0)
    # Content has 16px inset on each side -> 628px panel at minX=660
    mw_list_min_w = (mw_min_w - 32.0) - 8.0 - 16.0
    if mw_row:
        boxes_bt = resolve_children_boxes(mw_row, bt_list_def_w, mw_row.height or 28.0)
        boxes_mw = resolve_children_boxes(mw_row, mw_list_min_w, mw_row.height or 28.0)
        item_bt = boxes_bt.get("Item")
        qty_bt = boxes_bt.get("Qty")
        cat_node = mw_row.child_by_suffix("Category")
        char_box = boxes_bt.get("Character")
        if item_bt and qty_bt and item_bt["w"] < 140.0:
            right_fixed = bt_list_def_w - qty_bt["x"]
            findings.append(
                _finding(
                    severity="error",
                    addon="MaterialWorld",
                    file=mw_row.file,
                    control="MaterialWorldRow / Headers",
                    title="Item column crushed on default BasaTools & min standalone widths",
                    message=(
                        f"Right-side fixed columns total {right_fixed:.0f}px (+ Icon/gaps = {bt_list_def_w - item_bt['w']:.0f}px), "
                        f"leaving only {item_bt['w']:.0f}px for Item inside BasaTools ({bt_def_w:.0f}px) "
                        f"and {boxes_mw['Item']['w']:.0f}px at standalone min ({mw_min_w:.0f}px)."
                    ),
                    measured=bt_list_def_w - item_bt["w"],
                    limit=bt_list_def_w - 160.0,
                    proposed="Tighten right columns (Total 84, Unit 76, Char 104, Cat 74, Qty 42, 6px gaps) to return +108px to Item.",
                )
            )
        if cat_node and any("Character" in a.relative_to for a in cat_node.anchors):
            gap_w = (char_box["w"] + 8.0) if char_box else 133.0
            findings.append(
                _finding(
                    severity="warn",
                    addon="MaterialWorld",
                    file=mw_row.file,
                    control="MaterialWorldRow.Category",
                    title="Summary view leaves dead blank hole where Character is hidden",
                    message=(
                        f"Category is anchored to Character LEFT -8 in XML. When Character is hidden "
                        f"in Summary mode, {gap_w:.0f}px stays blank instead of expanding Item."
                    ),
                    measured=gap_w,
                    limit=0.0,
                    proposed="Re-anchor Category directly to Unit LEFT -6 in Summary mode (both Headers and rows) to reclaim ~110px.",
                )
            )

    # 3. BasaTools.xml — Tweaks panel checks
    tweaks = controls.get("BasaToolsTweaksPanel")
    if tweaks:
        # Duplicate identical anchor check (e.g. CheckEelPie & CheckIcon both anchored to CheckOverlay)
        anchor_sigs: Dict[Tuple[str, str, str, float, float], List[str]] = {}
        for ch in tweaks.children:
            if ch.anchors:
                a = ch.anchors[0]
                sig = (a.point, _short_name(a.relative_to), a.relative_point, a.offset_x, a.offset_y)
                anchor_sigs.setdefault(sig, []).append(_short_name(ch.name))
        for sig, names in anchor_sigs.items():
            if len(names) > 1:
                findings.append(
                    _finding(
                        severity="warn",
                        addon="BasaTools",
                        file=tweaks.file,
                        control=" / ".join(names),
                        title="Duplicate overlapping anchor on Tweaks controls",
                        message=(
                            f"Controls {', '.join(names)} share identical anchor {sig[0]} -> "
                            f"{sig[1]}.{sig[2]} ({sig[3]:.0f}, {sig[4]:.0f}). CheckEelPie is dead/hidden."
                        ),
                        measured=float(len(names)),
                        limit=1.0,
                        unit="controls",
                        proposed="Remove dead CheckEelPie block from BasaTools.xml & BasaToolsTweaks.lua.",
                    )
                )

        # Fixed SoundDivider width check
        sound_div = tweaks.child_by_suffix("SoundDivider")
        if sound_div and sound_div.width is not None and not any(_is_right(a.point) for a in sound_div.anchors):
            findings.append(
                _finding(
                    severity="info",
                    addon="BasaTools",
                    file=tweaks.file,
                    control="BasaToolsTweaksPanel.SoundDivider",
                    title="Hardcoded SoundDivider width ignores window resize",
                    message=(
                        f"SoundDivider specifies fixed width {sound_div.width:.0f}px instead of "
                        f"anchoring TOPRIGHT to fill the panel ({bt_panel_def_w:.0f}px default)."
                    ),
                    measured=sound_div.width,
                    limit=bt_panel_def_w,
                    proposed="Anchor section dividers LEFT+RIGHT so Tweaks scales seamlessly at any width.",
                )
            )

        # Non-scrollable height check (including CheckGuildTarget)
        has_scroll = any("ScrollContainer" in ch.inherits or "Scroll" in _short_name(ch.name) for ch in tweaks.children)
        boxes_t = resolve_children_boxes(tweaks, bt_panel_min_w, bt_panel_min_h)
        max_bottom = max((b["y"] + b["h"] for b in boxes_t.values()), default=0.0)
        if not has_scroll and max_bottom > bt_panel_min_h - 40.0:
            findings.append(
                _finding(
                    severity="warn",
                    addon="BasaTools",
                    file=tweaks.file,
                    control="BasaToolsTweaksPanel",
                    title="Non-scrollable Tweaks panel nearly fills minimum height",
                    message=(
                        f"Static stacked height reaches ~{max_bottom:.0f}px inside a {bt_panel_min_h:.0f}px "
                        f"minimum panel height (minY={bt_min_h:.0f}) with no ZO_ScrollContainer. "
                        "Adding section headers or theme controls will clip on laptop resolutions."
                    ),
                    measured=max_bottom,
                    limit=bt_panel_min_h,
                    proposed="Wrap Tweaks content in ZO_ScrollContainer with clean grouped section headers.",
                )
            )

    # 4. DungeonDash.xml — HUD width check
    dd_hud = controls.get("DungeonDashHud")
    if dd_hud:
        hud_w = dd_hud.width or 210.0
        hud_h = dd_hud.height or 54.0
        boxes_dd = resolve_children_boxes(dd_hud, hud_w, hud_h)
        timer_box = boxes_dd.get("Timer")
        if hud_w < 230.0 or (timer_box and timer_box["w"] < 180.0):
            tw = timer_box["w"] if timer_box else hud_w
            findings.append(
                _finding(
                    severity="warn",
                    addon="DungeonDash",
                    file=dd_hud.file,
                    control="DungeonDashHud",
                    title="Compact HUD width crowds Timer text & long achievement links",
                    message=(
                        f"DungeonDashHud is {hud_w:.0f}×{hud_h:.0f}px, giving Timer only {tw:.0f}px. "
                        "'Ready (30:00)' and long dungeon achievement names crowd or truncate on the right."
                    ),
                    measured=hud_w,
                    limit=236.0,
                    proposed="Widen HUD to 236×56px and add a 2px bottom countdown progress bar + hover/right-click menu.",
                )
            )

    # 5. PortAuthority.xml — missing ListView backdrop & row hover highlights
    pa_list_view = controls.get("PortAuthority_ListView")
    if pa_list_view and not _has_backdrop_child(pa_list_view):
        findings.append(
            _finding(
                severity="info",
                addon="PortAuthority",
                file=pa_list_view.file,
                control="PortAuthority_ListView",
                title="Favorites scroll list lacks dark inset card backdrop",
                message=(
                    "PortAuthority_ListView places ZO_ScrollList directly over the parent panel "
                    "without a framing backdrop card, softening list boundaries and empty state readability."
                ),
                measured=0.0,
                limit=1.0,
                unit="backdrop",
                proposed="Wrap ZO_ScrollList inside a flat dark-slate inset card backdrop with 1px border.",
            )
        )

    for row_name in ("PortAuthority_LocationRow", "PortAuthority_PanelRow"):
        pa_row = controls.get(row_name)
        if pa_row and not _has_hover_highlight(pa_row):
            findings.append(
                _finding(
                    severity="info",
                    addon="PortAuthority",
                    file=pa_row.file,
                    control=row_name,
                    title="Interactive row missing hover highlight texture",
                    message=(
                        f"{row_name} has no Highlight/Hover texture child to provide subtle visual "
                        "feedback when mousing over clickable travel entries."
                    ),
                    measured=0.0,
                    limit=1.0,
                    unit="highlight",
                    proposed="Add subtle Highlight texture fading alpha 0 -> 0.14 on mouse enter/exit.",
                )
            )

    counts = {"error": 0, "warn": 0, "info": 0}
    for f in findings:
        counts[f["severity"]] = counts.get(f["severity"], 0) + 1

    return {
        "filesParsed": [rel for _, rel in XML_FILES],
        "controlCount": len(controls),
        "dimensions": {
            "basaToolsDefault": [bt_def_w, bt_def_h],
            "basaToolsMin": [bt_min_w, bt_min_h],
            "basaToolsPanelDefault": [bt_panel_def_w, bt_def_h - 78.0],
            "basaToolsPanelMin": [bt_panel_min_w, bt_panel_min_h],
            "materialWorldDefault": [mw_def_w, (mw_win.height if mw_win and mw_win.height else 560.0)],
            "materialWorldMin": [mw_min_w, (mw_win.min_y if mw_win and mw_win.min_y else 420.0)],
            "dungeonDashHud": [dd_hud.width if dd_hud and dd_hud.width else 210.0, dd_hud.height if dd_hud and dd_hud.height else 54.0],
        },
        "counts": counts,
        "findings": findings,
    }


# ---------------------------------------------------------------------------
# Self-Contained Interactive HTML Generator
# ---------------------------------------------------------------------------

def _safe_json_for_script(obj: Any) -> str:
    raw = json.dumps(obj, indent=None, separators=(",", ":"))
    return raw.replace("</", "\\u003c/").replace("<!--", "\\u003c!--")


HTML_TEMPLATE = r"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>ESO-Addons UI Preview Studio</title>
<style>
:root {
  --t-surface: #0D0F18;
  --t-card: #141724;
  --t-border: #343A52;
  --t-accent: #FF69B4;
  --t-header: #EEDB8C;
  --t-guild: #6EE7A8;
  --t-opacity: 0.94;
  --t-surface-rgba: rgba(13, 15, 24, 0.94);
  --t-card-rgba: rgba(20, 23, 36, 0.92);
  --t-text: #EEF0F6;
  --t-muted: #8E94AA;
  --t-ok: #52D67A;
  --t-info: #6CC7F7;
  --t-warn: #FF8E58;
  --t-bad: #FA5C5C;
  --t-font: "Segoe UI", system-ui, -apple-system, Roboto, "Helvetica Neue", Arial, sans-serif;
  --t-mono: "JetBrains Mono", "Fira Code", ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
}

* { box-sizing: border-box; }
html, body {
  margin: 0;
  padding: 0;
  height: 100%;
  background: #090B11;
  color: var(--t-text);
  font-family: var(--t-font);
  font-size: 13px;
  overflow: hidden;
}

/* Studio Top Bar */
.studio-shell {
  display: grid;
  grid-template-rows: auto 1fr;
  height: 100vh;
  width: 100vw;
}
.studio-topbar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px 12px;
  padding: 8px 14px;
  background: #0B0D14;
  border-bottom: 1px solid #24293B;
  z-index: 40;
}
.studio-brand {
  display: flex;
  align-items: center;
  gap: 8px;
  font-weight: 700;
  font-size: 14px;
  letter-spacing: 0.2px;
  color: #EEF0F6;
  margin-right: 4px;
}
.studio-dot {
  width: 10px;
  height: 10px;
  border-radius: 50%;
  background: var(--t-accent);
  box-shadow: 0 0 8px var(--t-accent);
}
.studio-badge {
  font-size: 10px;
  font-weight: 600;
  padding: 2px 6px;
  border-radius: 999px;
  background: #1A1F31;
  color: #9BA3BE;
  border: 1px solid #2D344C;
}
.seg {
  display: inline-flex;
  background: #121520;
  border: 1px solid #282E44;
  border-radius: 6px;
  padding: 2px;
  gap: 2px;
}
.seg button {
  background: transparent;
  color: #9BA3BE;
  border: none;
  padding: 4px 10px;
  border-radius: 4px;
  cursor: pointer;
  font-size: 12px;
  font-weight: 500;
  transition: background 0.12s, color 0.12s;
}
.seg button:hover { color: #EEF0F6; background: rgba(255,255,255,0.05); }
.seg button.active {
  background: color-mix(in srgb, var(--t-accent) 22%, #1C2032);
  color: #FFFFFF;
  box-shadow: inset 0 0 0 1px color-mix(in srgb, var(--t-accent) 55%, transparent);
}
.ctrl-select, .ctrl-btn {
  background: #121520;
  color: #DCE1EE;
  border: 1px solid #2C334A;
  border-radius: 6px;
  padding: 4px 9px;
  font-size: 12px;
  cursor: pointer;
}
.ctrl-btn:hover, .ctrl-select:hover { border-color: #495377; }
.topbar-spacer { flex: 1; }
.topbar-group {
  display: flex;
  align-items: center;
  gap: 6px;
}
.topbar-label {
  font-size: 11px;
  color: #7D85A0;
  text-transform: uppercase;
  letter-spacing: 0.4px;
}

/* Studio Body */
.studio-body {
  display: grid;
  grid-template-columns: 1fr 272px;
  min-height: 0;
  overflow: hidden;
}
.studio-body.drawer-collapsed {
  grid-template-columns: 1fr 0px;
}
.stage-scroll {
  overflow: auto;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: flex-start;
  padding: 18px;
  position: relative;
  background: #090B11;
}
.stage-viewport {
  position: relative;
  border: 1px solid #282E42;
  border-radius: 8px;
  overflow: hidden;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  transition: width 0.18s ease, height 0.18s ease;
  flex-shrink: 0;
  box-shadow: 0 24px 64px rgba(0, 0, 0, 0.55);
}
.stage-viewport.bg-dark {
  background:
    radial-gradient(ellipse at 25% 20%, rgba(56, 68, 108, 0.34), transparent 52%),
    radial-gradient(ellipse at 80% 78%, rgba(44, 34, 66, 0.35), transparent 55%),
    linear-gradient(180deg, #121622 0%, #0B0E17 55%, #090B12 100%);
}
.stage-viewport.bg-bright {
  background:
    radial-gradient(ellipse at 50% 0%, rgba(255, 255, 255, 0.92), transparent 55%),
    linear-gradient(180deg, #C7D7E8 0%, #D9E2EA 48%, #B2BCC7 100%);
}
.vp-meta {
  position: absolute;
  top: 8px;
  left: 12px;
  font-size: 11px;
  font-family: var(--t-mono);
  color: rgba(238, 240, 246, 0.65);
  background: rgba(10, 12, 20, 0.55);
  padding: 2px 7px;
  border-radius: 4px;
  pointer-events: none;
  z-index: 30;
}
.stage-content {
  width: 100%;
  height: 100%;
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 18px;
  padding: 24px;
  overflow: auto;
}
.stage-content.side-by-side {
  align-items: flex-start;
  justify-content: flex-start;
  padding: 36px 18px 18px;
}
.sbs-col {
  display: flex;
  flex-direction: column;
  gap: 8px;
  flex-shrink: 0;
}
.sbs-tag {
  font-size: 11px;
  font-weight: 700;
  letter-spacing: 0.5px;
  text-transform: uppercase;
  padding: 3px 8px;
  border-radius: 4px;
  width: fit-content;
}
.sbs-tag.cur { background: rgba(250, 92, 92, 0.16); color: #FF9A9A; border: 1px solid rgba(250, 92, 92, 0.35); }
.sbs-tag.pro { background: rgba(82, 214, 122, 0.16); color: #8EF2AE; border: 1px solid rgba(82, 214, 122, 0.35); }

/* Right Drawer — Theme Adjuster */
.theme-drawer {
  background: #0B0D14;
  border-left: 1px solid #24293B;
  padding: 12px 14px;
  overflow-y: auto;
  display: flex;
  flex-direction: column;
  gap: 12px;
}
.drawer-title {
  font-size: 12px;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.6px;
  color: var(--t-header);
  display: flex;
  align-items: center;
  justify-content: space-between;
}
.drawer-section {
  background: #11141F;
  border: 1px solid #22273A;
  border-radius: 7px;
  padding: 10px;
  display: flex;
  flex-direction: column;
  gap: 8px;
}
.preset-list {
  display: flex;
  flex-direction: column;
  gap: 4px;
}
.preset-btn {
  display: flex;
  align-items: center;
  gap: 8px;
  width: 100%;
  background: #171B2A;
  color: #D7DCEB;
  border: 1px solid #293048;
  border-radius: 5px;
  padding: 6px 8px;
  cursor: pointer;
  font-size: 12px;
  text-align: left;
}
.preset-btn:hover { border-color: #465078; }
.preset-btn.active {
  border-color: var(--t-accent);
  background: color-mix(in srgb, var(--t-accent) 12%, #171B2A);
  color: #FFFFFF;
}
.swatch-row {
  display: flex;
  gap: 2px;
  margin-left: auto;
}
.swatch-dot {
  width: 10px;
  height: 10px;
  border-radius: 2px;
  border: 1px solid rgba(255,255,255,0.18);
}
.color-field {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  font-size: 12px;
  color: #C7CEE0;
}
.color-field input[type="color"] {
  width: 34px;
  height: 22px;
  border: 1px solid #39415D;
  border-radius: 4px;
  background: transparent;
  padding: 0;
  cursor: pointer;
}
.color-hex {
  font-family: var(--t-mono);
  font-size: 11px;
  color: #8E94AA;
  margin-left: auto;
}
.range-field {
  display: flex;
  flex-direction: column;
  gap: 4px;
  font-size: 12px;
  color: #C7CEE0;
}
.range-field input[type="range"] {
  width: 100%;
  accent-color: var(--t-accent);
}
.drawer-actions {
  display: flex;
  gap: 6px;
}
.drawer-actions button {
  flex: 1;
  background: #1A1F31;
  color: #E2E6F2;
  border: 1px solid #323A56;
  border-radius: 5px;
  padding: 6px 8px;
  font-size: 11px;
  font-weight: 600;
  cursor: pointer;
}
.drawer-actions button:hover { border-color: var(--t-accent); }
.drawer-note {
  font-size: 11px;
  color: #7D85A0;
  line-height: 1.4;
}

/* =========================================================================
   ESO Window Chrome: Proposed (Fury-inspired Slate) vs Current (Stock ESO)
   ========================================================================= */
.eso-win {
  position: relative;
  display: flex;
  flex-direction: column;
  overflow: hidden;
  flex-shrink: 0;
  user-select: none;
}
.eso-win.proposed {
  background: var(--t-surface-rgba);
  border: 1px solid var(--t-border);
  border-radius: 6px;
  box-shadow: 0 18px 48px rgba(0, 0, 0, 0.65), inset 0 1px 0 rgba(255,255,255,0.06);
}
.eso-win.proposed::before {
  content: "";
  position: absolute;
  top: 0; left: 0; right: 0;
  height: 2px;
  background: linear-gradient(90deg, var(--t-accent), color-mix(in srgb, var(--t-accent) 18%, transparent) 60%, transparent);
  pointer-events: none;
  z-index: 5;
}
.eso-win.current {
  background: rgba(12, 11, 9, 0.94);
  border: 2px solid #594F3D;
  border-radius: 2px;
  box-shadow: inset 0 0 0 1px #241E16, 0 12px 32px rgba(0,0,0,0.7);
}
.win-header {
  height: 46px;
  min-height: 46px;
  display: flex;
  align-items: center;
  padding: 0 12px 0 18px;
  gap: 10px;
  border-bottom: 1px solid color-mix(in srgb, var(--t-border) 70%, transparent);
}
.eso-win.current .win-header {
  border-bottom: 1px solid #4A4234;
}
.win-title {
  font-size: 18px;
  font-weight: 700;
  color: var(--t-text);
  letter-spacing: 0.2px;
}
.eso-win.current .win-title { color: #CFDCBD; }
.win-ver {
  font-size: 11px;
  font-family: var(--t-mono);
  color: var(--t-muted);
  background: rgba(255,255,255,0.05);
  padding: 2px 6px;
  border-radius: 4px;
}
.win-header-spacer { flex: 1; }
.win-icon-btn {
  width: 28px;
  height: 28px;
  border-radius: 4px;
  border: 1px solid transparent;
  background: transparent;
  color: #B4BCCE;
  font-size: 14px;
  font-weight: 700;
  cursor: pointer;
  display: inline-flex;
  align-items: center;
  justify-content: center;
}
.win-icon-btn:hover {
  background: rgba(255,255,255,0.08);
  color: #FFFFFF;
  border-color: var(--t-border);
}
.eso-win.current .win-icon-btn.help-legacy {
  border: 2px solid #8E7F5E;
  border-radius: 50%;
  color: #EEDB8C;
}
.win-body-grid {
  flex: 1;
  min-height: 0;
  display: grid;
  grid-template-columns: 198px 1fr;
}
.win-sidebar {
  padding: 10px 10px 12px 12px;
  border-right: 1px solid color-mix(in srgb, var(--t-border) 60%, transparent);
  display: flex;
  flex-direction: column;
  gap: 4px;
  overflow-y: auto;
}
.eso-win.current .win-sidebar {
  border-right: 1px solid rgba(207, 220, 189, 0.22);
}
.nav-group-label {
  font-size: 10px;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.7px;
  color: var(--t-muted);
  padding: 8px 8px 3px;
}
.nav-sep {
  height: 1px;
  background: color-mix(in srgb, var(--t-border) 65%, transparent);
  margin: 6px 6px 2px;
}
.nav-tab {
  position: relative;
  height: 30px;
  display: flex;
  align-items: center;
  gap: 8px;
  padding: 0 10px;
  border-radius: 5px;
  cursor: pointer;
  color: #9CA4BA;
  font-size: 13px;
  font-weight: 600;
  border: 1px solid transparent;
  transition: background 0.12s, color 0.12s;
}
.nav-tab:hover {
  background: rgba(255,255,255,0.05);
  color: #EEF0F6;
}
.eso-win.proposed .nav-tab.active {
  background: color-mix(in srgb, var(--t-accent) 14%, var(--t-card));
  color: #FFFFFF;
  border-color: color-mix(in srgb, var(--t-accent) 36%, transparent);
}
.eso-win.proposed .nav-tab.active::before {
  content: "";
  position: absolute;
  left: -1px;
  top: 5px;
  bottom: 5px;
  width: 3px;
  border-radius: 2px;
  background: var(--t-accent);
}
.eso-win.current .nav-tab.active {
  color: #FFFFFF;
  background: transparent;
}
.nav-icon {
  width: 18px;
  text-align: center;
  font-size: 13px;
  opacity: 0.85;
}
.win-panel {
  padding: 12px 18px 16px 16px;
  min-width: 0;
  min-height: 0;
  display: flex;
  flex-direction: column;
  overflow: hidden;
  position: relative;
}
.win-resize-grip {
  position: absolute;
  right: 3px;
  bottom: 3px;
  width: 16px;
  height: 16px;
  cursor: nwse-resize;
  z-index: 25;
  display: flex;
  align-items: flex-end;
  justify-content: flex-end;
}
.win-resize-grip::after {
  content: "";
  width: 10px;
  height: 10px;
  border-right: 2px solid color-mix(in srgb, var(--t-header) 60%, transparent);
  border-bottom: 2px solid color-mix(in srgb, var(--t-header) 60%, transparent);
}
.win-dim-readout {
  position: absolute;
  right: 22px;
  bottom: 3px;
  font-size: 10px;
  font-family: var(--t-mono);
  color: var(--t-muted);
  pointer-events: none;
}

/* Shared Panel Controls */
.sec-header {
  display: flex;
  align-items: center;
  gap: 8px;
  margin-top: 10px;
  margin-bottom: 6px;
}
.sec-header:first-child { margin-top: 0; }
.sec-title {
  font-size: 12px;
  font-weight: 700;
  color: var(--t-header);
  letter-spacing: 0.3px;
  white-space: nowrap;
}
.sec-line {
  flex: 1;
  height: 1px;
  background: color-mix(in srgb, var(--t-border) 75%, transparent);
}
.eso-card {
  background: var(--t-card-rgba);
  border: 1px solid color-mix(in srgb, var(--t-border) 82%, transparent);
  border-radius: 5px;
  padding: 10px 12px;
}
.eso-card.current-stock {
  background: rgba(8, 8, 7, 0.78);
  border: 1px solid #4E4537;
  border-radius: 2px;
}
.eso-scroll {
  overflow-y: auto;
  min-height: 0;
  flex: 1;
  padding-right: 4px;
}
.chk-row {
  display: flex;
  align-items: center;
  gap: 8px;
  padding: 4px 0;
  font-size: 12.5px;
  color: #DFE3EE;
}
.chk-row input[type="checkbox"] {
  accent-color: var(--t-accent);
  width: 14px;
  height: 14px;
  margin: 0;
  cursor: pointer;
}
.chk-row.disabled { opacity: 0.45; }
.chk-row .spacer { flex: 1; }
.eso-btn {
  background: #1B2032;
  color: #EEF0F6;
  border: 1px solid var(--t-border);
  border-radius: 4px;
  padding: 5px 12px;
  font-size: 12px;
  font-weight: 600;
  cursor: pointer;
  white-space: nowrap;
}
.eso-btn:hover:not(:disabled) {
  border-color: var(--t-accent);
  background: color-mix(in srgb, var(--t-accent) 16%, #1B2032);
}
.eso-btn.active {
  background: color-mix(in srgb, var(--t-accent) 24%, #1B2032);
  border-color: var(--t-accent);
  color: #FFFFFF;
}
.eso-btn:disabled { opacity: 0.45; cursor: not-allowed; }
.eso-btn.stock {
  background: linear-gradient(180deg, #2B251D, #19150F);
  border: 1px solid #6E6045;
  color: #CFDCBD;
  border-radius: 2px;
  height: 28px;
}
.eso-select {
  background: #10131F;
  color: #E3E7F2;
  border: 1px solid var(--t-border);
  border-radius: 4px;
  padding: 4px 8px;
  font-size: 12px;
  height: 28px;
}
.eso-select:disabled { opacity: 0.45; cursor: not-allowed; }
.eso-input {
  background: #0F121D;
  color: #E3E7F2;
  border: 1px solid var(--t-border);
  border-radius: 4px;
  padding: 4px 8px;
  font-size: 12px;
  height: 28px;
}
.eso-input:disabled { opacity: 0.45; }
.pill-bar {
  display: flex;
  flex-wrap: wrap;
  gap: 5px;
  align-items: center;
}
.btn-grid-2x3 {
  display: grid;
  grid-template-columns: repeat(3, 180px);
  gap: 8px;
  margin-bottom: 18px;
}
.editbox-out {
  flex: 1;
  min-height: 0;
  overflow: auto;
  background: rgba(8, 10, 16, 0.85);
  border: 1px solid var(--t-border);
  border-radius: 4px;
  padding: 10px 12px;
  font-family: var(--t-font);
  font-size: 12px;
  line-height: 1.5;
  white-space: pre-wrap;
  user-select: text;
}
.editbox-out.current-stock {
  background: #090807;
  border: 1px solid #594F3D;
  border-radius: 2px;
}
.view-tabs {
  display: inline-flex;
  gap: 14px;
  border-bottom: 1px solid color-mix(in srgb, var(--t-border) 70%, transparent);
  margin: 6px 0 8px;
}
.view-tab {
  padding: 5px 2px 6px;
  font-size: 12px;
  font-weight: 600;
  color: var(--t-muted);
  cursor: pointer;
  border-bottom: 2px solid transparent;
  margin-bottom: -1px;
}
.view-tab.active {
  color: #FFFFFF;
  border-bottom-color: var(--t-accent);
}
.count-pill {
  font-size: 10px;
  padding: 1px 6px;
  border-radius: 999px;
  background: color-mix(in srgb, var(--t-accent) 22%, #1E2236);
  color: #FFFFFF;
  margin-left: 4px;
}

/* KPI Strip (SalesRank Option B) */
.kpi-strip {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: 8px;
  margin: 10px 0;
}
.kpi-card {
  background: var(--t-card-rgba);
  border: 1px solid color-mix(in srgb, var(--t-border) 82%, transparent);
  border-radius: 5px;
  padding: 8px 10px;
}
.kpi-label {
  font-size: 10px;
  text-transform: uppercase;
  letter-spacing: 0.4px;
  color: var(--t-muted);
}
.kpi-val {
  font-size: 16px;
  font-weight: 700;
  color: var(--t-text);
  margin-top: 2px;
  font-variant-numeric: tabular-nums;
}
.kpi-val.gold { color: var(--t-header); }
.kpi-val.ok { color: var(--t-ok); }
.guild-card {
  background: var(--t-card-rgba);
  border: 1px solid color-mix(in srgb, var(--t-border) 75%, transparent);
  border-radius: 5px;
  padding: 9px 12px;
  margin-bottom: 7px;
  transition: border-color 0.12s;
}
.guild-card:hover { border-color: color-mix(in srgb, var(--t-accent) 55%, var(--t-border)); }
.guild-card-top {
  display: flex;
  align-items: center;
  gap: 8px;
}
.guild-name { font-weight: 700; color: #EEF0F6; font-size: 13px; }
.guild-trader { font-size: 11px; color: var(--t-muted); }
.rank-badge {
  font-size: 11px;
  font-weight: 700;
  padding: 2px 7px;
  border-radius: 999px;
  background: rgba(82, 214, 122, 0.16);
  color: var(--t-ok);
  border: 1px solid rgba(82, 214, 122, 0.35);
}
.rank-badge.muted {
  background: rgba(142, 148, 170, 0.14);
  color: var(--t-muted);
  border-color: rgba(142, 148, 170, 0.3);
}
.sync-pill {
  font-size: 10px;
  color: var(--t-warn);
  background: rgba(255, 142, 88, 0.12);
  border: 1px solid rgba(255, 142, 88, 0.35);
  border-radius: 4px;
  padding: 1px 5px;
}
.guild-card-mid {
  display: flex;
  flex-wrap: wrap;
  gap: 10px 16px;
  font-size: 11.5px;
  color: #CDD3E4;
  margin-top: 5px;
  font-variant-numeric: tabular-nums;
}
.guild-card-sub {
  font-size: 11px;
  color: var(--t-muted);
  margin-top: 4px;
}

/* Tables (LootTrack & MaterialWorld) */
.tbl-wrap {
  flex: 1;
  min-height: 0;
  display: flex;
  flex-direction: column;
  background: var(--t-card-rgba);
  border: 1px solid color-mix(in srgb, var(--t-border) 82%, transparent);
  border-radius: 5px;
  overflow: hidden;
}
.tbl-wrap.current-stock {
  background: rgba(9, 8, 7, 0.85);
  border: 1px solid #4E4537;
  border-radius: 2px;
}
.tbl-header, .tbl-row {
  display: flex;
  align-items: center;
  min-width: 0;
  padding: 0 8px;
}
.tbl-header {
  height: 30px;
  min-height: 30px;
  font-size: 11px;
  font-weight: 700;
  color: var(--t-header);
  border-bottom: 1px solid color-mix(in srgb, var(--t-border) 75%, transparent);
  background: rgba(255,255,255,0.025);
}
.tbl-body {
  flex: 1;
  overflow-y: auto;
  overflow-x: hidden;
}
.tbl-row {
  height: 28px;
  font-size: 12px;
  border-bottom: 1px solid rgba(255,255,255,0.07);
}
.tbl-row:hover { background: rgba(255,255,255,0.055); }
.cell {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
  flex-shrink: 0;
}
.cell.flex { flex: 1; min-width: 0; flex-shrink: 1; }
.cell.right { text-align: right; font-variant-numeric: tabular-nums; }
.cell.center { text-align: center; }
.cell.dead-gap {
  background: repeating-linear-gradient(
    45deg,
    rgba(255, 142, 88, 0.16),
    rgba(255, 142, 88, 0.16) 6px,
    rgba(255, 142, 88, 0.05) 6px,
    rgba(255, 142, 88, 0.05) 12px
  );
  border: 1px dashed rgba(255, 142, 88, 0.55);
  color: #FFB18A;
  font-size: 10px;
  text-align: center;
  height: 20px;
  line-height: 18px;
  border-radius: 3px;
}
.overflow-banner {
  background: rgba(250, 92, 92, 0.14);
  border: 1px solid rgba(250, 92, 92, 0.45);
  color: #FFB0B0;
  font-size: 11px;
  padding: 5px 8px;
  border-radius: 4px;
  margin-bottom: 6px;
}
.split-footer {
  height: 26px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  font-size: 11.5px;
  color: var(--t-muted);
  padding: 4px 2px 0;
}
.stolen-dot {
  font-size: 10px;
  font-weight: 700;
  color: #FF7878;
  background: rgba(250, 92, 92, 0.15);
  border: 1px solid rgba(250, 92, 92, 0.35);
  border-radius: 3px;
  padding: 0 4px;
  margin-left: 5px;
}

/* OptionsHost Form Rows */
.opt-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  padding: 4px 0;
}
.opt-label { font-size: 12.5px; color: #DFE3EE; }
.opt-right {
  display: flex;
  align-items: center;
  gap: 8px;
}
.opt-slider { width: 170px; accent-color: var(--t-accent); }
.opt-val {
  width: 44px;
  text-align: right;
  font-size: 12px;
  font-family: var(--t-mono);
  color: var(--t-text);
}
.opt-half-grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 8px;
  margin-top: 4px;
}
.submenu-hdr {
  display: flex;
  align-items: center;
  gap: 8px;
  width: 100%;
  background: var(--t-card-rgba);
  border: 1px solid var(--t-border);
  border-radius: 4px;
  padding: 6px 10px;
  color: var(--t-header);
  font-size: 12px;
  font-weight: 700;
  cursor: pointer;
  margin-top: 8px;
}
.submenu-body {
  background: rgba(8, 10, 16, 0.55);
  border: 1px solid color-mix(in srgb, var(--t-border) 60%, transparent);
  border-top: none;
  border-radius: 0 0 4px 4px;
  padding: 8px 12px;
  font-size: 11.5px;
  color: #BFC6D9;
  line-height: 1.5;
}

/* PortAuthority Rows */
.pa-row {
  display: flex;
  align-items: center;
  gap: 8px;
  padding: 6px 8px;
  border-bottom: 1px solid rgba(255,255,255,0.08);
  cursor: pointer;
  transition: background 0.12s;
}
.pa-row:hover { background: rgba(255,255,255,0.07); }
.pa-row.quest .pa-title { color: var(--t-header); }
.pa-arrows {
  display: flex;
  flex-direction: column;
  gap: 1px;
  font-size: 9px;
  color: #9DA6BF;
}
.pa-info { flex: 1; min-width: 0; }
.pa-title {
  font-size: 12.5px;
  color: #EEF0F6;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.pa-note {
  font-size: 11px;
  color: var(--t-muted);
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.pa-actions {
  display: flex;
  gap: 4px;
}
.pa-act {
  width: 22px;
  height: 22px;
  border-radius: 4px;
  border: 1px solid transparent;
  background: rgba(255,255,255,0.04);
  color: #C5CCE0;
  font-size: 11px;
  display: inline-flex;
  align-items: center;
  justify-content: center;
}
.pa-act:hover { border-color: var(--t-accent); color: #FFFFFF; }

/* DungeonDash HUD */
.dd-stage {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 20px;
  width: 100%;
  max-width: 760px;
}
.dd-hud-wrap {
  position: relative;
  padding: 26px 40px;
  display: flex;
  align-items: center;
  justify-content: center;
}
.dd-hud {
  position: relative;
  border-radius: 4px;
  padding: 5px 10px 7px;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  transition: width 0.15s, height 0.15s;
}
@keyframes ddPulse {
  0%, 100% { opacity: 0.16; }
  50% { opacity: 0.92; }
}
.dd-glow {
  position: absolute;
  border-radius: 6px;
  pointer-events: none;
  animation: ddPulse 1.1s ease-in-out infinite;
}
.dd-title-row {
  display: flex;
  align-items: center;
  gap: 5px;
  font-size: 11px;
  color: #DCE3D4;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.dd-time-row {
  display: flex;
  align-items: center;
  gap: 8px;
}
.dd-time {
  font-size: 22px;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
  line-height: 1;
}
.dd-bar-track {
  position: absolute;
  left: 0; right: 0; bottom: 0;
  height: 2px;
  background: rgba(255,255,255,0.12);
}
.dd-bar-fill {
  height: 100%;
  transition: width 0.2s;
}
.dd-context-menu {
  background: #121520;
  border: 1px solid var(--t-border);
  border-radius: 5px;
  min-width: 160px;
  padding: 4px 0;
  box-shadow: 0 12px 28px rgba(0,0,0,0.65);
}
.dd-context-item {
  padding: 6px 12px;
  font-size: 12px;
  color: #E4E8F4;
  cursor: pointer;
}
.dd-context-item:hover {
  background: color-mix(in srgb, var(--t-accent) 22%, #1D2234);
}
.dd-tooltip {
  background: rgba(11, 13, 21, 0.96);
  border: 1px solid var(--t-border);
  border-radius: 5px;
  padding: 8px 10px;
  font-size: 11.5px;
  line-height: 1.45;
  color: #DFE4F0;
  max-width: 240px;
}

/* Guild Store (AGS + TTC — native ESO/AGS sidebar chrome) */
.gs-outer {
  display: flex;
  flex-direction: column;
  gap: 10px;
  width: 100%;
  max-width: 920px;
}
.gs-preview-bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  padding: 6px 10px;
  border-radius: 6px;
  background: rgba(16, 19, 31, 0.82);
  border: 1px dashed #3A425E;
  font-size: 11px;
  color: #9DA6C2;
}
.gs-grid {
  display: grid;
  grid-template-columns: 276px 1fr;
  gap: 14px;
  width: 100%;
}
.ags-native-panel {
  background: rgba(15, 13, 10, 0.94);
  border: 1px solid #5B503B;
  box-shadow: inset 0 0 0 1px rgba(0,0,0,0.55);
  border-radius: 2px;
  padding: 10px 12px;
  display: flex;
  flex-direction: column;
  gap: 12px;
  font-size: 12px;
  color: #C5C29E;
}
.ags-native-banner {
  font-size: 10.5px;
  color: #A69D7E;
  background: rgba(255,255,255,0.03);
  border: 1px solid rgba(91,80,59,0.65);
  padding: 5px 7px;
  line-height: 1.35;
}
.ags-native-title {
  font-size: 12px;
  font-weight: 700;
  color: #C5C29E;
  text-transform: uppercase;
  letter-spacing: 0.4px;
  border-bottom: 1px solid #4A4131;
  padding-bottom: 3px;
  margin-bottom: 6px;
}
.ags-native-slider-track {
  height: 6px;
  background: #231E17;
  border: 1px solid #544A37;
  position: relative;
  margin: 4px 0 8px;
}
.ags-native-slider-fill {
  position: absolute;
  top: 0; bottom: 0;
  background: linear-gradient(180deg, #9C8A5C, #6A5D3B);
}
.ags-native-tier-bar {
  display: grid;
  grid-template-columns: repeat(6, 1fr);
  gap: 3px;
}
.ags-native-tier-btn {
  height: 28px;
  border-radius: 2px;
  border: 1px solid #5C523E;
  background: #1B1712;
  cursor: pointer;
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 10px;
  font-weight: 700;
}
.ags-native-tier-btn.off { opacity: 0.28; }
.ags-native-lck-row {
  display: flex;
  gap: 6px;
}
.ags-native-lck-btn {
  flex: 1;
  background: #1E1A14;
  color: #C5C29E;
  border: 1px solid #5C523E;
  border-radius: 2px;
  padding: 5px 6px;
  font-size: 11px;
  cursor: pointer;
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 5px;
}
.ags-native-lck-btn.active {
  background: #362E21;
  color: #F2E8B6;
  border-color: #B49B5E;
}

/* LootTrack dedicated stolen icon slot */
.lt-stolen-slot {
  width: 18px;
  height: 18px;
  flex-shrink: 0;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  margin-right: 4px;
}

/* Material World 2-row labeled filter grid */
.mw-filter-grid {
  display: grid;
  grid-template-columns: 1.05fr 1.15fr 1fr 0.9fr;
  gap: 8px;
  margin-bottom: 8px;
}
.mw-filter-field {
  display: flex;
  flex-direction: column;
  gap: 3px;
  min-width: 0;
}
.mw-filter-label {
  font-size: 10px;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.45px;
  color: var(--t-muted);
}
.mw-filter-field .eso-select {
  width: 100%;
  min-width: 0;
}

/* Port Authority mini icons & corner star badge */
.pa-ico {
  width: 18px;
  height: 18px;
  flex-shrink: 0;
  display: inline-flex;
  align-items: center;
  justify-content: center;
}
.pa-pin-marker {
  position: relative;
  width: 44px;
  height: 44px;
  border-radius: 50%;
  background: rgba(20, 18, 14, 0.82);
  border: 1.5px solid #9A8A62;
  display: flex;
  align-items: center;
  justify-content: center;
  color: #F0DF9B;
  box-shadow: 0 3px 10px rgba(0,0,0,0.65);
}
.pa-star-badge {
  position: absolute;
  top: -8px;
  right: -9px;
  line-height: 1;
  color: #FFD85A;
  text-shadow: 0 1px 4px rgba(0,0,0,0.95), 0 0 2px #000;
  pointer-events: none;
}

.gs-row {
  display: grid;
  grid-template-columns: 36px 1fr 84px 92px;
  align-items: center;
  gap: 10px;
  height: 50px;
  padding: 0 12px;
  border-bottom: 1px solid rgba(255,255,255,0.08);
}
.gs-row:hover { background: rgba(255,255,255,0.05); }
.gs-time-cell {
  display: flex;
  flex-direction: column;
  align-items: flex-end;
  justify-content: center;
  height: 100%;
  line-height: 1.15;
}
.gs-time-cell.current-bug {
  justify-content: flex-start;
  padding-top: 6px;
}

/* Guild Target Tag */
.gt-wrap {
  display: flex;
  flex-direction: column;
  gap: 20px;
  width: 100%;
  max-width: 660px;
}
.target-frame-card {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 4px;
  padding: 18px 24px 22px;
  border-radius: 8px;
  border: 1px solid rgba(255,255,255,0.12);
  background: rgba(8, 10, 16, 0.36);
}
.eso-hp-bar {
  width: 300px;
  height: 16px;
  background: linear-gradient(180deg, #9B2828, #631313);
  border: 1px solid #1E1A18;
  box-shadow: inset 0 1px 0 rgba(255,255,255,0.25);
  border-radius: 2px;
}
.bui-hp-bar {
  width: 320px;
  height: 22px;
  background: linear-gradient(180deg, #A32626, #5A1212);
  border: 1px solid #2A2F42;
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 0 8px;
  font-size: 11px;
  font-weight: 700;
  color: #FFFFFF;
}
.gt-tag {
  margin-top: 3px;
  font-size: 12.5px;
  font-weight: 600;
  color: var(--t-guild);
  text-shadow: 0 1px 3px rgba(0,0,0,0.95);
  max-width: 360px;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.gt-tag.pill {
  background: var(--t-surface-rgba);
  border: 1px solid color-mix(in srgb, var(--t-border) 85%, transparent);
  padding: 2px 9px;
  border-radius: 999px;
}

/* XML Audit Inspector */
.audit-wrap {
  width: 100%;
  max-width: 960px;
  display: flex;
  flex-direction: column;
  gap: 10px;
  align-self: flex-start;
}
.audit-summary {
  display: grid;
  grid-template-columns: repeat(4, 1fr);
  gap: 8px;
}
.audit-item {
  background: var(--t-card-rgba);
  border: 1px solid color-mix(in srgb, var(--t-border) 80%, transparent);
  border-left: 3px solid var(--t-info);
  border-radius: 5px;
  padding: 10px 12px;
  display: flex;
  flex-direction: column;
  gap: 5px;
}
.audit-item.error { border-left-color: var(--t-bad); }
.audit-item.warn { border-left-color: var(--t-warn); }
.sev-pill {
  font-size: 10px;
  font-weight: 700;
  text-transform: uppercase;
  padding: 2px 6px;
  border-radius: 3px;
}
.sev-pill.error { background: rgba(250,92,92,0.18); color: #FF9494; }
.sev-pill.warn { background: rgba(255,142,88,0.18); color: #FFB38E; }
.sev-pill.info { background: rgba(108,199,247,0.18); color: #96DAFF; }
.px-bar {
  height: 7px;
  background: rgba(255,255,255,0.08);
  border-radius: 999px;
  overflow: hidden;
  position: relative;
}
.px-fill {
  height: 100%;
  border-radius: 999px;
}

/* Modal Help Popup */
.modal-backdrop {
  position: fixed;
  inset: 0;
  background: rgba(5, 7, 12, 0.72);
  display: flex;
  align-items: center;
  justify-content: center;
  z-index: 100;
}
.toast {
  position: fixed;
  bottom: 18px;
  left: 50%;
  transform: translateX(-50%);
  background: #171B2B;
  color: #EEF0F6;
  border: 1px solid var(--t-accent);
  padding: 7px 14px;
  border-radius: 6px;
  font-size: 12px;
  z-index: 200;
  box-shadow: 0 8px 24px rgba(0,0,0,0.6);
}
</style>
</head>
<body>
<div class="studio-shell">
  <header class="studio-topbar">
    <div class="studio-brand">
      <span class="studio-dot"></span>
      <span>ESO-Addons UI Studio</span>
      <span class="studio-badge">Stage 1 · Offline</span>
    </div>

    <div class="seg" id="modeSeg">
      <button data-mode="proposed" class="active">Proposed</button>
      <button data-mode="current">Current (Live XML)</button>
      <button data-mode="sbs">Side-by-Side</button>
    </div>

    <select class="ctrl-select" id="screenSelect" title="Select screen to preview">
      <option value="hub">BasaTools Hub (7 Tabs)</option>
      <option value="mw-standalone">Material World (Standalone)</option>
      <option value="mw-settings">Material World (LAM Settings)</option>
      <option value="dd-hud">Dungeon Dash (HUD)</option>
      <option value="pa-map">Port Authority (Map &amp; Pins)</option>
      <option value="guild-store">Guild Store (AGS + TTC)</option>
      <option value="guild-target">Guild Target Tag</option>
      <option value="xml-audit">XML Audit Inspector</option>
    </select>

    <div class="topbar-group">
      <span class="topbar-label">Viewport</span>
      <select class="ctrl-select" id="viewportSelect">
        <option value="1920x1080-1">1920×1080 (1.0×)</option>
        <option value="1920x1080-0.85">1920×1080 (0.85×)</option>
        <option value="1366x768-1">1366×768 (1.0×)</option>
        <option value="min">Min Constraints</option>
      </select>
    </div>

    <div class="seg" id="bgSeg">
      <button data-bg="dark" class="active">Dark Tamriel</button>
      <button data-bg="bright">Bright Snow / Sky</button>
    </div>

    <div class="topbar-spacer"></div>
    <button class="ctrl-btn" id="toggleDrawerBtn">Hide Theme</button>
  </header>

  <div class="studio-body" id="studioBody">
    <main class="stage-scroll">
      <div class="stage-viewport bg-dark" id="stageViewport">
        <div class="vp-meta" id="vpMeta"></div>
        <div class="stage-content" id="stageContent"></div>
      </div>
    </main>

    <aside class="theme-drawer" id="themeDrawer">
      <div class="drawer-title">
        <span>Theme &amp; Color Adjuster</span>
      </div>

      <div class="drawer-section">
        <div style="font-size:11px;color:#8E94AA;font-weight:600;">Presets</div>
        <div class="preset-list" id="presetList"></div>
      </div>

      <div class="drawer-section">
        <div style="font-size:11px;color:#8E94AA;font-weight:600;">Live Palette Tokens</div>
        <div id="colorPickers"></div>
        <div class="range-field">
          <div style="display:flex;justify-content:space-between;">
            <span>Surface Opacity</span>
            <span id="opacityVal" style="font-family:var(--t-mono);color:#EEF0F6;">94%</span>
          </div>
          <input type="range" id="opacitySlider" min="70" max="100" step="1" value="94">
        </div>
        <div class="drawer-actions">
          <button id="resetPresetBtn">Reset Preset</button>
          <button id="copyLuaBtn">Copy Lua Palette</button>
        </div>
      </div>

      <div class="drawer-section">
        <div style="font-size:11px;color:#8E94AA;font-weight:600;">Quick Audit Summary</div>
        <div id="drawerAuditSummary" style="font-size:11.5px;line-height:1.5;color:#CDD3E4;"></div>
        <button class="ctrl-btn" id="openAuditBtn" style="width:100%;">Open XML Audit Inspector</button>
      </div>

      <div class="drawer-note">
        Drag the bottom-right grip on <b>BasaToolsWindow</b> or <b>MaterialWorldWindow</b> to test clipping and responsiveness live. All presets &amp; colors sync across the hub, Tweaks panel, HUD, and Guild Target Tag.
      </div>
    </aside>
  </div>
</div>

<div id="modalRoot"></div>
<div id="toastRoot"></div>

<script>
const AUDIT_DATA = __AUDIT_JSON__;
const THEME_PRESETS = __PRESETS_JSON__;

const state = {
  mode: "proposed",       // proposed | current | sbs
  screen: "hub",          // hub | mw-standalone | mw-settings | dd-hud | pa-map | guild-store | guild-target | xml-audit
  hubTab: "Tweaks",       // Tweaks | WritMatch | LootTrack | SalesRank | PortAuthority | DungeonDash | MaterialWorld
  viewport: "1920x1080-1",
  bg: "dark",
  drawerOpen: true,
  hubW: 860,
  hubH: 660,
  mwW: 780,
  mwH: 560,
  ltView: "table",        // log | table
  mwView: "summary",      // full | summary
  mwSubPage: "items",     // items | settings (in standalone window)
  mwHelpOpen: false,      // toggleable Help view inside standalone window
  mwDayFilter: "all",     // all | today | yesterday | d2
  mwCharFilter: "all",    // all | Galduri | Skagi | Tala
  mwCatFilter: "all",     // all | Writ | Hireling | World
  mwPriceSource: "ttc",   // ttc | npc | mm
  mwRetention: 3,
  mwShowInvBtn: true,
  mwSubmenuOpen: false,
  srPeriod: "week",
  srCopyMode: false,
  ttcEnabled: true,
  ttcBaseline: "suggested",
  ttcMinTier: 3,
  ttcMaxTier: 6,
  gsMode: "enabled",      // enabled | disabled | unpriced
  lckFilter: "unknown",
  ddState: "warning",     // preview | armed | running | warning | expired | stopwatch
  ddOpacity: 95,
  ddShowMenu: false,
  ddSoundStart: true,
  ddSoundWarn: true,
  ddSoundTimeUp: true,
  paStarSize: 24,
  paSortRecent: false,
  paSubmenuOpen: false,
  ddSubmenuOpen: false,
  gtCount: "2",           // 1 | 2 | 4
  gtPill: true,
  gtShowCaption: true,
  activePresetId: THEME_PRESETS[0].id,
  theme: Object.assign({}, THEME_PRESETS[0]),
};

const SVG_STOLEN = `<svg viewBox="0 0 16 16" width="13" height="13" fill="#FA5C5C" aria-label="Stolen"><path d="M8.5 1.5a1 1 0 0 1 1 1v4h.75V3.5a1 1 0 0 1 2 0v4.3l.5-.3a1 1 0 0 1 1.35.38c.26.47.1 1.07-.37 1.35l-2.6 2.85A3.5 3.5 0 0 1 8.55 13.5H6.6a3.4 3.4 0 0 1-3.1-2.02L2.1 8.15a1 1 0 0 1 1.72-1.02l1.18 1.52V3.25a1 1 0 0 1 2 0V6.5h.5v-4a1 1 0 0 1 1-1Z"/></svg>`;
const SVG_WAYSHRINE = `<svg viewBox="0 0 24 24" width="15" height="15" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-label="Wayshrine"><path d="M6 20h12"/><path d="M8 20v-7a4 4 0 0 1 8 0v7"/><path d="M12 4v3"/><path d="M5 10l2 1"/><path d="M19 10l-2 1"/><circle cx="12" cy="13" r="1.4" fill="currentColor" stroke="none"/></svg>`;
const SVG_WAYSHRINE_PIN = `<svg viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-label="Wayshrine pin"><path d="M5 20h14"/><path d="M7.5 20v-7a4.5 4.5 0 0 1 9 0v7"/><path d="M12 3.5v3.2"/><path d="M4.5 9.5l2.2 1.2"/><path d="M19.5 9.5l-2.2 1.2"/><circle cx="12" cy="13.5" r="1.8" fill="currentColor" stroke="none"/></svg>`;
const SVG_HOUSE = `<svg viewBox="0 0 24 24" width="15" height="15" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-label="House"><path d="M3 10.5L12 3l9 7.5"/><path d="M6 9.5V20h12V9.5"/><path d="M10 20v-5h4v5"/></svg>`;
const SVG_HOUSE_PIN = `<svg viewBox="0 0 24 24" width="23" height="23" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-label="House pin"><path d="M3 10.5L12 3l9 7.5"/><path d="M5.5 9.5V20h13V9.5"/><path d="M9.5 20v-5.5h5V20"/></svg>`;
const SVG_QUEST = `<svg viewBox="0 0 24 24" width="15" height="15" fill="#EEDB8C" stroke="#5B4D20" stroke-width="1" aria-label="Quest Objective"><path d="M12 2.5l8 9.5-8 9.5L4 12z"/></svg>`;

function playPreviewChime(kind) {
  try {
    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    if (!AudioCtx) return;
    const ctx = new AudioCtx();
    const now = ctx.currentTime;
    const freqs = kind === "start" ? [523.25, 659.25] : (kind === "warning" ? [587.33, 587.33] : [392.0, 293.66]);
    freqs.forEach((f, idx) => {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = kind === "timeup" ? "sawtooth" : "triangle";
      osc.frequency.setValueAtTime(f, now + idx * 0.14);
      gain.gain.setValueAtTime(0.001, now + idx * 0.14);
      gain.gain.exponentialRampToValueAtTime(0.08, now + idx * 0.14 + 0.02);
      gain.gain.exponentialRampToValueAtTime(0.001, now + idx * 0.14 + 0.16);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(now + idx * 0.14);
      osc.stop(now + idx * 0.14 + 0.18);
    });
  } catch {
    // Web Audio unavailable — toast notification still confirms sound key.
  }
}

const LOOT_SAMPLE = [
  { time: "14:22:08", src: "Writ", sub: "Blacksmith", from: "Daily Coffer", qty: 4, stolen: false, cat: "Material", item: "Tempering Alloy", col: "#EEDB8C" },
  { time: "14:22:09", src: "Writ", sub: "Clothier", from: "Daily Coffer", qty: 8, stolen: false, cat: "Material", item: "Dreugh Wax", col: "#EEDB8C" },
  { time: "14:21:40", src: "Hireling", sub: "Mail", from: "Pacrooti", qty: 2, stolen: false, cat: "Material", item: "Kuta", col: "#6CC7F7" },
  { time: "14:19:12", src: "World", sub: "Node", from: "Platinum Seam", qty: 6, stolen: false, cat: "Raw Mat", item: "Platinum Dust", col: "#52D67A" },
  { time: "14:17:55", src: "Treasure", sub: "Safebox", from: "Wayrest Bank", qty: 1, stolen: true, cat: "Treasure", item: "Ornate Gold Goblet of the Covenant", col: "#FA5C5C" },
  { time: "14:16:03", src: "World", sub: "Survey", from: "Glenumbra Survey", qty: 20, stolen: false, cat: "Raw Mat", item: "Ancestor Silk", col: "#52D67A" },
  { time: "14:15:21", src: "Pickpocket", sub: "Noble", from: "Mournhold Noble", qty: 1, stolen: true, cat: "Plan", item: "Praxis: Redguard Table, Grand", col: "#FF7878" },
  { time: "14:12:48", src: "Container", sub: "Trunk", from: "Imperial Trunk", qty: 3, stolen: false, cat: "Style", item: "Mundane Rune", col: "#DCE0E8" },
  { time: "14:10:02", src: "Writ", sub: "Jewelry", from: "Daily Coffer", qty: 1, stolen: false, cat: "Writ", item: "Sealed Jewelry Writ (67 Vouchers)", col: "#EEDB8C" },
  { time: "14:08:19", src: "Corpse", sub: "Boss", from: "Molag Kena", qty: 2, stolen: false, cat: "Gear", item: "Kena's Visage (Divines)", col: "#DC9EA6" },
  { time: "14:05:44", src: "Fishing", sub: "Foul", from: "Shadowfen", qty: 5, stolen: false, cat: "Bait", item: "Perfect Roe (Fish Fillet)", col: "#52D67A" },
  { time: "14:01:30", src: "World", sub: "Node", from: "Heartwood Oak", qty: 4, stolen: false, cat: "Furn", item: "Heartwood", col: "#52D67A" },
];

const MW_SAMPLE = [
  { item: "Dreugh Wax", qty: 14, cat: "Material", source: "Writ", day: "today", char: "Galduri", unit: 26400, col: "#6CC7F7" },
  { item: "Tempering Alloy", qty: 11, cat: "Material", source: "Writ", day: "today", char: "Skagi", unit: 14200, col: "#6CC7F7" },
  { item: "Chromium Grains", qty: 7, cat: "Material", source: "Writ", day: "today", char: "Galduri", unit: 38500, col: "#6CC7F7" },
  { item: "Rosin", qty: 9, cat: "Material", source: "Hireling", day: "yesterday", char: "Tala", unit: 9100, col: "#6CC7F7" },
  { item: "Kuta", qty: 5, cat: "Material", source: "Hireling", day: "yesterday", char: "Skagi", unit: 6800, col: "#6CC7F7" },
  { item: "Blacksmithing Survey: Craglorn", qty: 3, cat: "Survey", source: "Writ", day: "today", char: "Galduri", unit: 0, col: "#52D67A" },
  { item: "Clothier Survey: Glenumbra", qty: 2, cat: "Survey", source: "Writ", day: "d2", char: "Tala", unit: 0, col: "#52D67A" },
  { item: "Sealed Alchemy Writ (5 Vouchers)", qty: 4, cat: "Writ", source: "Writ", day: "yesterday", char: "Galduri", unit: 12000, col: "#EEDB8C" },
  { item: "Platinum Dust", qty: 68, cat: "Material", source: "World", day: "d2", char: "Skagi", unit: 160, col: "#6CC7F7" },
  { item: "Mundane Rune", qty: 22, cat: "Material", source: "World", day: "today", char: "Galduri", unit: 520, col: "#6CC7F7" },
];

function fmtGold(n) {
  if (!n || n <= 0) return "—";
  return Math.round(n).toLocaleString("en-US") + "g";
}

const SR_GUILDS = [
  { name: "The Loreseekers", trader: "Vivec City", rank: 4, sellers: 214, share: 3.8, gold: "1,420,000g", count: 38, tax: "99,400g", gap: "Next rank (#3 @Rival): +185,000g  ·  #1 (@Merchant): 3,150,000g", top3: "#1 @Merchant (3.15M)  ·  #2 @Tradecraft (2.02M)  ·  #3 @Rival (1.61M)", syncing: false },
  { name: "Loots Are Yours", trader: "Mournhold", rank: 1, sellers: 142, share: 6.4, gold: "890,500g", count: 21, tax: "62,335g", gap: "Lead over #2 (@Alchemist): +142,000g", top3: "#1 @MrBasa (890,500g)  ·  #2 @Alchemist (748,500g)  ·  #3 @Vella (610,000g)", syncing: false },
  { name: "Tamriel Trading Co.", trader: "Wayrest", rank: 28, sellers: 186, share: 0.9, gold: "215,000g", count: 9, tax: "15,050g", gap: "Next rank (#27 @Oak): +12,400g", top3: "#1 @Goldbaron (4.20M)  ·  #2 @Kael (2.90M)  ·  #3 @Mira (2.11M)", syncing: true },
  { name: "Shadowfen Social", trader: "No guild trader", rank: 0, sellers: 14, share: 0, gold: "0g", count: 0, tax: "0g", gap: "Unranked in this window", top3: "#1 @Breezy (45,000g)", syncing: false },
];

const PA_FAVS = [
  { kind: "quest", title: "Travel to Quest Objective", note: "Vvardenfell: Divine Conundrum" },
  { kind: "ws", title: "Vvardenfell: Vivec City Wayshrine", note: "Writs & trader turn-in" },
  { kind: "house", title: "Western Skyrim: Proudspire Manor", note: "(Outside) Near crafting tables" },
  { kind: "house", title: "@GuildHall's Grand Psijic Villa", note: "Attunable stations & parse dummy" },
  { kind: "ws", title: "Deshaan: Mournhold Wayshrine", note: "Pledges & guild kiosks" },
  { kind: "ws", title: "Craglorn: Belkarth Wayshrine", note: "Undiscovered on alt", dim: true },
];

const TTC_TIERS = [
  { id: 1, short: "Over", label: "Overpriced (< -5%)", col: "#FA4040" },
  { id: 2, short: "OK", label: "OK (-5% to +10%)", col: "#EBEBEB" },
  { id: 3, short: "Reas", label: "Reasonable (+10% to +25%)", col: "#2DC50E" },
  { id: 4, short: "Good", label: "Good (+25% to +40%)", col: "#3A92FF" },
  { id: 5, short: "Great", label: "Great (+40% to +60%)", col: "#A02EF7" },
  { id: 6, short: "BIN", label: "Buy It Now (+60%+)", col: "#EEC84B" },
];

function esc(s) {
  return String(s ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function hexToRgba(hex, alpha) {
  const clean = hex.replace("#", "");
  const r = parseInt(clean.slice(0, 2), 16) || 0;
  const g = parseInt(clean.slice(2, 4), 16) || 0;
  const b = parseInt(clean.slice(4, 6), 16) || 0;
  return `rgba(${r}, ${g}, ${b}, ${alpha})`;
}

function showToast(msg) {
  const root = document.getElementById("toastRoot");
  root.innerHTML = `<div class="toast">${esc(msg)}</div>`;
  clearTimeout(showToast._t);
  showToast._t = setTimeout(() => { root.innerHTML = ""; }, 2200);
}

function applyThemeVars() {
  const t = state.theme;
  const op = t.opacity / 100;
  const r = document.documentElement.style;
  r.setProperty("--t-surface", t.surface);
  r.setProperty("--t-card", t.card);
  r.setProperty("--t-border", t.border);
  r.setProperty("--t-accent", t.accent);
  r.setProperty("--t-header", t.header);
  r.setProperty("--t-guild", t.guildTag);
  r.setProperty("--t-opacity", String(op));
  r.setProperty("--t-surface-rgba", hexToRgba(t.surface, op));
  r.setProperty("--t-card-rgba", hexToRgba(t.card, Math.min(1, op - 0.02)));
}

function hexToEsoRgb(hex) {
  const c = hex.replace("#", "");
  const r = ((parseInt(c.slice(0, 2), 16) || 0) / 255).toFixed(3);
  const g = ((parseInt(c.slice(2, 4), 16) || 0) / 255).toFixed(3);
  const b = ((parseInt(c.slice(4, 6), 16) || 0) / 255).toFixed(3);
  return `{ ${r}, ${g}, ${b} }`;
}

function buildLuaPalette() {
  const t = state.theme;
  const op = (t.opacity / 100).toFixed(2);
  return `-- BasaTools Theme: ${t.name}
BasaTools.THEME = {
    surface  = "${t.surface}",  -- ${hexToEsoRgb(t.surface)}
    card     = "${t.card}",     -- ${hexToEsoRgb(t.card)}
    border   = "${t.border}",   -- ${hexToEsoRgb(t.border)}
    accent   = "${t.accent}",   -- ${hexToEsoRgb(t.accent)}
    header   = "${t.header}",   -- ${hexToEsoRgb(t.header)}
    guildTag = "${t.guildTag}", -- ${hexToEsoRgb(t.guildTag)}
    opacity  = ${op},
}`;
}

function getViewportSize() {
  if (state.viewport === "1920x1080-1") return { w: 1220, h: 760, label: "1920×1080 (1.0× scaled)" };
  if (state.viewport === "1920x1080-0.85") return { w: 1120, h: 720, label: "1920×1080 (0.85× UI scale)" };
  if (state.viewport === "1366x768-1") return { w: 1020, h: 610, label: "1366×768 Laptop (1.0×)" };
  return { w: 920, h: 560, label: "Min Constraints (840×500)" };
}

function applyPreset(presetId) {
  const found = THEME_PRESETS.find(p => p.id === presetId);
  if (!found) return;
  state.activePresetId = found.id;
  state.theme = Object.assign({}, found);
  applyThemeVars();
  renderDrawer();
  renderStage();
}

function renderDrawer() {
  const pl = document.getElementById("presetList");
  pl.innerHTML = THEME_PRESETS.map(p => `
    <button class="preset-btn ${p.id === state.activePresetId ? "active" : ""}" data-preset="${esc(p.id)}">
      <span>${esc(p.name)}</span>
      <span class="swatch-row">
        <span class="swatch-dot" style="background:${p.surface}"></span>
        <span class="swatch-dot" style="background:${p.border}"></span>
        <span class="swatch-dot" style="background:${p.accent}"></span>
        <span class="swatch-dot" style="background:${p.header}"></span>
      </span>
    </button>
  `).join("");
  pl.querySelectorAll("[data-preset]").forEach(btn => {
    btn.onclick = () => applyPreset(btn.dataset.preset);
  });

  const fields = [
    ["surface", "Surface"],
    ["card", "Card"],
    ["border", "Border"],
    ["accent", "Accent"],
    ["header", "Header"],
    ["guildTag", "Guild Tag"],
  ];
  const cp = document.getElementById("colorPickers");
  cp.innerHTML = fields.map(([key, label]) => `
    <label class="color-field">
      <span>${label}</span>
      <span class="color-hex">${state.theme[key].toUpperCase()}</span>
      <input type="color" data-color-key="${key}" value="${state.theme[key]}">
    </label>
  `).join("");
  cp.querySelectorAll("[data-color-key]").forEach(inp => {
    inp.oninput = () => {
      state.theme[inp.dataset.colorKey] = inp.value;
      applyThemeVars();
      inp.previousElementSibling.textContent = inp.value.toUpperCase();
    };
  });

  const opSlider = document.getElementById("opacitySlider");
  opSlider.value = state.theme.opacity;
  document.getElementById("opacityVal").textContent = `${state.theme.opacity}%`;

  const c = AUDIT_DATA.counts;
  document.getElementById("drawerAuditSummary").innerHTML =
    `Parsed <b>${AUDIT_DATA.filesParsed.length}</b> XML files (<b>${AUDIT_DATA.controlCount}</b> top-level/virtual controls).<br>` +
    `<span style="color:#FF9494">● ${c.error} errors</span> &nbsp; ` +
    `<span style="color:#FFB38E">● ${c.warn} warnings</span> &nbsp; ` +
    `<span style="color:#96DAFF">● ${c.info} info</span>`;
}

/* -------------------------------------------------------------------------
   Tab Content Renderers
   ------------------------------------------------------------------------- */
function renderTweaksTab(mode) {
  if (mode === "current") {
    return `
      <div class="eso-scroll" style="color:#CFDCBD;font-size:12px;">
        <div style="margin-bottom:10px;">Options below are saved for the whole account.</div>
        <div class="chk-row"><input type="checkbox" checked> Show gold per voucher on sealed master writs in inventory</div>
        <div style="position:relative;">
          <div class="chk-row" style="opacity:0.45;border:1px dashed #FA5C5C;padding:2px 4px;border-radius:3px;">
            <input type="checkbox" disabled> [HIDDEN CheckEelPie overlaps CheckIcon anchor!]
          </div>
          <div class="chk-row" style="position:relative;">
            <input type="checkbox" checked> Show a movable HUD icon to open this window
            <button class="eso-btn stock" style="position:absolute;left:436px;top:-2px;">Reset Position</button>
          </div>
        </div>
        <div class="chk-row" style="margin-top:8px;"><input type="checkbox" checked> Switch to free cursor when BasaTools opens</div>
        <div class="chk-row"><input type="checkbox" ${state.ttcEnabled ? "checked" : ""}> Show TTC deal ratings and filter in AwesomeGuildStore</div>
        <div style="display:flex;align-items:center;gap:8px;margin:4px 0 8px 26px;">
          <span>Deal baseline:</span>
          <select class="eso-select" style="width:260px;"><option>TTC Suggested (fallback Avg)</option></select>
        </div>
        <div class="chk-row"><input type="checkbox" checked> Add Character Knowledge filter to AwesomeGuildStore</div>
        <div class="chk-row"><input type="checkbox" checked> Auto-fetch all pages when an AGS filter is active</div>
        <div class="chk-row"><input type="checkbox" checked> Show shared guild(s) on target frame for guildmates</div>
        <div style="width:560px;height:2px;background:#4A4234;margin:14px 0 8px;" title="Fixed 560px width"></div>
        <div style="color:#EEDB8C;font-weight:700;margin-bottom:6px;">Sound Tester (fixed 560px divider)</div>
        <div style="display:flex;gap:8px;">
          <select class="eso-select" style="width:175px;"><option>ACHIEVEMENT</option></select>
          <select class="eso-select" style="width:275px;"><option>ACHIEVEMENT_AWARDED</option></select>
          <button class="eso-btn stock" style="width:80px;">Play</button>
        </div>
        <div class="overflow-banner" style="margin-top:10px;">
          Note: Current Tweaks panel has NO ZO_ScrollContainer (~404px content in 422px min height), CheckEelPie collides with CheckIcon, checkbox labels force 640px width, and SoundDivider is fixed at 560px.
        </div>
      </div>`;
  }

  return `
    <div class="eso-scroll">
      <div class="sec-header"><span class="sec-title">Window &amp; HUD</span><span class="sec-line"></span></div>
      <div class="eso-card">
        <div class="chk-row"><input type="checkbox" checked> <span>Switch to free cursor when BasaTools opens</span></div>
        <div class="chk-row">
          <input type="checkbox" checked>
          <span>Show movable floating HUD icon (default 80, 180)</span>
          <span class="spacer"></span>
          <button class="eso-btn" data-toast="HUD icon reset to (80, 180)">Reset HUD Position</button>
        </div>
      </div>

      <div class="sec-header"><span class="sec-title">Appearance &amp; Theme</span><span class="sec-line"></span></div>
      <div class="eso-card">
        <div class="opt-row">
          <span class="opt-label">Theme Preset</span>
          <div class="opt-right">
            <select class="eso-select" data-theme-preset style="min-width:190px;">
              ${THEME_PRESETS.map(p => `<option value="${esc(p.id)}" ${p.id === state.activePresetId ? "selected" : ""}>${esc(p.name)}</option>`).join("")}
            </select>
            <button class="eso-btn" data-open-drawer>Customize…</button>
          </div>
        </div>
        <div style="display:flex;gap:8px;margin-top:6px;align-items:center;font-size:11px;color:var(--t-muted);">
          <span>Active tokens:</span>
          <span class="swatch-dot" style="width:14px;height:14px;background:var(--t-surface)"></span>Surface
          <span class="swatch-dot" style="width:14px;height:14px;background:var(--t-border)"></span>Border
          <span class="swatch-dot" style="width:14px;height:14px;background:var(--t-accent)"></span>Accent
          <span class="swatch-dot" style="width:14px;height:14px;background:var(--t-header)"></span>Header
          <span class="swatch-dot" style="width:14px;height:14px;background:var(--t-guild)"></span>Guild Tag
        </div>
      </div>

      <div class="sec-header"><span class="sec-title">Inventory &amp; Writs</span><span class="sec-line"></span></div>
      <div class="eso-card">
        <div class="chk-row">
          <input type="checkbox" checked>
          <span>Show gold per voucher on sealed master writs in inventory</span>
          <span class="spacer"></span>
          <span style="font-size:10.5px;color:var(--t-ok);">WritWorthy OK</span>
        </div>
      </div>

      <div class="sec-header"><span class="sec-title">Guild Store (AGS &amp; TTC)</span><span class="sec-line"></span></div>
      <div class="eso-card">
        <div class="chk-row">
          <input type="checkbox" data-ttc-toggle ${state.ttcEnabled ? "checked" : ""}>
          <span>Show TTC deal ratings and filter in AwesomeGuildStore</span>
        </div>
        <div class="opt-row ${state.ttcEnabled ? "" : "disabled"}" style="padding-left:22px;">
          <span class="opt-label" style="font-size:12px;">Deal baseline:</span>
          <select class="eso-select" style="width:240px;" data-ttc-baseline ${state.ttcEnabled ? "" : "disabled"}>
            <option value="suggested" ${state.ttcBaseline === "suggested" ? "selected" : ""}>TTC Suggested (fallback Avg)</option>
            <option value="saleAvg" ${state.ttcBaseline === "saleAvg" ? "selected" : ""}>TTC Sale Average</option>
            <option value="avg" ${state.ttcBaseline === "avg" ? "selected" : ""}>TTC Listing Average</option>
          </select>
        </div>
        <div class="chk-row"><input type="checkbox" checked> <span>Add Character Knowledge filter to AwesomeGuildStore</span></div>
        <div class="chk-row"><input type="checkbox" checked> <span>Auto-fetch all pages when an AGS filter is active</span></div>
      </div>

      <div class="sec-header"><span class="sec-title">Targeting / Social</span><span class="sec-line"></span></div>
      <div class="eso-card">
        <div class="chk-row">
          <input type="checkbox" checked>
          <span>Show shared guild(s) on target frame for guildmates</span>
          <span class="spacer"></span>
          <span class="gt-tag pill" style="font-size:11px;margin:0;">&lt;Loots Are Yours&gt;</span>
        </div>
      </div>

      <div class="sec-header"><span class="sec-title">Sound Tester</span><span class="sec-line"></span></div>
      <div class="eso-card">
        <div style="display:flex;gap:8px;align-items:center;">
          <select class="eso-select" style="width:155px;flex-shrink:0;"><option>BATTLEGROUND</option><option>ACHIEVEMENT</option><option>INTERFACE</option></select>
          <select class="eso-select" style="flex:1;min-width:120px;"><option>BATTLEGROUND_ONE_MINUTE_WARNING</option></select>
          <button class="eso-btn" data-toast="Played SOUNDS.BATTLEGROUND_ONE_MINUTE_WARNING" style="flex-shrink:0;">Play</button>
        </div>
      </div>
    </div>`;
}

function renderWritMatchTab(mode) {
  const btns = ["Match writs", "Show LLC queue", "Clear LLC queue", "Kick improve", "Drop orphan jobs"];
  const output = `<span style="color:#EEDB8C;font-weight:700;">WritMatch</span>
<span style="color:#52D67A;">Complete</span>
  <span style="color:#52D67A;">Sealed Blacksmithing Writ → Rubedite Greatsword</span>
<span style="color:#6CC7F7;">Improve (queued)</span>
  <span style="color:#6CC7F7;">Sealed Clothier Writ → Ancestor Silk Robe  Epic → Legendary (queued)</span>
<span style="color:#FF8E58;">Orphans (still queued, writ not in bag)</span>
  <span style="color:#FF8E58;">WritWorthy  set=41 (Law of Julianos)</span>
<span style="color:#DCE0EC;">1 complete, 1 improve queued, 0 unmatched, 1 orphan.</span>`;

  if (mode === "current") {
    return `
      <div class="btn-grid-2x3">${btns.map(b => `<button class="eso-btn stock">${esc(b)}</button>`).join("")}</div>
      <div style="font-size:12px;color:#CFDCBD;margin-bottom:4px;display:flex;justify-content:space-between;">
        <span>Output</span><button class="eso-btn stock" style="height:24px;padding:0 12px;">Clear</button>
      </div>
      <div class="editbox-out current-stock">${output}</div>`;
  }
  return `
    <div class="pill-bar" style="margin-bottom:8px;">
      ${btns.map((b, i) => `<button class="eso-btn ${i === 0 ? "active" : ""}" data-toast="Ran ${esc(b)}">${esc(b)}</button>`).join("")}
      <span style="flex:1;"></span>
      <button class="eso-btn" data-toast="Output cleared">Clear</button>
    </div>
    <div class="editbox-out">${output}</div>`;
}

function renderLootTrackTab(mode, panelW) {
  const usableW = Math.max(300, panelW - 24);
  if (mode === "current") {
    // Reproduce exact 783px fixed-column overflow from BasaToolsLootTrack.xml
    return `
      <div class="chk-row" style="gap:20px;margin-bottom:6px;">
        <label style="display:flex;align-items:center;gap:6px;"><input type="checkbox" checked> Enable</label>
        <label style="display:flex;align-items:center;gap:6px;"><input type="checkbox" checked> Chat Output</label>
        <span class="spacer"></span>
        <button class="eso-btn stock">Clear</button>
      </div>
      <div style="display:flex;gap:8px;margin-bottom:8px;">
        <button class="eso-btn stock" style="width:130px;">Raw Text Log</button>
        <button class="eso-btn stock" style="width:130px;">Data Table</button>
      </div>
      <div class="overflow-banner">
        REAL XML OVERFLOW: Columns before Item total 783px vs. ${usableW}px usable width → Stolen, Category &amp; Item clip right!
      </div>
      <div class="tbl-wrap current-stock">
        <div class="tbl-header" style="width:860px;">
          <span class="cell" style="width:28px;"></span>
          <span class="cell" style="width:72px;margin-right:6px;">Time</span>
          <span class="cell" style="width:120px;margin-right:6px;">Source Type</span>
          <span class="cell" style="width:136px;margin-right:6px;">Sub-Source</span>
          <span class="cell" style="width:175px;margin-right:6px;">Source Name</span>
          <span class="cell right" style="width:44px;margin-right:6px;">Qty</span>
          <span class="cell center" style="width:66px;margin-right:6px;">Stolen</span>
          <span class="cell" style="width:96px;margin-right:6px;">Category</span>
          <span class="cell" style="width:90px;">Item</span>
        </div>
        <div class="tbl-body">
          ${LOOT_SAMPLE.map(r => `
            <div class="tbl-row" style="width:860px;color:${r.col};">
              <span class="cell" style="width:28px;">◈</span>
              <span class="cell" style="width:72px;margin-right:6px;">${r.time}</span>
              <span class="cell" style="width:120px;margin-right:6px;">${r.src}</span>
              <span class="cell" style="width:136px;margin-right:6px;">${r.sub}</span>
              <span class="cell" style="width:175px;margin-right:6px;">${esc(r.from)}</span>
              <span class="cell right" style="width:44px;margin-right:6px;">${r.qty}</span>
              <span class="cell center" style="width:66px;margin-right:6px;">${r.stolen ? "Yes" : ""}</span>
              <span class="cell" style="width:96px;margin-right:6px;">${r.cat}</span>
              <span class="cell" style="width:90px;">${esc(r.item)}</span>
            </div>
          `).join("")}
        </div>
      </div>`;
  }

  return `
    <div style="display:flex;align-items:center;gap:14px;">
      <label class="chk-row"><input type="checkbox" checked> <span>Enable Tracking</span></label>
      <label class="chk-row"><input type="checkbox" checked> <span>Chat Output</span></label>
      <span style="flex:1;"></span>
      <button class="eso-btn" data-toast="Cleared session loot log">Clear</button>
    </div>
    <div class="view-tabs">
      <div class="view-tab ${state.ltView === "log" ? "active" : ""}" data-lt-view="log">Raw Text Log</div>
      <div class="view-tab ${state.ltView === "table" ? "active" : ""}" data-lt-view="table">Data Table <span class="count-pill">${LOOT_SAMPLE.length}</span></div>
    </div>
    ${state.ltView === "log" ? `
      <div class="editbox-out">${LOOT_SAMPLE.map(r => `[${r.time}] [LTT] ${r.cat} | Source: [${r.src}/${r.sub}] ${esc(r.from)} | Item: ${r.stolen ? "[Stolen] " : ""}${r.qty}x ${esc(r.item)}`).join("\n")}</div>
    ` : `
      <div class="tbl-wrap">
        <div class="tbl-header">
          <span class="lt-stolen-slot" title="Stolen indicator"></span>
          <span class="cell flex">Item (flexible)</span>
          <span class="cell right" style="width:38px;margin-right:8px;">Qty</span>
          <span class="cell" style="width:66px;margin-right:8px;">Cat</span>
          <span class="cell" style="width:110px;margin-right:8px;">From</span>
          <span class="cell" style="width:74px;margin-right:8px;">Source</span>
          <span class="cell right" style="width:58px;">Time</span>
        </div>
        <div class="tbl-body">
          ${LOOT_SAMPLE.map(r => `
            <div class="tbl-row" style="color:${r.col};" title="${esc((r.stolen ? "[Stolen] " : "") + r.src + "/" + r.sub + " — " + r.from + " — " + r.item)}">
              <span class="lt-stolen-slot" title="${r.stolen ? "Stolen item (inventory_stolenItem_icon.dds)" : ""}">${r.stolen ? SVG_STOLEN : ""}</span>
              <span class="cell flex">◈ ${esc(r.item)}</span>
              <span class="cell right" style="width:38px;margin-right:8px;">${r.qty}</span>
              <span class="cell" style="width:66px;margin-right:8px;">${r.cat}</span>
              <span class="cell" style="width:110px;margin-right:8px;">${esc(r.from)}</span>
              <span class="cell" style="width:74px;margin-right:8px;">${r.src}</span>
              <span class="cell right" style="width:58px;color:var(--t-muted);">${r.time}</span>
            </div>
          `).join("")}
        </div>
      </div>
    `}`;
}

function renderSalesRankTab(mode) {
  const periods = [
    ["week", "This Week"],
    ["lastweek", "Last Week"],
    ["1d", "24h"],
    ["7d", "7d"],
    ["14d", "14d"],
    ["30d", "30d"],
  ];
  const plainText = `SalesRank — This Trading Week (2026-12-22 to 2026-12-26)
Total (@MrBasa): 2,525,500g  ·  68 sales  ·  176,785g tax  (3/4 guilds)
--------------------------------------------------------

The Loreseekers  (Trader: Vivec City)
• Rank: #4 of 214 sellers (3.8% of guild)  ·  1,420,000g  ·  38 sales  ·  99,400g tax
• Next rank (#3 @Rival): +185,000g  ·  #1 (@Merchant): 3,150,000g

Loots Are Yours  (Trader: Mournhold)
• Rank: #1 of 142 sellers (6.4% of guild)  ·  890,500g  ·  21 sales  ·  62,335g tax
• Lead over #2 (@Alchemist): +142,000g

Tamriel Trading Co.  (Trader: Wayrest)  [syncing]
• Rank: #28 of 186 sellers (0.9% of guild)  ·  215,000g  ·  9 sales  ·  15,050g tax`;

  if (mode === "current") {
    return `
      <div class="btn-grid-2x3">${periods.map(([, lbl]) => `<button class="eso-btn stock">${lbl}</button>`).join("")}</div>
      <div style="font-size:12px;color:#CFDCBD;margin-bottom:4px;display:flex;justify-content:space-between;">
        <span>Output</span><button class="eso-btn stock" style="height:24px;padding:0 12px;">Clear</button>
      </div>
      <div class="editbox-out current-stock">${esc(plainText.replace("[syncing]", "(syncing)"))}</div>`;
  }

  return `
    <div class="pill-bar">
      ${periods.map(([id, lbl]) => `<button class="eso-btn ${state.srPeriod === id ? "active" : ""}" data-sr-period="${id}">${lbl}</button>`).join("")}
      <span style="flex:1;"></span>
      <button class="eso-btn ${state.srCopyMode ? "active" : ""}" data-sr-copy>${state.srCopyMode ? "Dashboard View" : "Copy Text"}</button>
    </div>
    ${state.srCopyMode ? `
      <div class="editbox-out" style="margin-top:10px;">${esc(plainText)}</div>
    ` : `
      <div class="kpi-strip">
        <div class="kpi-card"><div class="kpi-label">Total Sales</div><div class="kpi-val gold">2,525,500g</div></div>
        <div class="kpi-card"><div class="kpi-label">Sales Count</div><div class="kpi-val">68</div></div>
        <div class="kpi-card"><div class="kpi-label">Guild Tax</div><div class="kpi-val">176,785g</div></div>
        <div class="kpi-card"><div class="kpi-label">Active Guilds</div><div class="kpi-val ok">3 / 4</div></div>
      </div>
      <div class="eso-scroll">
        ${SR_GUILDS.map(g => `
          <div class="guild-card">
            <div class="guild-card-top">
              <span class="guild-name">${esc(g.name)}</span>
              <span class="guild-trader">· ${esc(g.trader)}</span>
              ${g.syncing ? `<span class="sync-pill">[syncing]</span>` : ""}
              <span style="flex:1;"></span>
              ${g.rank > 0
                ? `<span class="rank-badge">#${g.rank} / ${g.sellers} (${g.share}%)</span>`
                : `<span class="rank-badge muted">Unranked</span>`}
            </div>
            <div class="guild-card-mid">
              <span style="color:var(--t-header);font-weight:700;">${g.gold}</span>
              <span>${g.count} sales</span>
              <span>Tax: ${g.tax}</span>
              <span style="color:var(--t-info);">${esc(g.gap)}</span>
            </div>
            <div class="guild-card-sub">Top 3: ${esc(g.top3)}</div>
          </div>
        `).join("")}
      </div>
    `}`;
}

function renderMaterialWorldPanel(mode, panelW) {
  const isSummary = state.mwView === "summary";
  const mult = state.mwPriceSource === "npc" ? 0.08 : (state.mwPriceSource === "mm" ? 0.94 : 1.0);
  const filtered = MW_SAMPLE.filter(r =>
    (state.mwDayFilter === "all" || r.day === state.mwDayFilter) &&
    (state.mwCharFilter === "all" || r.char === state.mwCharFilter) &&
    (state.mwCatFilter === "all" || r.source === state.mwCatFilter)
  );
  const grandTotal = filtered.reduce((acc, r) => acc + Math.round(r.unit * mult) * r.qty, 0);
  const dayLabels = { all: "All Days", today: "Today", yesterday: "Yesterday", d2: "2026-12-24" };
  const priceLabels = { ttc: "TTC", npc: "NPC vendor", mm: "Master Merchant" };

  if (mode === "current") {
    const rightFixed = 18 + 95 + 10 + 90 + 8 + 125 + 8 + 98 + 10 + 48 + 8 + 32;
    const itemW = Math.max(20, (panelW - 24) - rightFixed);
    const curFilters = `
      <div style="display:flex;flex-wrap:wrap;align-items:center;gap:6px;margin-bottom:8px;">
        <label class="chk-row" style="margin-right:8px;"><input type="checkbox" checked> <span>Enable</span></label>
        <label class="chk-row" style="margin-right:8px;"><input type="checkbox" data-mw-summary ${isSummary ? "checked" : ""}> <span>Summary</span></label>
        <span style="flex:1;"></span>
        <select class="eso-select" style="width:140px;"><option>TTC Price</option><option>NPC Vendor</option><option>MM</option></select>
        <select class="eso-select" style="width:118px;"><option>Today</option><option>Yesterday</option></select>
        <select class="eso-select" style="width:112px;"><option>All chars</option><option>Galduri</option></select>
        <select class="eso-select" style="width:108px;"><option>All cats</option><option>Writ</option></select>
      </div>`;
    return `
      ${curFilters}
      <div class="overflow-banner">
        CURRENT XML: Filter dropdowns wrap awkwardly, right columns total 550px → Item shrinks to ~${Math.round(itemW)}px${isSummary ? " AND hiding Character leaves a 133px dead hole!" : ""}.
      </div>
      <div class="tbl-wrap current-stock">
        <div class="tbl-header">
          <span class="cell" style="width:26px;"></span>
          <span class="cell flex" style="min-width:28px;">Item</span>
          <span class="cell right" style="width:48px;margin-left:8px;">Qty</span>
          <span class="cell" style="width:98px;margin-left:10px;">Category</span>
          ${isSummary
            ? `<span class="cell dead-gap" style="width:125px;margin-left:8px;">133px DEAD GAP</span>`
            : `<span class="cell" style="width:125px;margin-left:8px;">Character</span>`}
          <span class="cell right" style="width:90px;margin-left:8px;">Unit</span>
          <span class="cell right" style="width:95px;margin-left:10px;">Total</span>
        </div>
        <div class="tbl-body">
          ${MW_SAMPLE.map(r => `
            <div class="tbl-row" style="color:${r.col};">
              <span class="cell" style="width:26px;">✦</span>
              <span class="cell flex" style="min-width:28px;">${esc(r.item)}</span>
              <span class="cell right" style="width:48px;margin-left:8px;">${r.qty}</span>
              <span class="cell" style="width:98px;margin-left:10px;">${r.cat}</span>
              ${isSummary
                ? `<span class="cell dead-gap" style="width:125px;margin-left:8px;opacity:0.45;"></span>`
                : `<span class="cell" style="width:125px;margin-left:8px;">${r.char}</span>`}
              <span class="cell right" style="width:90px;margin-left:8px;color:#4A9EFF;">${fmtGold(r.unit)}</span>
              <span class="cell right" style="width:95px;margin-left:10px;color:#E8CC38;">${fmtGold(r.unit * r.qty)}</span>
            </div>
          `).join("")}
        </div>
      </div>
      <div style="font-size:12px;color:#CFDCBD;padding-top:4px;">10 row(s)   ·   Total ${fmtGold(MW_SAMPLE.reduce((a,r)=>a+r.unit*r.qty,0))}</div>`;
  }

  const row1 = `
    <div style="display:flex;align-items:center;gap:12px;margin-bottom:8px;">
      <label class="chk-row"><input type="checkbox" checked> <span>Enable Tracking</span></label>
      <span style="flex:1;"></span>
      <div class="seg" title="Choose how Material World rows are grouped">
        <button data-mw-view="full" class="${isSummary ? "" : "active"}" title="Show one row per item per character and source (Writ, Hireling, World).">By Character</button>
        <button data-mw-view="summary" class="${isSummary ? "active" : ""}" title="Stack identical items across characters and days (hides Character column).">Combined</button>
      </div>
    </div>`;

  const row2 = `
    <div class="mw-filter-grid">
      <div class="mw-filter-field">
        <span class="mw-filter-label">Price</span>
        <select class="eso-select" data-mw-price>
          <option value="ttc" ${state.mwPriceSource === "ttc" ? "selected" : ""}>TTC</option>
          <option value="npc" ${state.mwPriceSource === "npc" ? "selected" : ""}>NPC vendor</option>
          <option value="mm" ${state.mwPriceSource === "mm" ? "selected" : ""}>Master Merchant</option>
        </select>
      </div>
      <div class="mw-filter-field">
        <span class="mw-filter-label">Day</span>
        <select class="eso-select" data-mw-day>
          <option value="all" ${state.mwDayFilter === "all" ? "selected" : ""}>All</option>
          <option value="today" ${state.mwDayFilter === "today" ? "selected" : ""}>Today (Dec 26)</option>
          <option value="yesterday" ${state.mwDayFilter === "yesterday" ? "selected" : ""}>Yesterday (Dec 25)</option>
          <option value="d2" ${state.mwDayFilter === "d2" ? "selected" : ""}>2026-12-24</option>
        </select>
      </div>
      <div class="mw-filter-field">
        <span class="mw-filter-label">Character</span>
        <select class="eso-select" data-mw-char>
          <option value="all" ${state.mwCharFilter === "all" ? "selected" : ""}>All</option>
          <option value="Galduri" ${state.mwCharFilter === "Galduri" ? "selected" : ""}>Galduri</option>
          <option value="Skagi" ${state.mwCharFilter === "Skagi" ? "selected" : ""}>Skagi</option>
          <option value="Tala" ${state.mwCharFilter === "Tala" ? "selected" : ""}>Tala</option>
        </select>
      </div>
      <div class="mw-filter-field">
        <span class="mw-filter-label">Category</span>
        <select class="eso-select" data-mw-cat>
          <option value="all" ${state.mwCatFilter === "all" ? "selected" : ""}>All</option>
          <option value="Writ" ${state.mwCatFilter === "Writ" ? "selected" : ""}>Writ</option>
          <option value="Hireling" ${state.mwCatFilter === "Hireling" ? "selected" : ""}>Hireling</option>
          <option value="World" ${state.mwCatFilter === "World" ? "selected" : ""}>World</option>
        </select>
      </div>
    </div>`;

  return `
    ${row1}
    ${row2}
    <div class="tbl-wrap">
      <div class="tbl-header">
        <span class="cell flex">Item ${isSummary ? "(+110px reclaimed!)" : "(+108px wider!)"}</span>
        <span class="cell right" style="width:42px;margin-left:6px;">Qty</span>
        <span class="cell" style="width:74px;margin-left:6px;">Category</span>
        ${isSummary ? "" : `<span class="cell" style="width:104px;margin-left:6px;">Character</span>`}
        <span class="cell right" style="width:76px;margin-left:6px;">Unit</span>
        <span class="cell right" style="width:84px;margin-left:6px;">Total</span>
      </div>
      <div class="tbl-body">
        ${filtered.length === 0 ? `<div style="padding:18px;text-align:center;color:var(--t-muted);">No matching items for the selected filters.</div>` : filtered.map(r => {
          const unit = Math.round(r.unit * mult);
          return `
            <div class="tbl-row" style="color:${r.col};">
              <span class="cell flex">✦ ${esc(r.item)}</span>
              <span class="cell right" style="width:42px;margin-left:6px;">${r.qty}</span>
              <span class="cell" style="width:74px;margin-left:6px;">${r.cat}</span>
              ${isSummary ? "" : `<span class="cell" style="width:104px;margin-left:6px;">${r.char}</span>`}
              <span class="cell right" style="width:76px;margin-left:6px;color:#6CC7F7;">${fmtGold(unit)}</span>
              <span class="cell right" style="width:84px;margin-left:6px;color:var(--t-header);font-weight:700;">${fmtGold(unit * r.qty)}</span>
            </div>`;
        }).join("")}
      </div>
    </div>
    <div class="split-footer">
      <span>${filtered.length} ${isSummary ? "stacked item(s)" : "row(s)"} · ${dayLabels[state.mwDayFilter]} · ${state.mwCharFilter === "all" ? "All characters" : state.mwCharFilter} · ${state.mwCatFilter === "all" ? "All categories" : state.mwCatFilter} · ${priceLabels[state.mwPriceSource]}</span>
      <span style="color:var(--t-header);font-weight:700;font-variant-numeric:tabular-nums;">Total: ${fmtGold(grandTotal)}</span>
    </div>`;
}

function renderMwSettings(mode) {
  if (mode === "current") {
    return `
      <div class="eso-scroll">
        <div class="chk-row"><input type="checkbox" checked> <span>Enable recording</span></div>
        <div class="chk-row"><input type="checkbox" data-mw-summary ${state.mwView === "summary" ? "checked" : ""}> <span>Summary view</span></div>
        <div class="chk-row"><input type="checkbox" data-mw-invbtn ${state.mwShowInvBtn ? "checked" : ""}> <span>Show button in Inventory &amp; Craft Bag</span></div>
        <div class="opt-row">
          <span class="opt-label">History retention (days)</span>
          <div class="opt-right">
            <input type="range" class="opt-slider" min="1" max="7" step="1" value="${state.mwRetention}" data-mw-retention>
            <span class="opt-val">${state.mwRetention}d</span>
          </div>
        </div>
        <div class="opt-row">
          <span class="opt-label">Price source</span>
          <select class="eso-select" style="width:222px;" data-mw-price>
            <option value="npc" ${state.mwPriceSource === "npc" ? "selected" : ""}>NPC vendor</option>
            <option value="ttc" ${state.mwPriceSource === "ttc" ? "selected" : ""}>Tamriel Trade Centre</option>
            <option value="mm" ${state.mwPriceSource === "mm" ? "selected" : ""}>Master Merchant</option>
          </select>
        </div>
        <button class="eso-btn stock" style="width:100%;margin-top:8px;" data-mw-open-items>Open Material World</button>
        <div style="font-size:11.5px;color:#B0B8A8;margin-top:10px;line-height:1.45;"><b>How to Use</b><br>Material World tracks world materials, survey caches, daily-writ rewards, and hireling mail over a configurable 1–7 day window (default 3 days).</div>
      </div>`;
  }
  return `
    <div class="eso-scroll">
      <div class="sec-header"><span class="sec-title">Tracking &amp; Display</span><span class="sec-line"></span></div>
      <div class="eso-card">
        <div class="chk-row"><input type="checkbox" checked> <span>Enable Tracking</span></div>
        <div class="chk-row"><input type="checkbox" data-mw-summary ${state.mwView === "summary" ? "checked" : ""}> <span>Combine identical items (Summary)</span></div>
        <div style="font-size:11px;color:var(--t-muted);margin:-2px 0 6px 22px;line-height:1.35;">
          Stacks duplicate items across characters &amp; days (hides Character column). Syncs with the By Character / Combined switch in Material World.
        </div>
        <div class="chk-row"><input type="checkbox" data-mw-invbtn ${state.mwShowInvBtn ? "checked" : ""}> <span>Show button in Inventory &amp; Craft Bag</span></div>
      </div>

      <div class="sec-header"><span class="sec-title">Data &amp; Pricing</span><span class="sec-line"></span></div>
      <div class="eso-card">
        <div class="opt-row">
          <span class="opt-label">History retention (days)</span>
          <div class="opt-right">
            <input type="range" class="opt-slider" min="1" max="7" step="1" value="${state.mwRetention}" data-mw-retention>
            <span class="opt-val">${state.mwRetention}d</span>
          </div>
        </div>
        <div class="opt-row">
          <span class="opt-label">Price Source</span>
          <select class="eso-select" style="width:222px;" data-mw-price>
            <option value="npc" ${state.mwPriceSource === "npc" ? "selected" : ""}>NPC vendor</option>
            <option value="ttc" ${state.mwPriceSource === "ttc" ? "selected" : ""}>Tamriel Trade Centre</option>
            <option value="mm" ${state.mwPriceSource === "mm" ? "selected" : ""}>Master Merchant</option>
          </select>
        </div>
        <button class="eso-btn active" style="width:100%;margin-top:8px;" data-mw-open-items>Open Material World</button>
      </div>

      <button class="submenu-hdr" data-mw-sub>${state.mwSubmenuOpen ? "▾" : "▸"} How to Use</button>
      ${state.mwSubmenuOpen ? `<div class="submenu-body">Material World tracks world materials, survey caches, daily-writ rewards, and hireling mail over a configurable 1–7 day window (default 3 days). Vendor buys, guild-store buys, gold, and player mail are ignored. Open it anytime from the Inventory/Craft Bag footer icon, your Controls keybind, the button above, or /mw (/materialworld).</div>` : ""}
    </div>`;
}

function renderPortAuthorityTab(mode) {
  const rows = PA_FAVS.slice();
  if (state.paSortRecent) rows.reverse();
  const listHtml = rows.map(r => `
    <div class="pa-row ${r.kind === "quest" && mode === "proposed" ? "quest" : ""}" style="${r.dim ? "opacity:0.55;" : ""}">
      <div class="pa-arrows"><span>▲</span><span>▼</span></div>
      <span class="pa-ico" style="color:${r.kind === "quest" ? "#EEDB8C" : (r.kind === "house" ? "#A8D4FF" : "#DCE3CE")};">${r.kind === "quest" ? SVG_QUEST : (r.kind === "house" ? SVG_HOUSE : SVG_WAYSHRINE)}</span>
      <div class="pa-info">
        <div class="pa-title">${esc(r.title)}</div>
        <div class="pa-note">${esc(r.note)}</div>
      </div>
      <div class="pa-actions">
        <span class="pa-act" title="Travel">➤</span>
        ${r.kind === "quest" ? "" : `<span class="pa-act" title="Edit">✎</span><span class="pa-act" title="Remove">×</span>`}
      </div>
    </div>
  `).join("");

  return `
    <div class="eso-scroll">
      ${mode === "proposed" ? `<div class="sec-header"><span class="sec-title">Travel &amp; Map Settings</span><span class="sec-line"></span></div>` : ""}
      <div class="${mode === "proposed" ? "eso-card" : ""}">
        <div class="chk-row"><input type="checkbox"> <span>Bypass fast-travel confirmation dialog</span></div>
        <div class="chk-row"><input type="checkbox" checked> <span>Show favorite star on map icons</span></div>
        <div class="chk-row"><input type="checkbox" data-pa-recent ${state.paSortRecent ? "checked" : ""}> <span>Order favorites by most-recent usage</span></div>
        <div class="chk-row"><input type="checkbox" checked> <span>Show 'Travel to Quest Objective' in favorites list</span></div>
        <div class="chk-row"><input type="checkbox" checked> <span>Travel to nearest owned house if closer (outside)</span></div>
      </div>

      ${mode === "proposed" ? `<div class="sec-header"><span class="sec-title">Favorites</span><span class="sec-line"></span></div>` : `<div style="height:10px;"></div>`}
      <div style="display:flex;align-items:center;gap:8px;margin-bottom:6px;">
        <span style="font-weight:700;color:var(--t-header);">${mode === "proposed" ? `Saved Favorites (${rows.length})` : "Saved Favorites"}</span>
        ${mode === "proposed" && state.paSortRecent ? `<span class="count-pill" style="background:rgba(108,199,247,0.16);color:var(--t-info);">Auto-sorted by recent</span>` : ""}
        <span style="flex:1;"></span>
        <button class="eso-btn ${mode === "current" ? "stock" : ""}" ${state.paSortRecent ? "disabled" : ""}>Sort A-Z</button>
      </div>
      <div class="${mode === "proposed" ? "tbl-wrap" : ""}" style="max-height:245px;overflow-y:auto;">
        ${listHtml}
      </div>

      ${mode === "proposed" ? `
        <button class="submenu-hdr" data-pa-sub>${state.paSubmenuOpen ? "▾" : "▸"} How to Use</button>
        ${state.paSubmenuOpen ? `<div class="submenu-body">Right-click any wayshrine, house pin, or housing link to save it. Double-click any row above (or click ➤) to travel immediately.</div>` : ""}
      ` : `<div style="font-size:11px;color:#B0B8A8;margin-top:8px;">(Current: 7 paragraphs of How to Use sit expanded directly below list)</div>`}
    </div>`;
}

function renderDungeonDashTab(mode) {
  return `
    <div class="eso-scroll">
      <div class="sec-header"><span class="sec-title">HUD &amp; Alerts</span><span class="sec-line"></span></div>
      <div class="${mode === "proposed" ? "eso-card" : ""}">
        <div class="chk-row"><input type="checkbox" checked> <span>Enable Speedrun Timer HUD</span></div>
        <div class="chk-row"><input type="checkbox" checked> <span>Only activate when achievement is incomplete</span></div>
        <div class="chk-row"><input type="checkbox"> <span>Lock HUD timer position</span></div>
        ${mode === "proposed" ? `
          <div class="chk-row"><input type="checkbox" data-dd-snd="start" ${state.ddSoundStart ? "checked" : ""}> <span>Play start sound</span></div>
          <div class="chk-row"><input type="checkbox" data-dd-snd="warning" ${state.ddSoundWarn ? "checked" : ""}> <span>Play warning sound</span></div>
          <div class="chk-row"><input type="checkbox" data-dd-snd="timeup" ${state.ddSoundTimeUp ? "checked" : ""}> <span>Play time-up sound</span></div>
        ` : `
          <div class="chk-row"><input type="checkbox" checked> <span>Play timer sounds</span></div>
        `}
        <div class="chk-row"><input type="checkbox" checked> <span>Pulse HUD border in warning window</span></div>
        <div class="opt-row">
          <span class="opt-label">HUD Opacity</span>
          <div class="opt-right"><input type="range" class="opt-slider" value="${state.ddOpacity}"><span class="opt-val">${state.ddOpacity}%</span></div>
        </div>
        <div class="opt-row">
          <span class="opt-label">Warning Threshold</span>
          <div class="opt-right"><input type="range" class="opt-slider" value="20"><span class="opt-val">20%</span></div>
        </div>
        <div class="opt-half-grid">
          <button class="eso-btn ${mode === "current" ? "stock" : ""}">Reset HUD Position</button>
          <button class="eso-btn ${mode === "current" ? "stock" : ""}">Toggle HUD Preview</button>
        </div>
      </div>

      <div class="sec-header"><span class="sec-title">Timer Controls</span><span class="sec-line"></span></div>
      <div class="${mode === "proposed" ? "eso-card" : ""}">
        <div style="font-size:12px;color:var(--t-muted);margin-bottom:6px;">Zone: Sunspire  ·  Limit: 30 min (Trial)  |  State: <b style="color:var(--t-ok);">ARMED</b></div>
        <div class="opt-row" style="${mode === "current" ? "justify-content:flex-start;gap:12px;" : ""}">
          <span class="opt-label">Timer Minutes</span>
          <input class="eso-input" value="25" style="width:${mode === "proposed" ? "222px" : "120px"};text-align:${mode === "proposed" ? "right" : "left"};">
        </div>
        ${mode === "current" ? `
          <div class="opt-half-grid">
            <button class="eso-btn stock">Start Timer</button>
            <button class="eso-btn stock">Reset Timer</button>
            <button class="eso-btn stock">Stop Timer</button>
          </div>
          <div style="font-size:10.5px;color:var(--t-warn);margin-top:4px;">Orphan 3rd half-width button + misaligned editbox vs. sliders.</div>
        ` : `
          <button class="eso-btn active" style="width:100%;margin-top:6px;">Start Timer</button>
          <div class="opt-half-grid">
            <button class="eso-btn">Reset Timer</button>
            <button class="eso-btn">Stop Timer</button>
          </div>
        `}
      </div>

      ${mode === "proposed" ? `
        <button class="submenu-hdr" data-dd-sub>${state.ddSubmenuOpen ? "▾" : "▸"} How to Use</button>
        ${state.ddSubmenuOpen ? `<div class="submenu-body">Arms on entry to Veteran 4-person dungeons and Trials. Right-click the HUD in-game for Reset, Stop, Lock/Unlock, or Settings.</div>` : ""}
      ` : ""}
    </div>`;
}

/* -------------------------------------------------------------------------
   Window & Screen Renderers
   ------------------------------------------------------------------------- */
function renderBasaToolsHub(mode) {
  const w = state.hubW;
  const h = state.hubH;
  const panelW = w - 198 - 34;

  const toolTabs = [
    ["Tweaks", "✦", "Tweaks"],
    ["WritMatch", "⚒", "WritMatch"],
    ["LootTrack", "▤", "LootTrack"],
    ["SalesRank", "◈", "SalesRank"],
  ];
  const addonTabs = [
    ["PortAuthority", "⌖", "Port Authority"],
    ["DungeonDash", "◷", "Dungeon Dash"],
    ["MaterialWorld", "❖", "Material World"],
  ];

  const tabHtml = ([id, icon, lbl]) => `
    <div class="nav-tab ${state.hubTab === id ? "active" : ""}" data-hub-tab="${id}">
      <span class="nav-icon">${icon}</span>
      <span>${esc(lbl)}</span>
    </div>`;

  let bodyHtml = "";
  if (state.hubTab === "Tweaks") bodyHtml = renderTweaksTab(mode);
  else if (state.hubTab === "WritMatch") bodyHtml = renderWritMatchTab(mode);
  else if (state.hubTab === "LootTrack") bodyHtml = renderLootTrackTab(mode, panelW);
  else if (state.hubTab === "SalesRank") bodyHtml = renderSalesRankTab(mode);
  else if (state.hubTab === "PortAuthority") bodyHtml = renderPortAuthorityTab(mode);
  else if (state.hubTab === "DungeonDash") bodyHtml = renderDungeonDashTab(mode);
  else if (state.hubTab === "MaterialWorld") bodyHtml = mode === "proposed" ? renderMwSettings("proposed") : renderMaterialWorldPanel("current", panelW);

  return `
    <div class="eso-win ${mode}" data-resizable="hub" style="width:${w}px;height:${h}px;">
      <div class="win-header">
        <span class="win-title" style="${mode === "proposed" ? "color:var(--t-accent);" : ""}">BasaTools</span>
        ${mode === "proposed" ? `<span class="win-ver">v2.3.0</span>` : ""}
        <span class="win-header-spacer"></span>
        <button class="win-icon-btn ${mode === "current" ? "help-legacy" : ""}" data-open-help title="Help">?</button>
        <button class="win-icon-btn" title="Close">×</button>
      </div>
      <div class="win-body-grid">
        <nav class="win-sidebar">
          ${mode === "proposed" ? `<div class="nav-group-label">Tools</div>` : ""}
          ${toolTabs.map(tabHtml).join("")}
          ${mode === "proposed" ? `<div class="nav-sep"></div><div class="nav-group-label">Add-ons</div>` : ""}
          ${addonTabs.map(tabHtml).join("")}
        </nav>
        <section class="win-panel">${bodyHtml}</section>
      </div>
      <span class="win-dim-readout">${w} × ${h}</span>
      <div class="win-resize-grip" data-resize-grip="hub" title="Drag to resize BasaToolsWindow"></div>
    </div>`;
}

function renderMwHelpPane() {
  return `
    <div style="display:flex;flex-direction:column;gap:10px;height:100%;">
      <div style="display:flex;align-items:center;justify-content:space-between;">
        <span style="font-weight:700;color:var(--t-header);font-size:13px;">Material World — Help</span>
        <button class="eso-btn active" data-mw-help-toggle>← Back to Items</button>
      </div>
      <div class="eso-card eso-scroll" style="line-height:1.55;color:#DCE1EE;font-size:12px;">
        <p style="margin:0 0 8px;"><b>Enable Tracking</b> — records world loot, daily-writ coffer contents (including auto-loot by Lazy Writ Crafter), and hireling mail (single take or hireling-only Take All). Turning tracking off keeps existing rows until they age out.</p>
        <p style="margin:0 0 8px;"><b>By Character vs. Combined</b> — <b>By Character</b> shows one row per item per character and source (Writ, Hireling, World). <b>Combined</b> stacks identical items across characters and days and hides the Character column to give item names extra room.</p>
        <p style="margin:0 0 8px;"><b>Filters</b> — filter by <b>Price</b> source (when LibPrice is installed), <b>Day</b> (including <b>All</b> retained days), <b>Character</b>, and <b>Category</b>. Retention is configurable from 1–7 daily-reset days (default 3).</p>
        <p style="margin:0;">Click any column header to sort; click again to reverse. Hover truncated cells for full text. Use the <b>⚙</b> gear icon to open settings, or press <b>Esc</b> to close.</p>
      </div>
    </div>`;
}

function renderMwStandalone(mode) {
  const w = state.mwW;
  const h = state.mwH;
  const panelW = w - 32;
  const showingHelp = mode === "proposed" && state.mwHelpOpen;
  return `
    <div class="eso-win ${mode}" data-resizable="mw" style="width:${w}px;height:${h}px;">
      <div class="win-header">
        <span class="win-title">Material World</span>
        ${mode === "proposed" ? `<span class="win-ver">v1.0.0</span>` : ""}
        <span class="win-header-spacer"></span>
        ${mode === "proposed"
          ? `<button class="win-icon-btn" data-mw-open-settings title="Open Material World Settings (LAM)">⚙</button>
             <button class="win-icon-btn ${showingHelp ? "active" : ""}" style="${showingHelp ? "border-color:var(--t-accent);color:#FFF;" : ""}" data-mw-help-toggle title="${showingHelp ? "Back to Items" : "Toggle Help"}">?</button>`
          : ""}
        <button class="win-icon-btn" data-toast="Esc closes MaterialWorldWindow in ESO (SCENE_MANAGER:RegisterTopLevel)" title="Close (Esc)">×</button>
      </div>
      <section class="win-panel" style="padding:12px 16px 14px;">
        ${showingHelp ? renderMwHelpPane() : renderMaterialWorldPanel(mode, panelW)}
      </section>
      <span class="win-dim-readout">${w} × ${h}</span>
      <div class="win-resize-grip" data-resize-grip="mw" title="Drag to resize MaterialWorldWindow"></div>
    </div>`;
}

function renderMwSettingsScreen(mode) {
  return `
    <div class="eso-win ${mode}" style="width:660px;max-height:560px;">
      <div class="win-header">
        <span class="win-title" style="${mode === "proposed" ? "color:var(--t-accent);" : ""}">Material World</span>
        <span class="win-ver">LAM Settings Preview</span>
        <span class="win-header-spacer"></span>
        <button class="win-icon-btn" data-toast="Closes Settings panel" title="Close (Esc)">×</button>
      </div>
      <section class="win-panel" style="padding:14px 18px;">
        ${renderMwSettings(mode)}
      </section>
    </div>`;
}

function renderDdHudScreen(mode) {
  const states = {
    preview:   { title: mode === "current" ? "DungeonDash Preview" : "Dungeon Dash Preview", time: "15:00", col: "#26F240", pct: 100, glow: false },
    armed:     { title: "✓ Sunspire (Trial)", time: "Ready (30:00)", col: "#D1DBE6", pct: 100, glow: false },
    running:   { title: "✗ Depths of Malatar (Vet)", time: "21:36", col: "#5CE33B", pct: 72, glow: false },
    warning:   { title: "✗ Coral Aerie (Vet)", time: "04:48", col: "#FFB624", pct: 16, glow: true },
    expired:   { title: "✗ Moongrave Fane (Vet)", time: "-01:24", col: "#FA4040", pct: 0, glow: true },
    stopwatch: { title: "Stopwatch", time: "08:14", col: "#D9EBFF", pct: null, glow: false },
  };
  const s = states[state.ddState];
  const hudW = mode === "proposed" ? 236 : 210;
  const hudH = mode === "proposed" ? 56 : 54;
  const bgAlpha = state.ddOpacity / 100;
  const borderCol = mode === "proposed" ? state.theme.border : "rgba(58,64,72,0.85)";
  const bgCol = mode === "proposed" ? hexToRgba(state.theme.surface, bgAlpha) : `rgba(8,10,14,${bgAlpha})`;

  return `
    <div class="dd-stage">
      <div class="pill-bar">
        ${Object.keys(states).map(k => `<button class="eso-btn ${state.ddState === k ? "active" : ""}" data-dd-state="${k}">${k.toUpperCase()}</button>`).join("")}
      </div>
      <div class="dd-hud-wrap">
        <div class="dd-hud" ${mode === "proposed" ? "data-dd-hud-ctx" : ""} title="${mode === "proposed" ? "Right-click HUD to toggle context menu" : "Current HUD has no right-click menu"}" style="width:${hudW}px;height:${hudH}px;background:${bgCol};border:1px solid ${s.glow ? s.col : borderCol};cursor:${mode === "proposed" ? "context-menu" : "move"};">
          ${s.glow ? `
            <div class="dd-glow" style="inset:-3px;border:2px solid ${s.col};"></div>
            <div class="dd-glow" style="inset:-6px;border:3px solid ${s.col};animation-delay:0.08s;opacity:0.55;"></div>
            <div class="dd-glow" style="inset:-9px;border:4px solid ${s.col};animation-delay:0.16s;opacity:0.28;"></div>
          ` : ""}
          <div class="dd-title-row">${esc(s.title)}</div>
          <div class="dd-time-row">
            <span style="font-size:18px;opacity:0.9;">◷</span>
            <span class="dd-time" style="color:${s.col};">${esc(s.time)}</span>
          </div>
          ${mode === "proposed" && s.pct !== null ? `
            <div class="dd-bar-track"><div class="dd-bar-fill" style="width:${s.pct}%;background:${s.col};"></div></div>
          ` : ""}
        </div>
      </div>

      <div style="display:flex;flex-wrap:wrap;align-items:flex-start;justify-content:center;gap:14px;">
        <div class="eso-card" style="width:238px;">
          <div class="range-field">
            <div style="display:flex;justify-content:space-between;"><span>HUD Opacity</span><span>${state.ddOpacity}%</span></div>
            <input type="range" min="20" max="100" step="5" value="${state.ddOpacity}" data-dd-opacity>
          </div>
          ${mode === "proposed"
            ? `<button class="eso-btn" style="width:100%;margin-top:8px;" data-dd-menu>${state.ddShowMenu ? "Hide" : "Preview"} Right-Click Menu</button>
               <div style="font-size:10.5px;color:var(--t-muted);margin-top:4px;text-align:center;">Tip: right-click the HUD above too.</div>`
            : `<button class="eso-btn stock" style="width:100%;margin-top:8px;" disabled>Right-Click Menu (Proposed only)</button>
               <div style="font-size:10.5px;color:var(--t-muted);margin-top:4px;text-align:center;">Current HUD has no context menu.</div>`}
        </div>
        ${mode === "proposed" ? `
          <div class="dd-tooltip">
            <b style="color:var(--t-header);">Dungeon Dash</b><br>
            State: <b>${state.ddState.toUpperCase()}</b><br>
            Drag to move · Right-click for quick menu
          </div>
        ` : ""}
        ${mode === "proposed" && state.ddShowMenu ? `
          <div class="dd-context-menu">
            <div class="dd-context-item" data-toast="Reset Timer">Reset Timer</div>
            <div class="dd-context-item" data-toast="Stop Timer">Stop Timer</div>
            <div class="dd-context-item" data-toast="Toggled HUD Lock">Lock / Unlock HUD</div>
            <div class="dd-context-item" data-toast="Opened Settings">Open Settings</div>
          </div>
        ` : ""}
      </div>
    </div>`;
}

function renderPaMapScreen(mode) {
  return `
    <div style="display:flex;flex-wrap:wrap;gap:22px;align-items:flex-start;justify-content:center;">
      <div class="eso-win ${mode}" style="width:310px;">
        <div class="win-header" style="height:36px;min-height:36px;padding:0 12px;">
          <span style="font-size:13px;font-weight:700;color:var(--t-header);">Favorite Wayshrines &amp; Houses</span>
          <span class="win-header-spacer"></span>
          <button class="win-icon-btn" style="width:22px;height:22px;" title="Settings">⚙</button>
        </div>
        <div>
          ${PA_FAVS.map(r => `
            <div class="pa-row ${r.kind === "quest" && mode === "proposed" ? "quest" : ""}" style="${r.dim ? "opacity:0.55;" : ""}">
              <span class="pa-ico" style="color:${r.kind === "quest" ? "#EEDB8C" : (r.kind === "house" ? "#A8D4FF" : "#DCE3CE")};">${r.kind === "quest" ? SVG_QUEST : (r.kind === "house" ? SVG_HOUSE : SVG_WAYSHRINE)}</span>
              <div class="pa-info">
                <div class="pa-title">${esc(r.title)}</div>
                <div class="pa-note">${esc(r.note)}</div>
              </div>
            </div>
          `).join("")}
        </div>
      </div>

      <div class="eso-card" style="width:340px;display:flex;flex-direction:column;gap:12px;">
        <div style="display:flex;align-items:center;justify-content:space-between;gap:8px;">
          <span style="font-weight:700;color:var(--t-header);font-size:12px;">World Map Pin Star Badge</span>
          <div class="seg">
            <button data-pa-star="24" class="${state.paStarSize === 24 ? "active" : ""}">24px (Selected)</button>
            <button data-pa-star="32" class="${state.paStarSize === 32 ? "active" : ""}">32px</button>
          </div>
        </div>
        <div style="height:170px;border-radius:6px;background:radial-gradient(circle at 35% 45%, #3A342A, #1B1914 70%);border:1px solid #4A4234;position:relative;display:flex;align-items:center;justify-content:space-around;">
          ${[["Wayshrine", SVG_WAYSHRINE_PIN], ["Own House", SVG_HOUSE_PIN]].map(([lbl, ico]) => `
            <div style="position:relative;display:flex;flex-direction:column;align-items:center;gap:6px;">
              <div class="pa-pin-marker">
                ${ico}
                <span class="pa-star-badge" style="font-size:${state.paStarSize}px;">★</span>
              </div>
              <span style="font-size:11px;color:#E6DFCC;">${lbl}</span>
            </div>
          `).join("")}
        </div>
        <div style="font-size:11px;color:var(--t-muted);line-height:1.4;">
          Corner badge only — underlying World Map pin texture is never replaced. Mini wayshrine icons match in Locations &amp; Favorites rows.
        </div>
      </div>
    </div>`;
}

function renderGuildStoreScreen(mode) {
  const rows = [
    { name: "Dreugh Wax", seller: "@TraderA", time: "28d", deal: "+42%", col: "#A02EF7", price: "15,200g", priced: true },
    { name: "Tempering Alloy", seller: "@TraderB", time: "14d", deal: "+28%", col: "#3A92FF", price: "10,100g", priced: true },
    { name: "Kuta", seller: "@TraderC", time: "6d", deal: "-12%", col: "#FA4040", price: "7,600g", priced: true },
    { name: "Unlisted Relic Plan", seller: "@TraderD", time: "2d", deal: "", col: "", price: "50,000g", priced: false },
  ];
  const showDeal = state.gsMode === "enabled" && state.ttcEnabled;
  const leftPct = ((state.ttcMinTier - 1) / 5) * 100;
  const widthPct = ((state.ttcMaxTier - state.ttcMinTier) / 5) * 100;
  return `
    <div class="gs-outer">
      <div class="gs-preview-bar">
        <span>Preview Controls (studio only — not rendered in-game)</span>
        <div class="seg">
          <button data-gs-mode="enabled" class="${state.gsMode === "enabled" ? "active" : ""}">Enabled</button>
          <button data-gs-mode="disabled" class="${state.gsMode === "disabled" ? "active" : ""}">Disabled</button>
          <button data-gs-mode="unpriced" class="${state.gsMode === "unpriced" ? "active" : ""}">Unpriced</button>
        </div>
      </div>
      <div class="gs-grid">
        <div class="ags-native-panel">
          <div class="ags-native-banner">
            Native AwesomeGuildStore Filter Sidebar (keeps AGS native look — only tooltip hints &amp; TimeRemaining row alignment change)
          </div>
          <div>
            <div class="ags-native-title">TTC Deal Range</div>
            <div class="ags-native-slider-track">
              <div class="ags-native-slider-fill" style="left:${leftPct}%;width:${Math.max(4, widthPct)}%;"></div>
            </div>
            <div class="ags-native-tier-bar">
              ${TTC_TIERS.map(t => {
                const on = t.id >= state.ttcMinTier && t.id <= state.ttcMaxTier;
                return `<button class="ags-native-tier-btn ${on ? "" : "off"}" data-tier="${t.id}" style="color:${t.col};border-color:${on ? t.col : "#4E4537"};" title="${esc(t.label)}${mode === "proposed" ? "\n(Left-click: select · Shift+Left / Right-click: min / max)" : ""}">${t.short}</button>`;
              }).join("")}
            </div>
            ${mode === "proposed"
              ? `<div style="font-size:10.5px;color:#A8A283;margin-top:5px;">Hover tooltips add: Left-click / Shift+Left / Right-click hint.</div>`
              : `<div style="font-size:10.5px;color:#D89B6C;margin-top:5px;">Current: no interaction hint in tooltips.</div>`}
          </div>
          <div>
            <div class="ags-native-title">Character Knowledge</div>
            <div class="ags-native-lck-row">
              <button class="ags-native-lck-btn ${state.lckFilter === "unknown" ? "active" : ""}" data-lck="unknown" title="Unknown by Any Tracked Character">★ Unknown</button>
              <button class="ags-native-lck-btn ${state.lckFilter === "known" ? "active" : ""}" data-lck="known" title="Known by All Tracked Characters">▣ Known</button>
            </div>
          </div>
        </div>

        <div class="tbl-wrap current-stock">
          <div class="tbl-header" style="color:#C5C29E;border-bottom-color:#4E4537;">
            <span style="width:36px;"></span>
            <span class="cell flex">Listing (AGS Search Results)</span>
            <span style="width:84px;text-align:right;">Time / Deal</span>
            <span style="width:92px;text-align:right;margin-left:10px;">Price</span>
          </div>
          ${rows.map(r => {
            const isUnpriced = !r.priced || state.gsMode === "unpriced";
            const renderBadge = showDeal && !isUnpriced;
            const stuckBug = mode === "current" && !renderBadge;
            return `
              <div class="gs-row">
                <span style="font-size:18px;text-align:center;">◈</span>
                <div style="min-width:0;">
                  <div style="font-weight:600;color:#EAE6D8;">${esc(r.name)}</div>
                  <div style="font-size:11px;color:#9B957E;">${esc(r.seller)}</div>
                </div>
                <div class="gs-time-cell ${stuckBug ? "current-bug" : ""}">
                  <span style="font-size:12px;color:#DDD7C4;">${r.time}</span>
                  ${renderBadge ? `<span style="font-size:11.5px;font-weight:700;color:${r.col};">${r.deal}</span>` : ""}
                  ${stuckBug ? `<span style="font-size:9px;color:#FA5C5C;">stuck -10px!</span>` : ""}
                </div>
                <span style="text-align:right;color:#EEDB8C;font-weight:700;font-variant-numeric:tabular-nums;">${r.price}</span>
              </div>`;
          }).join("")}
        </div>
      </div>
    </div>`;
}

function renderGuildTargetScreen(mode) {
  const samples = {
    "1": "Loots Are Yours",
    "2": "The Loreseekers · Loots Are Yours",
    "4": "The Loreseekers · Loots Are Yours · Tamriel Trading Company · Fighters of High Isle",
  };
  const tagText = `⚑ <${samples[state.gtCount]}>`;
  const usePill = mode === "proposed" && state.gtPill;
  const maxWStyle = mode === "proposed" ? "max-width:360px;" : "max-width:none;";
  return `
    <div class="gt-wrap">
      <div class="pill-bar" style="justify-content:center;">
        <div class="seg">
          <button data-gt-cnt="1" class="${state.gtCount === "1" ? "active" : ""}">1 Guild</button>
          <button data-gt-cnt="2" class="${state.gtCount === "2" ? "active" : ""}">2 Guilds</button>
          <button data-gt-cnt="4" class="${state.gtCount === "4" ? "active" : ""}">4 Long Guilds</button>
        </div>
        <button class="eso-btn ${state.gtPill ? "active" : ""}" data-gt-pill>${state.gtPill ? "Pill Backdrop" : "Text Shadow Only"}</button>
        <button class="eso-btn ${state.gtShowCaption ? "active" : ""}" data-gt-cap>${state.gtShowCaption ? "Caption ON" : "Caption OFF"}</button>
      </div>

      <div class="target-frame-card">
        <div style="font-size:11px;color:var(--t-muted);margin-bottom:4px;">ESO Default Target Frame (ZO_TargetUnitFramereticleover)</div>
        <div style="font-size:14px;font-weight:700;color:#EEF0F6;">Galduri (@MrBasa)</div>
        <div class="eso-hp-bar"></div>
        ${state.gtShowCaption ? `<div style="font-size:11.5px;color:#DCD8C8;">Master Crafter</div>` : ""}
        <div class="gt-tag ${usePill ? "pill" : ""}" style="${maxWStyle}${mode === "current" ? "color:#7AEF9E;" : ""}">${esc(tagText)}</div>
      </div>

      <div class="target-frame-card">
        <div style="font-size:11px;color:var(--t-muted);margin-bottom:4px;">Bandits UI Target Frame (BUI_TargetFrame)</div>
        <div class="bui-hp-bar"><span>Galduri</span><span>100%</span></div>
        <div class="gt-tag ${usePill ? "pill" : ""}" style="${maxWStyle}${mode === "current" ? "color:#7AEF9E;" : ""}">${esc(tagText)}</div>
      </div>
    </div>`;
}

function renderAuditScreen() {
  const c = AUDIT_DATA.counts;
  return `
    <div class="audit-wrap">
      <div class="audit-summary">
        <div class="kpi-card"><div class="kpi-label">XML Files Parsed</div><div class="kpi-val">${AUDIT_DATA.filesParsed.length}</div></div>
        <div class="kpi-card"><div class="kpi-label">Errors</div><div class="kpi-val" style="color:var(--t-bad);">${c.error}</div></div>
        <div class="kpi-card"><div class="kpi-label">Warnings</div><div class="kpi-val" style="color:var(--t-warn);">${c.warn}</div></div>
        <div class="kpi-card"><div class="kpi-label">Info</div><div class="kpi-val" style="color:var(--t-info);">${c.info}</div></div>
      </div>
      ${AUDIT_DATA.findings.map(f => {
        const showBar = f.unit === "px" && f.limit > 0;
        const pct = showBar ? Math.min(130, Math.round((f.measured / f.limit) * 100)) : 0;
        const barCol = f.severity === "error" ? "#FA5C5C" : (f.severity === "warn" ? "#FF8E58" : "#6CC7F7");
        return `
          <div class="audit-item ${f.severity}">
            <div style="display:flex;align-items:center;gap:8px;">
              <span class="sev-pill ${f.severity}">${f.severity}</span>
              <span style="font-weight:700;color:#EEF0F6;">${esc(f.title)}</span>
              <span style="flex:1;"></span>
              <span style="font-family:var(--t-mono);font-size:11px;color:var(--t-muted);">${esc(f.file)} · ${esc(f.control)}</span>
            </div>
            <div style="font-size:12px;color:#CDD3E4;line-height:1.45;">${esc(f.message)}</div>
            ${showBar ? `
              <div style="display:flex;align-items:center;gap:8px;font-size:11px;font-family:var(--t-mono);color:var(--t-muted);">
                <div class="px-bar" style="flex:1;"><div class="px-fill" style="width:${Math.min(100, pct)}%;background:${barCol};"></div></div>
                <span>${f.measured}px / ${f.limit}px (${pct}%)</span>
              </div>
            ` : ""}
            ${f.proposed ? `<div style="font-size:11.5px;color:var(--t-ok);">→ ${esc(f.proposed)}</div>` : ""}
          </div>`;
      }).join("")}
    </div>`;
}

function renderScreen(mode) {
  if (state.screen === "hub") return renderBasaToolsHub(mode);
  if (state.screen === "mw-standalone") return renderMwStandalone(mode);
  if (state.screen === "mw-settings") return renderMwSettingsScreen(mode);
  if (state.screen === "dd-hud") return renderDdHudScreen(mode);
  if (state.screen === "pa-map") return renderPaMapScreen(mode);
  if (state.screen === "guild-store") return renderGuildStoreScreen(mode);
  if (state.screen === "guild-target") return renderGuildTargetScreen(mode);
  return renderAuditScreen();
}

const TAB_HELP_TEXT = {
  Tweaks: "Account-wide utility toggles: free cursor mode, movable HUD icon (default 80, 180), live Theme & Color Adjuster, gold-per-voucher writ overlay (WritWorthy), AwesomeGuildStore TTC deal ratings & Character Knowledge filter, shared-guild target tag, and SOUNDS constant tester.",
  WritMatch: "Reconciles sealed smithing master writs in your backpack against player-crafted gear. Marks completed writs, queues remaining improvements in LibLazyCrafting, lists unmatched writs, and lets you drop orphaned LLC jobs.",
  LootTrack: "Live LibLootTracker debug trace and sortable data table. Switch between Raw Text Log and Data Table, with a dedicated stolen-item icon slot so item names truncate cleanly without overlap.",
  SalesRank: "Queries LibHistoire trader history on demand (zero SavedVariables) aligned to ESO's Tuesday kiosk flip (19:00 UTC NA / 14:00 UTC EU). Switch between the KPI + guild card dashboard and Copy Text view.",
  PortAuthority: "Hosted settings for Port Authority (identical to LAM). Manage favorite wayshrines, owned & visited houses, notes, arrival preference (Inside/Outside), and Travel to Quest Objective. Use the ⚙ icon in World Map Locations to jump straight here.",
  DungeonDash: "Hosted settings for Dungeon Dash (identical to LAM). Configure Veteran dungeon & Trial speedrun countdown HUD, split sound alerts with live preview, warning pulse threshold, opacity, and general countdown/stopwatch timer.",
  MaterialWorld: "Hosted settings for Material World (identical to LAM). Toggle Enable Tracking, choose default By Character vs. Combined (Summary) view, adjust 1–7 day retention and price source, or click Open Material World to launch the tracker window.",
};

function openHelpModal() {
  const overview = TAB_HELP_TEXT[state.hubTab] || "Overview for the selected BasaTools tab.";
  document.getElementById("modalRoot").innerHTML = `
    <div class="modal-backdrop" id="helpBackdrop">
      <div class="eso-win proposed" style="width:640px;height:440px;">
        <div class="win-header">
          <span class="win-title">${esc(state.hubTab)} — Help</span>
          <span class="win-header-spacer"></span>
          <button class="win-icon-btn" id="closeHelpBtn">×</button>
        </div>
        <div style="padding:14px 18px;display:flex;flex-direction:column;gap:12px;flex:1;min-height:0;">
          <div class="eso-card" style="line-height:1.5;color:#DCE1EE;">
            <div style="color:var(--t-header);font-weight:700;margin-bottom:4px;">${esc(state.hubTab)} Overview</div>
            ${esc(overview)}
          </div>
          <div style="font-weight:700;color:var(--t-header);font-size:12px;">Slash Commands</div>
          <div class="tbl-wrap">
            ${[
              ["/basatools", "Toggle the BasaTools window."],
              ["/writmatch [op]", "Reconcile sealed writs or inspect LibLazyCrafting queues."],
              ["/ltt | /loottrack", "Open LootTrack raw log & sortable data table."],
              ["/salesrank [period]", "Calculate guild trader sales totals & rank."],
              ["/portauth", "Open Port Authority settings & favorites."],
              ["/ddash [min|reset|stop]", "Open Dungeon Dash or control the timer."],
              ["/mw", "Toggle Material World tracker."],
            ].map(([cmd, desc]) => `
              <div class="tbl-row"><span class="cell" style="width:200px;color:var(--t-info);font-family:var(--t-mono);font-size:11.5px;">${cmd}</span><span class="cell flex">${desc}</span></div>
            `).join("")}
          </div>
        </div>
      </div>
    </div>`;
  document.getElementById("closeHelpBtn").onclick = () => { document.getElementById("modalRoot").innerHTML = ""; };
  document.getElementById("helpBackdrop").onclick = (e) => {
    if (e.target.id === "helpBackdrop") document.getElementById("modalRoot").innerHTML = "";
  };
}

function attachResizeHandlers(root) {
  root.querySelectorAll("[data-resize-grip]").forEach(grip => {
    grip.onmousedown = (e) => {
      e.preventDefault();
      const target = grip.dataset.resizeGrip;
      const startX = e.clientX;
      const startY = e.clientY;
      const origW = target === "hub" ? state.hubW : state.mwW;
      const origH = target === "hub" ? state.hubH : state.mwH;
      const minW = target === "hub" ? 840 : 660;
      const minH = target === "hub" ? 500 : 420;
      const maxW = target === "hub" ? 1600 : 1500;
      const maxH = target === "hub" ? 1100 : 1050;

      const onMove = (ev) => {
        const nw = Math.round(Math.max(minW, Math.min(maxW, origW + (ev.clientX - startX))));
        const nh = Math.round(Math.max(minH, Math.min(maxH, origH + (ev.clientY - startY))));
        if (target === "hub") { state.hubW = nw; state.hubH = nh; }
        else { state.mwW = nw; state.mwH = nh; }
        renderStage();
      };
      const onUp = () => {
        window.removeEventListener("mousemove", onMove);
        window.removeEventListener("mouseup", onUp);
      };
      window.addEventListener("mousemove", onMove);
      window.addEventListener("mouseup", onUp);
    };
  });
}

function renderStage() {
  const vp = document.getElementById("stageViewport");
  const size = getViewportSize();
  vp.style.width = `${size.w}px`;
  vp.style.height = `${size.h}px`;
  vp.className = `stage-viewport bg-${state.bg}`;
  document.getElementById("vpMeta").textContent = `${size.label} · ${state.theme.name}`;

  const content = document.getElementById("stageContent");
  if (state.mode === "sbs" && state.screen !== "xml-audit") {
    content.className = "stage-content side-by-side";
    content.innerHTML = `
      <div class="sbs-col"><span class="sbs-tag cur">Current (Live XML)</span>${renderScreen("current")}</div>
      <div class="sbs-col"><span class="sbs-tag pro">Proposed (Polished)</span>${renderScreen("proposed")}</div>`;
  } else {
    content.className = "stage-content";
    const activeMode = state.mode === "sbs" ? "proposed" : state.mode;
    content.innerHTML = renderScreen(activeMode);
  }

  content.querySelectorAll("[data-hub-tab]").forEach(el => { el.onclick = () => { state.hubTab = el.dataset.hubTab; renderStage(); }; });
  content.querySelectorAll("[data-lt-view]").forEach(el => { el.onclick = () => { state.ltView = el.dataset.ltView; renderStage(); }; });
  content.querySelectorAll("[data-sr-period]").forEach(el => { el.onclick = () => { state.srPeriod = el.dataset.srPeriod; renderStage(); }; });
  content.querySelectorAll("[data-sr-copy]").forEach(el => { el.onclick = () => { state.srCopyMode = !state.srCopyMode; renderStage(); }; });
  content.querySelectorAll("[data-mw-summary]").forEach(el => { el.onchange = () => { state.mwView = el.checked ? "summary" : "full"; renderStage(); }; });
  content.querySelectorAll("[data-mw-view]").forEach(el => { el.onclick = () => { state.mwView = el.dataset.mwView; renderStage(); }; });
  content.querySelectorAll("[data-mw-price]").forEach(el => { el.onchange = () => { state.mwPriceSource = el.value; renderStage(); }; });
  content.querySelectorAll("[data-mw-day]").forEach(el => { el.onchange = () => { state.mwDayFilter = el.value; renderStage(); }; });
  content.querySelectorAll("[data-mw-char]").forEach(el => { el.onchange = () => { state.mwCharFilter = el.value; renderStage(); }; });
  content.querySelectorAll("[data-mw-cat]").forEach(el => { el.onchange = () => { state.mwCatFilter = el.value; renderStage(); }; });
  content.querySelectorAll("[data-mw-subpage]").forEach(el => { el.onclick = () => { state.mwSubPage = el.dataset.mwSubpage; renderStage(); }; });
  content.querySelectorAll("[data-mw-help-toggle]").forEach(el => { el.onclick = () => { state.mwHelpOpen = !state.mwHelpOpen; renderStage(); }; });
  content.querySelectorAll("[data-mw-open-settings]").forEach(el => {
    el.onclick = () => {
      state.screen = "mw-settings";
      document.getElementById("screenSelect").value = "mw-settings";
      renderStage();
      showToast("Opened Material World Settings (LAM / BasaTools)");
    };
  });
  content.querySelectorAll("[data-mw-invbtn]").forEach(el => { el.onchange = () => { state.mwShowInvBtn = el.checked; }; });
  content.querySelectorAll("[data-mw-retention]").forEach(el => { el.oninput = () => { state.mwRetention = Number(el.value); renderStage(); }; });
  content.querySelectorAll("[data-mw-sub]").forEach(el => { el.onclick = () => { state.mwSubmenuOpen = !state.mwSubmenuOpen; renderStage(); }; });
  content.querySelectorAll("[data-mw-open-items]").forEach(el => {
    el.onclick = () => {
      state.mwSubPage = "items";
      state.mwHelpOpen = false;
      state.screen = "mw-standalone";
      document.getElementById("screenSelect").value = "mw-standalone";
      renderStage();
      showToast("Opened MaterialWorldWindow (standalone tracker)");
    };
  });
  content.querySelectorAll("[data-dd-snd]").forEach(el => {
    el.onchange = () => {
      const kind = el.dataset.ddSnd;
      if (kind === "start") state.ddSoundStart = el.checked;
      else if (kind === "warning") state.ddSoundWarn = el.checked;
      else if (kind === "timeup") state.ddSoundTimeUp = el.checked;
      if (el.checked) {
        const keyMap = {
          start: "SOUNDS.BATTLEGROUND_FINAL_ROUND_STARTING",
          warning: "SOUNDS.BATTLEGROUND_ONE_MINUTE_WARNING",
          timeup: "SOUNDS.BATTLEGROUND_COUNTDOWN_FINISH",
        };
        playPreviewChime(kind);
        showToast("Preview sound: " + keyMap[kind]);
      }
    };
  });
  content.querySelectorAll("[data-dd-hud-ctx]").forEach(el => {
    el.oncontextmenu = (e) => {
      e.preventDefault();
      state.ddShowMenu = !state.ddShowMenu;
      renderStage();
    };
  });
  content.querySelectorAll("[data-ttc-toggle]").forEach(el => { el.onchange = () => { state.ttcEnabled = el.checked; renderStage(); }; });
  content.querySelectorAll("[data-ttc-baseline]").forEach(el => { el.onchange = () => { state.ttcBaseline = el.value; }; });
  content.querySelectorAll("[data-theme-preset]").forEach(el => { el.onchange = () => applyPreset(el.value); });
  content.querySelectorAll("[data-open-drawer]").forEach(el => {
    el.onclick = () => {
      state.drawerOpen = true;
      document.getElementById("studioBody").classList.remove("drawer-collapsed");
      document.getElementById("toggleDrawerBtn").textContent = "Hide Theme";
    };
  });
  content.querySelectorAll("[data-open-help]").forEach(el => { el.onclick = openHelpModal; });
  content.querySelectorAll("[data-pa-recent]").forEach(el => { el.onchange = () => { state.paSortRecent = el.checked; renderStage(); }; });
  content.querySelectorAll("[data-pa-sub]").forEach(el => { el.onclick = () => { state.paSubmenuOpen = !state.paSubmenuOpen; renderStage(); }; });
  content.querySelectorAll("[data-dd-sub]").forEach(el => { el.onclick = () => { state.ddSubmenuOpen = !state.ddSubmenuOpen; renderStage(); }; });
  content.querySelectorAll("[data-dd-state]").forEach(el => { el.onclick = () => { state.ddState = el.dataset.ddState; renderStage(); }; });
  content.querySelectorAll("[data-dd-opacity]").forEach(el => { el.oninput = () => { state.ddOpacity = Number(el.value); renderStage(); }; });
  content.querySelectorAll("[data-dd-menu]").forEach(el => { el.onclick = () => { state.ddShowMenu = !state.ddShowMenu; renderStage(); }; });
  content.querySelectorAll("[data-pa-star]").forEach(el => { el.onclick = () => { state.paStarSize = Number(el.dataset.paStar); renderStage(); }; });
  content.querySelectorAll("[data-gs-mode]").forEach(el => { el.onclick = () => { state.gsMode = el.dataset.gsMode; renderStage(); }; });
  content.querySelectorAll("[data-lck]").forEach(el => { el.onclick = () => { state.lckFilter = el.dataset.lck; renderStage(); }; });
  content.querySelectorAll("[data-tier]").forEach(el => {
    el.onclick = (e) => {
      const id = Number(el.dataset.tier);
      if (e.shiftKey) state.ttcMaxTier = Math.max(state.ttcMinTier, id);
      else { state.ttcMinTier = id; state.ttcMaxTier = Math.max(id, state.ttcMaxTier); }
      renderStage();
    };
  });
  content.querySelectorAll("[data-gt-cnt]").forEach(el => { el.onclick = () => { state.gtCount = el.dataset.gtCnt; renderStage(); }; });
  content.querySelectorAll("[data-gt-pill]").forEach(el => { el.onclick = () => { state.gtPill = !state.gtPill; renderStage(); }; });
  content.querySelectorAll("[data-gt-cap]").forEach(el => { el.onclick = () => { state.gtShowCaption = !state.gtShowCaption; renderStage(); }; });
  content.querySelectorAll("[data-toast]").forEach(el => { el.onclick = () => showToast(el.dataset.toast); });

  attachResizeHandlers(content);
}

/* Wire Topbar & Drawer Controls */
document.querySelectorAll("#modeSeg button").forEach(btn => {
  btn.onclick = () => {
    state.mode = btn.dataset.mode;
    document.querySelectorAll("#modeSeg button").forEach(b => b.classList.toggle("active", b === btn));
    renderStage();
  };
});
document.getElementById("screenSelect").onchange = (e) => {
  state.screen = e.target.value;
  renderStage();
};
document.getElementById("viewportSelect").onchange = (e) => {
  state.viewport = e.target.value;
  if (state.viewport === "min") { state.hubW = 840; state.hubH = 500; state.mwW = 660; state.mwH = 420; }
  renderStage();
};
document.querySelectorAll("#bgSeg button").forEach(btn => {
  btn.onclick = () => {
    state.bg = btn.dataset.bg;
    document.querySelectorAll("#bgSeg button").forEach(b => b.classList.toggle("active", b === btn));
    renderStage();
  };
});
document.getElementById("toggleDrawerBtn").onclick = () => {
  state.drawerOpen = !state.drawerOpen;
  document.getElementById("studioBody").classList.toggle("drawer-collapsed", !state.drawerOpen);
  document.getElementById("toggleDrawerBtn").textContent = state.drawerOpen ? "Hide Theme" : "Show Theme";
};
document.getElementById("opacitySlider").oninput = (e) => {
  state.theme.opacity = Number(e.target.value);
  document.getElementById("opacityVal").textContent = `${state.theme.opacity}%`;
  applyThemeVars();
};
document.getElementById("resetPresetBtn").onclick = () => {
  applyPreset(state.activePresetId);
  showToast(`Reset to ${state.theme.name}`);
};
document.getElementById("copyLuaBtn").onclick = async () => {
  const lua = buildLuaPalette();
  try {
    await navigator.clipboard.writeText(lua);
    showToast("Copied Lua palette table to clipboard");
  } catch {
    showToast("Clipboard blocked — printed palette to console");
    console.log(lua);
  }
};
document.getElementById("openAuditBtn").onclick = () => {
  state.screen = "xml-audit";
  document.getElementById("screenSelect").value = "xml-audit";
  renderStage();
};

window.addEventListener("keydown", (e) => {
  if (e.key !== "Escape") return;
  const modalRoot = document.getElementById("modalRoot");
  if (modalRoot.innerHTML.trim() !== "") {
    modalRoot.innerHTML = "";
    showToast("Closed Help popup (Esc)");
  } else {
    showToast("Esc closes BasaToolsWindow / MaterialWorldWindow in ESO via SCENE_MANAGER:RegisterTopLevel");
  }
});

applyThemeVars();
renderDrawer();
renderStage();
</script>
</body>
</html>
"""


def render_html(audit: Optional[Dict[str, Any]] = None, repo_root: Path = REPO_ROOT) -> str:
    if audit is None:
        audit = audit_repo_xml(repo_root=repo_root)
    return (
        HTML_TEMPLATE
        .replace("__AUDIT_JSON__", _safe_json_for_script(audit))
        .replace("__PRESETS_JSON__", _safe_json_for_script(THEME_PRESETS))
    )


def format_audit_report(audit: Dict[str, Any]) -> str:
    c = audit["counts"]
    lines = [
        f"ESO-Addons XML Geometry Audit — {len(audit['filesParsed'])} files, {audit['controlCount']} controls",
        f"Summary: {c['error']} error(s), {c['warn']} warning(s), {c['info']} info",
        "",
    ]
    for f in audit["findings"]:
        tag = f["severity"].upper().ljust(5)
        lines.append(f"[{tag}] {f['file']} :: {f['control']}")
        lines.append(f"        {f['title']}")
        lines.append(f"        {f['message']}")
        if f.get("proposed"):
            lines.append(f"        → {f['proposed']}")
        lines.append("")
    return "\n".join(lines).rstrip()


def serve_preview(host: str, port: int, repo_root: Path = REPO_ROOT) -> None:
    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self) -> None:
            if self.path in ("/", "/index.html"):
                body = render_html(repo_root=repo_root).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
            elif self.path == "/audit.json":
                body = json.dumps(audit_repo_xml(repo_root=repo_root), indent=2).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/json; charset=utf-8")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
            else:
                self.send_response(404)
                self.end_headers()

        def log_message(self, fmt: str, *args: Any) -> None:
            print(f"[preview-ui] {fmt % args}", flush=True)

    server = http.server.ThreadingHTTPServer((host, port), Handler)
    print(f"Serving live ESO-Addons UI Preview at http://{host}:{port}/  (Ctrl+C to stop)")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped preview server.")
    finally:
        server.server_close()


def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="ESO-Addons XML geometry auditor & offline web UI previewer")
    parser.add_argument(
        "--out",
        default=str(REPO_ROOT / "dist" / "ui-preview" / "index.html"),
        help="Output path for self-contained HTML preview (default: dist/ui-preview/index.html)",
    )
    parser.add_argument("--check", action="store_true", help="Run XML geometry audit and print text report")
    parser.add_argument("--json", action="store_true", help="Emit XML geometry audit as JSON")
    parser.add_argument("--serve", action="store_true", help="Serve live preview over HTTP (re-parses XML on GET /)")
    parser.add_argument("--host", default="127.0.0.1", help="Bind host for --serve (default: 127.0.0.1)")
    parser.add_argument("--port", type=int, default=8765, help="Bind port for --serve (default: 8765)")
    return parser


def main(argv: Optional[List[str]] = None) -> int:
    args = build_arg_parser().parse_args(argv)
    if args.serve:
        serve_preview(args.host, args.port, repo_root=REPO_ROOT)
        return 0

    audit = audit_repo_xml(repo_root=REPO_ROOT)
    if args.json:
        print(json.dumps(audit, indent=2))
        return 0
    if args.check:
        print(format_audit_report(audit))
        return 0

    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(render_html(audit=audit, repo_root=REPO_ROOT), encoding="utf-8")
    c = audit["counts"]
    print(f"Wrote offline UI preview: {out_path}")
    print(f"Audit summary: {c['error']} error(s), {c['warn']} warning(s), {c['info']} info across {len(audit['filesParsed'])} XML files.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
