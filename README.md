# MobWorth

MobWorth is a WoW Classic Hardcore addon that adds estimated vendor value per kill to creature tooltips and tracks a rolling per-character observed average.

## Install
Copy the `MobWorth` folder into `_classic_era_/Interface/AddOns/`.

## Commands
- `/mobworth config`
- `/mobworth stats`
- `/mobworth database`
- `/mobworth testcelebration`
- `/mobworth help`

## Data
The bundled Vanilla loot baseline is derived from pfQuest/VMaNGOS data and excludes drops below 1%. See `LICENSE-pfQuest.txt`.


## Rare-loot celebrations
MobWorth celebrates items with a bundled drop chance of 2.0% or less from the exact NPC being looted. The current baseline database excludes entries below 1%, so the identifiable range is currently 1.0%–2.0%. Only actual loot-window events qualify; trades, mail, purchases, crafting, and ordinary inventory changes do not.
