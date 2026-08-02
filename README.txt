MobWorth v0.3.2
================

INSTALL
Copy the MobWorth folder into:
World of Warcraft\_classic_era_\Interface\AddOns\

DATABASE
- Complete Vanilla creature-drop baseline derived from pfQuest/VMaNGOS data.
- 4,048 NPCs, 28,072 NPC-item drop relationships, and 2,384 unique items.
- Drops below 1.00% are excluded, including most random world-drop noise.
- Vendor prices are read from the WoW client, so the first hover may briefly
  show "Loading some vendor prices..." while item data is cached.
- The source database does not provide a reliable per-NPC raw coin range.
  Personal observed averages do include actual coin looted.

WHAT IT DOES
- Adds estimated vendor value per kill to creature tooltips.
- Tracks the vendor value actually looted by this character.
- Keeps the most recent 100 looted kills per NPC per character.
- Shows observed average and percentage above/below the bundled estimate.
- Shows the top three expected-value contributors.
- Records unexpected item IDs internally for a future celebration feature.
- Does not include skinning.

COMMANDS
/mobworth help
/mobworth on
/mobworth off
/mobworth stats
/mobworth database
/mobworth reset [npcID]
/mobworth resetall
/mobworth threshold 1
/mobworth debug

DATA ATTRIBUTION
The bundled baseline was generated from the MIT-licensed pfQuest Vanilla
Database, which identifies VMaNGOS as its Vanilla data source.
See LICENSE-pfQuest.txt for the pfQuest MIT license.


v0.2.3 tooltip change:
- The mob-level Estimated vendor EV remains expected value per kill.
- The Top value drops section now shows each item's actual per-item vendor sell price, alongside its drop chance.
- Items remain ordered by their contribution to the mob's expected value.


v0.2.3 tooltip styling:
- Renamed Estimated vendor EV to Est. Vendor (EV).
- Added gold/silver/copper coloring to all money values.
- Added a stronger Top Value Drops header and separator.
- Displayed drops are sorted by drop chance, highest first.


v0.3.2 celebration proof of concept:
- Tooltip headers are now [MobWorth] and bright-green [Top Value Drops].
- Looting Tiger Meat from Young Stranglethorn Tiger (NPC 681) opens a centered celebration popup.
- Popup is movable by dragging its upper area, resizable from its lower-right grip, and remembers position/size.
- Uses only LOOT_OPENED source data, so trades, mail, crafting, and ordinary inventory changes do not trigger it.
- Plays a built-in WoW celebration/alert sound.
- /mobworth testcelebration previews the popup.
- /mobworth celebration on|off toggles celebrations.


v0.3.2: Loot celebration capture now uses LOOT_READY plus guarded retries for Classic auto-loot compatibility.
