-- English (default/fallback) localization for DungeonDash.
-- Override any string or table in lang/<language>.lua (loaded via $(language).lua in DungeonDash.txt).

DungeonDash = DungeonDash or {}
DungeonDash.L = DungeonDash.L or {}

local L = DungeonDash.L

-- Settings headers & sections
L.HEADER_HUD_SETTINGS = "HUD & Alerts"
L.HEADER_TIMER_CONTROLS = "Timer Controls"
L.SUBMENU_HOW_TO_USE = "How to Use"

-- Settings checkboxes
L.CHECK_ENABLED_LABEL = "Enable Speedrun Timer HUD"
L.CHECK_ENABLED_TOOLTIP = "Show the speedrun timer HUD when entering an eligible Veteran 4-person dungeon or Trial."

L.CHECK_INCOMPLETE_ONLY_LABEL = "Only activate when achievement is incomplete"
L.CHECK_INCOMPLETE_ONLY_TOOLTIP = "Only arm the speedrun timer if you have not yet completed the zone's speedrun achievement."

L.CHECK_LOCK_HUD_LABEL = "Lock HUD timer position"
L.CHECK_LOCK_HUD_TOOLTIP = "Prevent dragging the speedrun timer HUD."

L.CHECK_SOUNDS_LABEL = "Play timer sounds"
L.CHECK_SOUNDS_TOOLTIP = "Play audio cues when the timer auto-starts, reaches the warning threshold, and expires."

L.CHECK_START_SOUND_LABEL = "Play start sound"
L.CHECK_START_SOUND_TOOLTIP = "Play an audio cue when the timer auto-starts. Checking this box previews the sound."

L.CHECK_WARNING_SOUND_LABEL = "Play warning sound"
L.CHECK_WARNING_SOUND_TOOLTIP = "Play an audio cue when entering the warning window. Checking this box previews the sound."

L.CHECK_EXPIRED_SOUND_LABEL = "Play time-up sound"
L.CHECK_EXPIRED_SOUND_TOOLTIP = "Play an audio cue when the timer expires. Checking this box previews the sound."

L.HUD_TOOLTIP_HINT = "Drag to reposition  |  Right-click for quick menu"
L.MENU_RESET = "Reset Timer"
L.MENU_STOP = "Stop Timer"
L.MENU_LOCK = "Lock HUD"
L.MENU_UNLOCK = "Unlock HUD"
L.MENU_SETTINGS = "Open Settings"

L.CHECK_PULSE_LABEL = "Pulse HUD border in warning window"
L.CHECK_PULSE_TOOLTIP = "Gently pulse the HUD border during the warning window until 0, increasing speed as time runs out."

-- Settings sliders & inputs
L.ALPHA_LABEL = "HUD Opacity"
L.WARNING_THRESHOLD_LABEL = "Warning Threshold"
L.MINUTES_LABEL_GENERAL = "Timer Minutes"
L.MINUTES_TOOLTIP = "Enter countdown minutes (leave blank for a count-up stopwatch). Disabled inside eligible Veteran dungeons/Trials."

-- Settings buttons & tooltips
L.BTN_RESET_POS = "Reset HUD Position"
L.BTN_RESET_POS_TOOLTIP = "Reset the Dungeon Dash timer HUD to its default screen position."

L.BTN_PREVIEW_HUD = "Toggle HUD Preview"
L.BTN_PREVIEW_HUD_TOOLTIP = "Show or hide a sample timer HUD outside dungeons so you can reposition it or test opacity."

L.BTN_RESET = "Reset Timer"
L.BTN_RESET_TOOLTIP = "Re-arm the timer and wait for first combat (or restart general timer outside instances). Same as /dungeondash reset."

L.BTN_STOP = "Stop Timer"
L.BTN_STOP_TOOLTIP = "Stop and hide the timer for this run. Same as /dungeondash stop."

L.BTN_START_TIMER = "Start Timer"
L.BTN_START_TIMER_TOOLTIP = "Start a general-purpose countdown (if minutes entered) or stopwatch."

-- Settings status
L.STATUS_FORMAT = "Zone: %s\nLimit: %s  |  State: %s"
L.STATUS_STOPPED = "STOPPED"
L.STATUS_PREVIEW = "PREVIEW"
L.STATUS_NONE = "None"
L.STATUS_INSTANCE = "Instance"
L.LIMIT_FORMAT = "%.2g min (%s)"

-- Limit sources
L.SOURCE_CATALOG = "Catalog"
L.SOURCE_TRIAL = "Trial"
L.SOURCE_ACHIEVEMENT = "Achievement"
L.SOURCE_UNKNOWN = "Unknown"
L.SOURCE_GENERAL = "General"
L.SOURCE_STOPWATCH = "Stopwatch"

-- HUD labels
L.HUD_TITLE_TIMER = "Timer"
L.HUD_TITLE_STOPWATCH = "Stopwatch"
L.HUD_PREVIEW_TITLE = "Dungeon Dash Preview"
L.HUD_PREVIEW_TIME = "15:00"
L.HUD_BADGE_NORM = "(Norm)"
L.HUD_BADGE_VET = "(Vet)"
L.HUD_BADGE_TRIAL = "(Trial)"
L.HUD_FALLBACK_DUNGEON = "Dungeon"
L.HUD_READY_FORMAT = "Ready (%s)"
L.HUD_READY_NO_LIMIT = "Ready (No limit)"

-- Chat messages
L.CHAT_RESET = "Dungeon Dash: timer reset (waiting for combat)."
L.CHAT_STOPPED = "Dungeon Dash: timer stopped."
L.CHAT_POS_RESET = "Dungeon Dash: HUD position reset to default."
L.CHAT_USAGE = "Dungeon Dash usage: /dungeondash [settings | help | reset | stop | start [minutes] | <minutes>]"
L.CHAT_INVALID_MINUTES = "Dungeon Dash: enter a positive number of minutes (e.g. /dungeondash 25)."
L.CHAT_DISABLED_IN_INSTANCE = "Dungeon Dash: general timer commands are disabled inside eligible Veteran dungeons and Trials."

-- Help lines
L.HELP_LINES = {
    "In Veteran 4-person dungeons and Trials with a speedrun achievement, Dungeon Dash arms on entry and starts when you or any group member enters combat.",
    "Color shifts smoothly from Green (100%) to Yellow (at the Warning Threshold) to Red (0%), or directly Green to Red when Warning Threshold is 0%, then counts up negatively (-MM:SS) after expiration.",
    "Trials and Dungeon Finder (LFG) runs stop automatically on completion. Note: exiting the instance resets the timer.",
    "Outside a dungeon/trial, use Start Timer (or /dungeondash <minutes>) with optional minutes for a general-purpose countdown or stopwatch.",
}

-- Localization hooks for non-English clients:
-- Map localized lowercase zone names to canonical English keys in DungeonDashData.lua.
L.DUNGEON_NAMES = L.DUNGEON_NAMES or {}

-- Keywords used by the Achievement Journal fallback scanner (lowercase).
L.ACHIEVEMENT_TIME_KEYWORDS = { "minute" }
L.ACHIEVEMENT_EXCLUDE_KEYWORDS = { "without dying", "without suffering a death" }
