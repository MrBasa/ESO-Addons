-- English (default/fallback) localization for SpeedRun.
-- Override any string or table in lang/<language>.lua (loaded via $(language).lua in SpeedRun.txt).

SpeedRun = SpeedRun or {}
SpeedRun.L = SpeedRun.L or {}

local L = SpeedRun.L

-- Settings panel checkboxes
L.CHECK_ENABLED_LABEL = "Enable Speedrun Timer HUD"
L.CHECK_ENABLED_TOOLTIP = "Show the speedrun timer HUD when entering an eligible Veteran 4-person dungeon or Trial."

L.CHECK_INCOMPLETE_ONLY_LABEL = "Only activate when achievement is incomplete"
L.CHECK_INCOMPLETE_ONLY_TOOLTIP = "Only arm the speedrun timer if you have not yet completed the zone's speedrun achievement."

L.CHECK_LOCK_HUD_LABEL = "Lock HUD timer position"
L.CHECK_LOCK_HUD_TOOLTIP = "Prevent dragging the speedrun timer HUD."

L.CHECK_SOUNDS_LABEL = "Play timer sounds"
L.CHECK_SOUNDS_TOOLTIP = "Play audio cues when the timer auto-starts, reaches the warning threshold, and expires."

L.CHECK_PULSE_LABEL = "Pulse HUD border in warning window"
L.CHECK_PULSE_TOOLTIP = "Gently pulse the HUD border during the warning window until 0, increasing speed as time runs out."

-- Settings panel sliders & inputs
L.ALPHA_LABEL = "HUD Opacity:"
L.WARNING_THRESHOLD_LABEL = "Warning Threshold:"
L.MINUTES_LABEL_GENERAL = "Timer Minutes:"

-- Settings panel buttons & tooltips
L.BTN_RESET = "Reset Timer"
L.BTN_RESET_TOOLTIP = "Re-arm the timer and wait for first combat. Same as /speedrun reset."

L.BTN_STOP = "Stop Timer"
L.BTN_STOP_TOOLTIP = "Stop and hide the timer for this run. Same as /speedrun stop."

L.BTN_START_TIMER = "Start Timer"
L.BTN_START_TIMER_TOOLTIP = "Start a general-purpose countdown (if minutes entered) or stopwatch."

L.BTN_GEN_RESET = "Reset"
L.BTN_GEN_RESET_TOOLTIP = "Reset the general-purpose timer."

L.BTN_GEN_STOP = "Stop"
L.BTN_GEN_STOP_TOOLTIP = "Stop and hide the timer HUD."

-- Settings panel status
L.STATUS_FORMAT = "Zone: %s\nLimit: %s  |  State: %s"
L.STATUS_STOPPED = "STOPPED"
L.STATUS_NONE = "None"
L.STATUS_INSTANCE = "Instance"
L.LIMIT_FORMAT = "%.2g min (%s)"

-- Limit sources
L.SOURCE_CATALOG = "Catalog"
L.SOURCE_TRIAL = "Trial"
L.SOURCE_UNKNOWN = "Unknown"
L.SOURCE_GENERAL = "General"
L.SOURCE_STOPWATCH = "Stopwatch"

-- HUD labels
L.HUD_TITLE_TIMER = "Timer"
L.HUD_TITLE_STOPWATCH = "Stopwatch"
L.HUD_BADGE_NORM = "(Norm)"
L.HUD_BADGE_VET = "(Vet)"
L.HUD_BADGE_TRIAL = "(Trial)"
L.HUD_FALLBACK_DUNGEON = "Dungeon"
L.HUD_READY_FORMAT = "Ready (%s)"
L.HUD_READY_NO_LIMIT = "Ready (No limit)"

-- Chat messages
L.CHAT_RESET = "SpeedRun: timer reset (waiting for combat)."
L.CHAT_STOPPED = "SpeedRun: timer stopped."
L.CHAT_USAGE = "SpeedRun usage: /speedrun <minutes> | reset | stop"
L.CHAT_INVALID_MINUTES = "SpeedRun: enter a positive number of minutes (e.g. /speedrun 25)."

-- BasaTools help lines
L.HELP_LINES = {
    "In Veteran 4-person dungeons and Trials with a speedrun achievement, SpeedRun arms on entry and starts when you or any group member enters combat (ignoring 1-HP critters).",
    "Color shifts smoothly from Green (100%) to Yellow (at the Warning Threshold) to Red (0%), or directly Green to Red when Warning Threshold is 0%, then counts up negatively (-MM:SS) after expiration.",
    "Trials and Dungeon Finder (LFG) runs stop automatically on completion. Note: exiting the instance resets the timer.",
    "Outside a dungeon/trial, use Start Timer with optional minutes for a general-purpose countdown or stopwatch.",
}

-- Localization hooks for non-English clients:
-- Map localized lowercase zone names to canonical English keys in SpeedRunData.lua.
L.DUNGEON_NAMES = L.DUNGEON_NAMES or {}

-- Keywords used by the Achievement Journal fallback scanner (lowercase).
L.ACHIEVEMENT_TIME_KEYWORDS = { "minute" }
L.ACHIEVEMENT_EXCLUDE_KEYWORDS = { "without dying", "without suffering a death" }
