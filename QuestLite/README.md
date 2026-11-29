# QuestLite

**Questie-style quest help for WoW: Forever, without the database.**

QuestLite gives you a zone-grouped quest tracker, objective markers and areas on the map, and a handful of quality-of-life touches, all built from the game's own quest data. There is no quest database to load, so it stays light on memory and plays nicely next to OpenMap.

It is designed to feel like part of the default UI: the tracker uses Forever's own fonts, colors and header art.

## Features

### Quest tracker
- Quests grouped by zone: class quests always on top, then your current zone, then the rest nearest first (or by level or name), with profession quests at the bottom
- Zone headers colored by the difficulty of their highest-level quest
- Ready-to-turn-in quests sorted to the top with a green check and turn-in text; collapsed zones show a check when something inside is ready
- `[2] [37] Quest Name`: party members on the quest, the same way Forever's quest log shows it
- Hover a quest for its full objective text, progress and which party members have it
- Click a quest to open it in the quest log and move the map to it
- Right-click a quest: untrack, focus, show/hide its map area, share, abandon. **Shift-right-click shares it** straight away
- **Quest item buttons** next to quests that have a usable item (click to use, Shift-click to link)
- Quest log capacity in the title, e.g. (38/40), orange when nearly full and red when full
- Failed quests say so, and quests that cost gold show what you have toward what is needed
- Too-high (red) quests sink to the bottom of their zone, and zones with nothing but too-high quests move down the list
- Right-click a zone: collapse, untrack all, **abandon all quests in the zone**
- Sort quests by level, name or progress; hide finished objectives
- Ctrl-drag to move, drag the corner to resize, mouse wheel to scroll
- Text size, zone header size and backing, background opacity, width and height are all adjustable

### Map
- Objective markers that show what you need to do: skull (kill), bag (collect), gear (use/interact), scroll (explore), with the quest level underneath in its difficulty color (42+ for elite)
- Shaded objective areas for **all** your quests, not just the tracked one
- Turn map layers on and off from Blizzard's map filter menu (the spyglass at the top right of the map), including OpenMap's townsfolk
- Click a marker to open the quest; right-click to hide or show its area. Hover a shaded area to see which quest it belongs to
- **Party members' quests on your map.** If your party members run QuestLite too, objectives for quests they have and you don't show up as smaller pins with that player's class icon in a class-colored ring. Hover to see who has it
- Turn-in markers (?) for quests that are ready to hand in: one per turn-in hub when zoomed out, then a Blizzard-style "?" over each turn-in NPC as you zoom in (and on the minimap). Hover to see who to turn in to
- Markers on the minimap too; your focused quest's marker sits on the minimap edge as a direction arrow
- Objective area on the minimap for your nearest quest (auto-focus, never overrides a quest you focus yourself)

### Quest givers and quest mobs
- **Quest givers ("!") on the world map for every zone**, showing only quests your character can actually take right now (level, race, class, faction, prerequisites, professions). Low-level ones show when Trivial Quests tracking is on. Hold Shift while hovering one to read its objectives before you pick it up
- **Quest giver NPC tooltips** list the quests that NPC offers you right now, with level colors. Hold Shift to see each quest's objectives
- **Quest mob icons on nameplates**: a skull on mobs you need to kill, a bag on mobs that drop one of your quest items
- If **OneForAll** is installed, quest givers, turn-in markers and quest mob icons are switched off automatically the first time (they may interfere with OneForAll's own markers). You can turn them back on any time in the options

### OpenMap support
- Markers and areas work on OpenMap's seamless map
- QuestLite's switches appear in OpenMap's menu
- Your quests for a dungeon listed on OpenMap's dungeon map

### Questing and party
- Quest progress on tooltips: mobs you need to kill, and items you need to collect (bags, loot, chat links)
- Sound and chat alert when a quest is complete
- Optional party announcements: every objective step, finished objectives, or completed quests
- Optional auto accept and auto turn-in (hold Shift to skip; quests with a reward choice always wait for you)

## Commands

- `/ql` show all switches and their state
- `/ql <option>` toggle one: `tracker`, `givers`, `turnins`, `mobs`, `blizzmarkers`, `pins`, `areas`, `minimap`, `minimaparea`, `focus`, `button`, `dungeon`, `tooltip`, `sound`, `accept`, `turnin`, `announce`, `announcedone`, `announcequest`
- `/ql config` open the options (also Esc > Options > AddOns > QuestLite, or the minimap button)
- `/ql reset` reset the tracker's position, collapsed zones and untracked quests
- `/ql debug` diagnostics, handy for bug reports

## Notes

- **WoW: Forever only** (interface 16001).
- **No full quest database.** Your quest markers and areas come from the game's own quest data. The exceptions are quest givers and turn-in NPCs: the game does not expose them to addons on Forever, so QuestLite bundles a small table of quest start and turn-in points (about 550 KB: roughly 4,300 quest starts and 4,800 turn-ins) generated from QuestieDB's Forever data. Objective text for Shift-hover lives in the separate `QuestLite_Text` folder, which loads only the first time you use it. Townsfolk for OpenMap (trainers, bankers, innkeepers, vendors, mailboxes) live in `QuestLite_Townsfolk` (about 170 KB), which loads only when OpenMap is installed and Questie isn't.
- **Minimap area and Blizzard's markers:** both depend on the game's `questPOI` setting, and Blizzard's world map quest markers sit right on top of QuestLite's pins. QuestLite turns `questPOI` on while the world map is closed (for the minimap area) and off while it is open, unless you turn on "Blizzard quest markers on world map". With both options off, your original setting comes back.
- **Blizzard's tracker** is tucked away while QuestLite's is on, and stays hidden even in combat. Turn it back on from the tracker's settings menu.
- **Quest item buttons and combat:** the game does not let addons move these buttons in combat. While any are showing, the tracker keeps its layout during combat and catches up as soon as combat ends.

## Bug reports

Please include the output of `/ql debug` and any red "QuestLite error" line from chat.

## License

QuestLite is licensed under the **GNU General Public License v3.0** (see `LICENSE.md`), because its quest-start table is derived from QuestieDB, which is GPL-3.0.

### Third-party libraries

The embedded libraries in `Libs/` keep their own licenses and are not covered by QuestLite's GPL-3.0:

- **LibStub**: public domain
- **CallbackHandler-1.0**: Ace3 BSD-style license (see `Libs/CallbackHandler-1.0/LICENSE.txt`)
- **HereBeDragons** by Nevcairiel: embeddable library, distributed unmodified with its original headers

Game icons and textures are referenced by path from the game client and are not included.

## Credits

- [HereBeDragons](https://www.wowace.com/projects/herebedragons) by Nevcairiel (map pins), BSD license
- LibStub and CallbackHandler-1.0 from Ace3
- [OpenMap](https://www.curseforge.com/wow/addons/openmap) for its public addon API
- Quest-start data derived from [QuestieDB](https://github.com/Questie/QuestieDB) (Forever data and corrections) and [Questie](https://github.com/Questie/Questie)'s quest blacklist, by the Questie and QuestieDB contributors, GPL-3.0
