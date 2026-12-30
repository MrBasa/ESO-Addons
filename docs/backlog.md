# Backlog

Planned ideas and future improvements for **ESO-Addons** (not yet scheduled or implemented).

## Dynamic ESO XML + Lua UI Renderer

**Goal:** Replace hand-authored HTML layout mockups with a generic offline UI previewer capable of loading *any* ESO add-on's `.txt` manifest, `.xml` layouts, and `.lua` code dynamically and rendering it in a browser without launching ESO.

**Why static XML parsing alone isn't enough:**
Many ESO UIs (for example `BasaToolsTweaks`, `BasaToolsOptionsHost`, `LibAddonMenu-2.0`, and `ZO_ScrollList` row templates) construct or re-anchor controls dynamically in Lua at runtime, so a pure static XML renderer misses most of what users actually see.

**Proposed 3-layer architecture (reusing existing `.shared/tools/`):**
1. **Manifest & XML template indexer (Python):** Index `.shared/tools/esoui/esoui/**/*.xml` to resolve `inherits="ZO_..."` virtual template chains into full control trees with default dimensions, anchors, fonts, and backdrop/edge properties.
2. **Headless `esolua` runtime:** Execute an add-on's real manifest `.lua` files against a reusable mock `WINDOW_MANAGER` (recording `CreateControl` / `CreateControlFromVirtual`, `SetAnchor`, `ClearAnchors`, `SetDimensions`, `SetColor`, `SetText`, `SetHidden`, handlers, etc.) plus lightweight shims for `ZO_ScrollList`, `ZO_ComboBox`, `ZO_CheckButton`, `ZO_SortHeader`, and `LibAddonMenu-2.0`, paired with small per-addon mock-data fixtures.
3. **Anchor solver + generic DOM/CSS renderer:** Solve ESO's 1-anchor / 2-anchor constraints in Python (compact because ESO caps controls at 2 anchors — and capable of catching real ESO `"already has two anchors"` bugs offline) and stream the resulting Control Tree JSON to a generic browser renderer via local `--serve` (~10–30 ms reload turnaround on edits, resizes, and clicks).

**Reuse from `scripts/preview_ui.py`:**
- Reuse the XML parser, anchor solver core, and local `--serve` HTTP server shell.
- Replace the hand-authored per-addon HTML mockups with the generic `esolua`-driven Control Tree renderer.

**Estimated scope & known limitations:**
- **Effort:** Medium (~1–2 focused sessions for a solid v1; roughly 800–1,500 LOC across the Lua shim, XML template resolver/anchor solver, and generic DOM renderer).
- **Strong fit for:** Exact anchor geometry, resizing, clipping/overflow/overlap checks, flat/themed backdrops & colors, dynamic Lua-built panels, `ZO_ScrollList` rows, and interactive clicks.
- **Hard limits / diminishing returns:**
  - Stock ESO `.dds` textures and icons live inside packed game archives (not in `.shared/tools/esoui/`), so stock textures render as styled placeholders unless extracted separately.
  - Proprietary ESO fonts (`Univers`/`Futura`) are approximated with browser fonts (~±5–10% text-width variance).
  - UI injected into ZOS internals (World Map pins, AwesomeGuildStore/Trading House rows, target unit frame) still requires tiny synthetic host frames.
  - Live data libraries (`LibPrice`, `LibHistoire`, `TamrielTradeCentre`) still need lightweight fixture scenarios per add-on.
