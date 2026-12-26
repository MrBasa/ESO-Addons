#!/usr/bin/env python3
"""Unit tests for scripts/audit_addons.py."""

from __future__ import annotations

import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from contextlib import redirect_stdout

SCRIPTS_DIR = Path(__file__).resolve().parent.parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

import audit_addons  # noqa: E402


def write_addon(
    addons_dir: Path,
    folder: str,
    manifest_text: str,
    ext: str = ".txt",
) -> Path:
    d = addons_dir / folder
    d.mkdir(parents=True, exist_ok=True)
    m = d / f"{folder}{ext}"
    m.write_text(manifest_text, encoding="utf-8")
    return m


class TestAuditAddons(unittest.TestCase):
    def test_manifest_parsing_and_color_stripping(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            addons_dir = Path(tmp) / "AddOns"
            mpath = write_addon(
                addons_dir,
                "MyAddon",
                "\n".join(
                    [
                        "## Title: |cFF69B4My Cool Addon|r",
                        "## Version: 1.2.3",
                        "## AddOnVersion: 10203",
                        "## APIVersion: 101050 101051",
                        "## DependsOn: LibA>=10 LibB",
                        "## PCDependsOn: LibC>=5",
                        "## OptionalDependsOn: LibOpt>=2",
                        "## SavedVariables: MyAddonSV MyAddonCache",
                    ]
                ),
                ext=".addon",
            )
            parsed = audit_addons.parse_manifest("MyAddon", mpath)
            self.assertEqual(parsed.title, "My Cool Addon")
            self.assertEqual(parsed.version, "1.2.3")
            self.assertEqual(parsed.addon_version, 10203)
            self.assertFalse(parsed.is_library)
            self.assertFalse(parsed.is_library_explicit)
            self.assertEqual(
                [(d.name, d.min_version) for d in parsed.depends_on],
                [("LibA", 10), ("LibB", None), ("LibC", 5)],
            )
            self.assertEqual(
                [(d.name, d.min_version) for d in parsed.optional_depends_on],
                [("LibOpt", 2)],
            )
            self.assertEqual(parsed.saved_variables, ["MyAddonSV", "MyAddonCache"])

    def test_transitive_reachability_and_dead_library_chains(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            live = Path(tmp) / "live"
            addons_dir = live / "AddOns"

            # Root add-on requiring LibA and optionally using LibOpt.
            write_addon(
                addons_dir,
                "HeroAddon",
                "\n".join(
                    [
                        "## Title: Hero Addon",
                        "## DependsOn: LibA>=20",
                        "## OptionalDependsOn: LibOpt",
                    ]
                ),
            )
            # LibA -> LibB (transitive required)
            write_addon(
                addons_dir,
                "LibA",
                "## Title: LibA\n## IsLibrary: true\n## AddOnVersion: 25\n## DependsOn: LibB\n",
            )
            write_addon(
                addons_dir,
                "LibB",
                "## Title: LibB\n## IsLibrary: true\n## AddOnVersion: 10\n",
            )
            # LibOpt -> LibOptHelper (transitive optional-only)
            write_addon(
                addons_dir,
                "LibOpt",
                "## Title: LibOpt\n## IsLibrary: true\n## DependsOn: LibOptHelper\n",
            )
            write_addon(
                addons_dir,
                "LibOptHelper",
                "## Title: LibOptHelper\n## IsLibrary: true\n",
            )
            # Dead chain: LibDeadA -> LibDeadB (neither reachable from any non-library addon)
            write_addon(
                addons_dir,
                "LibDeadA",
                "## Title: LibDeadA\n## IsLibrary: true\n## DependsOn: LibDeadB\n",
            )
            write_addon(
                addons_dir,
                "LibDeadB",
                "## Title: LibDeadB\n## IsLibrary: true\n",
            )
            # Standalone inferred library without explicit IsLibrary header
            write_addon(
                addons_dir,
                "LibOrphanInferred",
                "## Title: LibOrphanInferred\n",
            )

            result = audit_addons.run_audit(addons_dir)
            deps = result["dependencies"]

            self.assertEqual(deps["addon_count"], 1)
            self.assertEqual(deps["library_count"], 7)
            self.assertEqual(
                [x["folder"] for x in deps["required_libraries"]],
                ["LibA", "LibB"],
            )
            self.assertEqual(
                [x["folder"] for x in deps["optional_only_libraries"]],
                ["LibOpt", "LibOptHelper"],
            )
            unused_by_name = {x["folder"]: x for x in deps["unused_libraries"]}
            self.assertEqual(
                sorted(unused_by_name.keys()),
                ["LibDeadA", "LibDeadB", "LibOrphanInferred"],
            )
            self.assertEqual(unused_by_name["LibDeadB"]["referenced_by_unused"], ["LibDeadA"])
            self.assertFalse(unused_by_name["LibOrphanInferred"]["is_library_explicit"])
            self.assertEqual(deps["broken_dependencies"], [])

    def test_broken_deps_and_misplaced_nested_folders(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            addons_dir = Path(tmp) / "AddOns"
            write_addon(
                addons_dir,
                "BrokenAddon",
                "## Title: Broken\n## DependsOn: MissingLib>=5 OldLib>=50\n",
            )
            write_addon(
                addons_dir,
                "OldLib",
                "## Title: OldLib\n## IsLibrary: true\n## AddOnVersion: 38\n",
            )
            # Double-nested archive extraction mistake
            nested_dir = addons_dir / "SomeMod-main" / "SomeMod"
            nested_dir.mkdir(parents=True)
            (nested_dir / "SomeMod.txt").write_text("## Title: SomeMod\n", encoding="utf-8")

            result = audit_addons.run_audit(addons_dir)
            broken = {b["dependency"]: b for b in result["dependencies"]["broken_dependencies"]}
            self.assertEqual(broken["MissingLib"]["reason"], "missing")
            self.assertEqual(broken["MissingLib"]["min_version"], 5)
            self.assertEqual(broken["OldLib"]["reason"], "version_too_low")
            self.assertEqual(broken["OldLib"]["min_version"], 50)
            self.assertEqual(broken["OldLib"]["installed_version"], 38)

            self.assertEqual(len(result["misplaced_folders"]), 1)
            self.assertEqual(result["misplaced_folders"][0]["folder"], "SomeMod-main")
            self.assertEqual(
                result["misplaced_folders"][0]["nested_manifests"],
                ["SomeMod-main/SomeMod/SomeMod.txt"],
            )

    def test_bundled_submodules_and_nested_libraries(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            live = Path(tmp) / "live"
            addons_dir = live / "AddOns"
            sv_dir = live / "SavedVariables"
            sv_dir.mkdir(parents=True)

            # Parent add-on depending on bundled depth-2 and depth-3 sub-modules
            write_addon(
                addons_dir,
                "MasterMerchant",
                "## Title: MasterMerchant\n## DependsOn: LibGuildStore>=105 LibExecutionQueue>=202\n",
            )
            # Depth-3 bundled library that itself depends on a standalone library (LibHistoire)
            lib_gs_dir = addons_dir / "MasterMerchant" / "libs" / "LibGuildStore"
            lib_gs_dir.mkdir(parents=True)
            (lib_gs_dir / "LibGuildStore.txt").write_text(
                "## Title: LibGuildStore\n## IsLibrary: true\n## AddOnVersion: 110\n"
                "## DependsOn: LibHistoire\n## SavedVariables: LibGuildStore_SavedVariables\n",
                encoding="utf-8",
            )
            # Depth-2 bundled library
            lib_eq_dir = addons_dir / "MasterMerchant" / "LibExecutionQueue"
            lib_eq_dir.mkdir(parents=True)
            (lib_eq_dir / "LibExecutionQueue.txt").write_text(
                "## Title: LibExecutionQueue\n## IsLibrary: true\n## AddOnVersion: 205\n",
                encoding="utf-8",
            )
            # Unreferenced bundled library inside parent should NOT be flagged as standalone unused
            lib_internal_dir = addons_dir / "MasterMerchant" / "libs" / "LibInternalHelper"
            lib_internal_dir.mkdir(parents=True)
            (lib_internal_dir / "LibInternalHelper.txt").write_text(
                "## Title: LibInternalHelper\n## IsLibrary: true\n",
                encoding="utf-8",
            )
            # Random non-manifest txt matching its folder name should be ignored
            docs_dir = addons_dir / "MasterMerchant" / "notes"
            docs_dir.mkdir(parents=True)
            (docs_dir / "notes.txt").write_text("Just plain changelog notes.\n", encoding="utf-8")

            # Standalone library required transitively through bundled LibGuildStore
            write_addon(
                addons_dir,
                "LibHistoire",
                "## Title: LibHistoire\n## IsLibrary: true\n## AddOnVersion: 200\n",
            )

            # SavedVariables for bundled sub-module should NOT be flagged as orphan and attributes to parent
            (sv_dir / "LibGuildStore.lua").write_bytes(b"LibGuildStore_SavedVariables = {}\n")

            result = audit_addons.run_audit(addons_dir)
            deps = result["dependencies"]
            self.assertEqual(deps["broken_dependencies"], [])
            self.assertEqual(deps["bundled_count"], 3)
            self.assertEqual(
                [x["folder"] for x in deps["required_libraries"]],
                ["LibExecutionQueue", "LibGuildStore", "LibHistoire"],
            )
            self.assertEqual(deps["unused_libraries"], [])
            self.assertEqual(result["saved_variables"]["orphans"], [])
            self.assertEqual(result["saved_variables"]["largest"][0]["owner"], "MasterMerchant (LibGuildStore)")
            self.assertTrue(result["saved_variables"]["largest"][0]["owner_confirmed"])

    def test_saved_variables_orphans_builtins_bloat_and_clutter(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            live = Path(tmp) / "live"
            addons_dir = live / "AddOns"
            sv_dir = live / "SavedVariables"
            sv_dir.mkdir(parents=True)

            write_addon(
                addons_dir,
                "PortAuthority",
                "## Title: Port Authority\n## SavedVariables: PortAuthoritySavedVars\n",
            )

            # Active addon SV (small)
            (sv_dir / "PortAuthority.lua").write_bytes(b"PortAuthoritySavedVars = {}\n" + b" " * 2048)
            # ZOS built-ins should never be flagged as orphans
            (sv_dir / "ZO_Ingame.lua").write_bytes(b"ZO_Ingame_SavedVariables = {}\n" + b" " * 4096)
            (sv_dir / "ZO_Pregame.lua").write_bytes(b"z" * 1024)
            # Orphaned SV (bloated >= 1 MB for test threshold) with detectable top-level global
            (sv_dir / "OldDeletedMod.lua").write_bytes(
                b"OldDeletedModSV = {\n}\n" + b" " * (2 * 1024 * 1024)
            )
            # Orphaned OneDrive sync copy (unconfirmed even if it contains PortAuthoritySavedVars)
            (sv_dir / "PortAuthority - Copy.lua").write_bytes(b"PortAuthoritySavedVars = {}\n" + b" " * 512)
            # Orphaned file with no detectable Lua globals
            (sv_dir / "MysteryEmpty.lua").write_bytes(b"-- empty\n")
            # Non-.lua backup clutter
            (sv_dir / "PortAuthority.lua.bak").write_bytes(b"b" * 1024)

            result = audit_addons.run_audit(addons_dir, top_n=4, bloat_mb=1.0)
            sv = result["saved_variables"]
            self.assertTrue(sv["exists"])
            self.assertEqual(sv["total_lua_files"], 6)

            orphan_names = [o["name"] for o in sv["orphans"]]
            self.assertEqual(
                orphan_names,
                ["OldDeletedMod.lua", "PortAuthority - Copy.lua", "MysteryEmpty.lua"],
            )
            self.assertTrue(sv["orphans"][0]["is_bloated"])
            self.assertFalse(sv["orphans"][0]["owner_confirmed"])
            self.assertEqual(sv["orphans"][0]["detected_globals"], ["OldDeletedModSV"])
            self.assertTrue(sv["orphans"][1]["sync_suspect"])
            self.assertFalse(sv["orphans"][1]["owner_confirmed"])
            self.assertFalse(sv["orphans"][2]["owner_confirmed"])
            self.assertEqual(sv["orphans"][2]["detected_globals"], [])
            self.assertNotIn("ZO_Ingame.lua", orphan_names)
            self.assertNotIn("ZO_Pregame.lua", orphan_names)

            by_name = {x["name"]: x for x in sv["largest"]}
            self.assertEqual(by_name["PortAuthority.lua"]["owner"], "PortAuthority")
            self.assertTrue(by_name["PortAuthority.lua"]["owner_confirmed"])
            self.assertEqual(by_name["ZO_Ingame.lua"]["owner"], "ESO Built-in")
            self.assertTrue(by_name["ZO_Ingame.lua"]["owner_confirmed"])
            self.assertEqual([c["name"] for c in sv["clutter"]], ["PortAuthority.lua.bak"])

            buf = io.StringIO()
            with redirect_stdout(buf):
                rc = audit_addons.main(
                    ["--addons-dir", str(addons_dir), "--section", "savedvars", "--bloat-mb", "1.0", "--no-color"]
                )
            self.assertEqual(rc, 0)
            out = buf.getvalue()
            self.assertIn("<- PortAuthority", out)
            self.assertIn("<- ESO Built-in", out)
            self.assertIn("<- unconfirmed (vars: OldDeletedModSV)", out)
            self.assertIn("MysteryEmpty.lua", out)

    def test_cli_json_and_report_output(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            live = Path(tmp) / "live"
            addons_dir = live / "AddOns"
            write_addon(addons_dir, "MyApp", "## Title: MyApp\n## DependsOn: LibX\n")
            write_addon(addons_dir, "LibX", "## Title: LibX\n## IsLibrary: true\n")
            write_addon(addons_dir, "LibUnused", "## Title: LibUnused\n## IsLibrary: true\n")

            buf = io.StringIO()
            with redirect_stdout(buf):
                rc = audit_addons.main(["--addons-dir", str(addons_dir), "--json"])
            self.assertEqual(rc, 0)
            payload = json.loads(buf.getvalue())
            self.assertEqual(
                [x["folder"] for x in payload["dependencies"]["unused_libraries"]],
                ["LibUnused"],
            )

            buf_text = io.StringIO()
            with redirect_stdout(buf_text):
                rc2 = audit_addons.main(
                    ["--addons-dir", str(addons_dir), "--show-used", "--no-color"]
                )
            self.assertEqual(rc2, 0)
            out = buf_text.getvalue()
            self.assertIn("Unused Libraries (1)", out)
            self.assertIn("LibUnused", out)
            self.assertIn("Required Libraries (1)", out)
            self.assertIn("LibX <- MyApp", out)

    def test_multi_module_container_formatting(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            addons_dir = Path(tmp) / "AddOns"
            for mod in ("HarvestMapAD", "HarvestMapDC", "HarvestMapEP"):
                d = addons_dir / "HarvestMapData" / "Modules" / mod
                d.mkdir(parents=True)
                (d / f"{mod}.txt").write_text(f"## Title: {mod}\n", encoding="utf-8")

            buf = io.StringIO()
            with redirect_stdout(buf):
                rc = audit_addons.main(["--addons-dir", str(addons_dir), "--no-color"])
            self.assertEqual(rc, 0)
            out = buf.getvalue()
            self.assertIn("- HarvestMapData/  (3 nested manifests loaded)", out)
            self.assertIn("• Modules/HarvestMapAD/HarvestMapAD.txt", out)
            self.assertIn("• Modules/HarvestMapDC/HarvestMapDC.txt", out)
            self.assertIn("• Modules/HarvestMapEP/HarvestMapEP.txt", out)


if __name__ == "__main__":
    unittest.main()
