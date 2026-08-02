# Changelog

## 0.3.4
- Replaced the Tiger Meat-only celebration test with a general rare-drop trigger.
- Celebrations now fire for items whose bundled drop chance from the exact NPC is 2.0% or lower.
- Kept loot-window-only detection, source matching, retry timing, and duplicate suppression.
- Because the bundled database excludes drops below 1%, the currently identifiable celebration range is 1.0% through 2.0%.

## 0.3.3
- Fixed empty-corpse handling when Classic returns `false` from `GetLootSourceInfo`.
- Loot-source reads are now normalized before iteration.
- Empty corpses no longer produce Lua errors or false celebrations.

## 0.3.2
- Fixed rare-loot celebration detection with auto-loot by capturing on `LOOT_READY`.
- Added guarded retries for loot-slot population timing.
- Prevented duplicate celebration popups for the same loot window.

## 0.3.1
- Added configurable celebration duration and emote sound selection.
