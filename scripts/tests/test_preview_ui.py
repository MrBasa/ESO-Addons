"""Unit tests for scripts/preview_ui.py (XML parser, geometry auditor, HTML generator)."""

import json
import re
import sys
import unittest
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent.parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

import preview_ui  # noqa: E402


class TestPreviewUi(unittest.TestCase):
    def test_parses_all_five_repo_xml_files(self):
        controls = preview_ui.parse_repo_xml()
        self.assertIn("BasaToolsWindow", controls)
        self.assertIn("BasaToolsTweaksPanel", controls)
        self.assertIn("LootTrackRow", controls)
        self.assertIn("MaterialWorldWindow", controls)
        self.assertIn("MaterialWorldRow", controls)
        self.assertIn("PortAuthority_ListView", controls)
        self.assertIn("DungeonDashHud", controls)

    def test_audit_passes_cleanly_with_zero_errors_on_current_repo(self):
        audit = preview_ui.audit_repo_xml()
        self.assertEqual(len(audit["filesParsed"]), 5)

        errors = [f for f in audit["findings"] if f["severity"] == "error"]
        self.assertEqual(errors, [], f"Expected 0 XML audit errors, got: {errors}")

        # Report formatting works
        report = preview_ui.format_audit_report(audit)
        self.assertIn("ESO-Addons XML Geometry Audit", report)
        self.assertIn("0 error(s)", report)

    def test_audit_detects_legacy_overflow_and_duplicate_anchor_issues(self):
        # Verify the auditor flags synthetic duplicate-anchor defects on legacy XML
        from unittest.mock import patch

        legacy_controls = preview_ui.parse_repo_xml()
        tweaks = legacy_controls["BasaToolsTweaksPanel"]
        shared_anchor = preview_ui.AnchorSpec(
            point="TOPLEFT",
            relative_to="$(parent)CheckOverlay",
            relative_point="BOTTOMLEFT",
            offset_x=0.0,
            offset_y=12.0,
        )
        tweaks.children.append(
            preview_ui.ControlNode(
                addon="BasaTools",
                name="CheckIcon",
                tag="Button",
                file="BasaTools/BasaTools.xml",
                anchors=[shared_anchor],
            )
        )
        tweaks.children.append(
            preview_ui.ControlNode(
                addon="BasaTools",
                name="CheckEelPie",
                tag="Button",
                file="BasaTools/BasaTools.xml",
                anchors=[shared_anchor],
            )
        )
        with patch.object(preview_ui, "parse_repo_xml", return_value=legacy_controls):
            audit = preview_ui.audit_repo_xml()
        dup_found = any(
            "CheckEelPie" in f["control"] and "CheckIcon" in f["control"]
            for f in audit["findings"]
        )
        self.assertTrue(dup_found, f"Expected CheckEelPie/CheckIcon duplicate-anchor finding in {audit['findings']}")

    def test_render_html_is_self_contained_with_all_presets_and_screens(self):
        audit = preview_ui.audit_repo_xml()
        doc = preview_ui.render_html(audit=audit)

        self.assertTrue(doc.startswith("<!DOCTYPE html>"))
        self.assertIn("ESO-Addons UI Studio", doc)

        # Zero external CDN script/link tags
        ext_script = re.search(r'<script[^>]+src=["\']https?://', doc, re.IGNORECASE)
        ext_link = re.search(r'<link[^>]+href=["\']https?://', doc, re.IGNORECASE)
        self.assertIsNone(ext_script, "HTML must not load external scripts")
        self.assertIsNone(ext_link, "HTML must not load external stylesheets")

        # All 5 theme presets present
        for preset in preview_ui.THEME_PRESETS:
            self.assertIn(preset["name"], doc)
            self.assertIn(preset["accent"], doc)

        # All screen modes present (including Material World LAM Settings)
        for screen_val in (
            'value="hub"',
            'value="mw-standalone"',
            'value="mw-settings"',
            'value="dd-hud"',
            'value="pa-map"',
            'value="guild-store"',
            'value="guild-target"',
            'value="xml-audit"',
        ):
            self.assertIn(screen_val, doc)

        # Material World labeled filters, clarified views, settings consistency & Day: All option
        for lbl in ("Price", "Day", "Character", "Category"):
            self.assertIn(f'mw-filter-label">{lbl}</span>', doc)
        self.assertIn('value="all"', doc)
        self.assertIn("History retention (days)", doc)
        self.assertIn("Enable Tracking", doc)
        self.assertIn("Combine identical items (Summary)", doc)
        self.assertIn("By Character", doc)
        self.assertIn("Combined", doc)
        self.assertIn("Data &amp; Pricing", doc)
        self.assertIn("← Back to Items", doc)
        self.assertIn("data-mw-open-settings", doc)
        self.assertIn("Reset HUD Position", doc)
        self.assertIn('renderMwSettings("proposed")', doc)
        self.assertIn("TAB_HELP_TEXT", doc)

        # Dungeon Dash split sound checkboxes & preview context menu
        for snd_lbl in ("Play start sound", "Play warning sound", "Play time-up sound"):
            self.assertIn(snd_lbl, doc)
        self.assertIn("Right-Click Menu (Proposed only)", doc)

        # Port Authority mini wayshrine SVG & non-overriding 24px badge caption
        self.assertIn("SVG_WAYSHRINE", doc)
        self.assertIn("Corner badge only", doc)
        self.assertIn("24px (Selected)", doc)

        # LootTrack dedicated stolen icon slot (no trailing STOLEN pill inside Item text)
        self.assertIn("lt-stolen-slot", doc)
        self.assertNotIn('class="stolen-dot">STOLEN', doc)

        # Guild Store uses native AGS filter sidebar chrome & studio bar outside it
        self.assertIn("Native AwesomeGuildStore Filter Sidebar", doc)
        self.assertIn("gs-preview-bar", doc)

        # Safe JSON embedding escapes </script>
        tricky = preview_ui._safe_json_for_script({"msg": "</script><!--hi"})
        self.assertNotIn("</script>", tricky)
        self.assertNotIn("<!--", tricky)
        self.assertEqual(json.loads(tricky)["msg"], "</script><!--hi")


if __name__ == "__main__":
    unittest.main()
