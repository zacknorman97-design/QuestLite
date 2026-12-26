# QuestLite

**Questie-style quest help for WoW: Forever, built to stay light.**

QuestLite gives you a zone-grouped quest tracker, objective markers and areas on the map, quest givers for every zone, and a window that tells you where to level, what to grab before a dungeon, and what your class and reputation quests are. It uses the game's own quest data wherever it can and loads its extra data only when you need it, so it stays light on memory and plays nicely next to OpenMap.

It's designed to feel like part of the default UI: Forever's own fonts, colors and art throughout.

## The QuestLite window

Open it with `/ql`, the minimap button, or the tracker's right-click menu. Six tabs, resizable, and it remembers where you were.

- **Where to Level:** zones ranked by how many quests you can pick up right now (no grey or red ones), with how many quest chains start there and which lead to dungeon quests or an attunement. Click a zone for its quests, or its map icon to open it on the map
- **Quests near me:** everything you can pick up within 500 yards, nearest first
- **Dungeon Prep:** each dungeon with its level range (including Forever's new ones like The Drowned City and Alcaz Prison), with one row per dungeon quest at your level, grouped into Pick up now (outside, with their zones), Pick up inside, In your quest log, Not yet and Start not known. Chain starts you can take now are listed under Pick up now, and a quest behind a chain says how far along it you are and what to do next. Each line says what to do ("Talk to...", "Loot Damp Note from..."), with a Show on map button
- **Reputation:** factions sorted by how much reputation you can earn right now, your standing with a goal ("+4,350, enough for Honored"), and repeatable turn-ins with how many of the items you're carrying
- **Class Quests:** what to do next for your class, your class quests grouped by level with what they unlock (Defensive Stance, totems, Bear Form, the paladin and warlock mounts...), and a chat alert when you level into a new one
- **Party:** party sync status and options
- **Settings:** every option, grouped by where it shows up
- **Quest search:** a search box at the top of the window finds quests by name, quest giver or the mob that drops the starter, and by objective text if you tick it
- **Quest details:** click any quest for what to do next, where the chain starts, where to pick it up and turn it in (each with a map button), its objectives, its whole chain and its rewards. Hover a reward for the full item, Shift-click to link it, Ctrl-click to preview it
- **Tags:** [43D] means you have to go inside the dungeon; [40+] means group content (elite mobs, or right outside a dungeon)

## Quest tracker

- Quests grouped by zone: class quests on top, then your current zone, then the rest nearest first (or by level or name)
- Ready-to-turn-in quests on top with a green check; zone headers colored by difficulty
- `[2] [37] Quest Name`: party members on the quest, like Forever's quest log
- Hover a quest for its objectives, progress, rewards, chain and which party members have it (with their progress if they run QuestLite)
- Right-click a quest to untrack, focus, show or hide its area, share or abandon. Shift-right-click shares it straight away
- Quest item buttons, plus a key binding that uses your focused or nearest quest's item
- Timed quests count down; other zones can collapse by themselves
- Quest log capacity in the title, failed quests marked, too-high quests sink to the bottom
- Move, resize, and adjust text size, colors and opacity

## Map

- Objective markers: skull (kill), bag (collect), gear (use), scroll (explore), with the quest level underneath
- Shaded objective areas for **all** your quests, not just the tracked one
- Turn-in "?" markers: one per hub zoomed out, one per NPC zoomed in, and on the minimap
- Quests with no objective location (like Craftsman's Writs) show a grey turn-in "?" with what's still needed
- Hovering a quest giver on the minimap lists its quests
- **Quest givers ("!") for every zone**, only for quests your character can actually take. Hold Shift over one to read its objectives first
- Turn map layers on and off from Blizzard's map filter menu (the spyglass)
- Minimap markers, a direction arrow for your focused quest, and its objective area on the minimap

## Playing in a group

- **Party members' quests on your map**, with their class icon, **even if they don't run QuestLite.** The game reports their quests while you're in the same zone; QuestLite remembers them after you split up. If they do run QuestLite, the pin shows their progress too
- **Party mobs:** mobs your party needs get a blue skull or bag on their nameplate, and their tooltip says who needs them
- Item tooltips say which party member still needs an item
- Optional party announcements and auto-share

## Tooltips and helpers

- Quest progress on mob and item tooltips; quest giver NPC tooltips list what they offer you
- **Kill XP** on mob tooltips, with how many kills to your next level
- Quest chains ("Part 2 of 7, next: ...") and rewards in quest tooltips
- Click a quest link in chat for its rewards as hoverable icons. Questie users' chat links become readable quest links
- Quest mob icons on nameplates
- Optional auto accept and auto turn-in (hold Shift to skip)

## Fills its own gaps

When you accept a quest QuestLite doesn't know (Forever keeps adding them), it learns the quest, its giver and where, and treats it like any other. QuestLite users share these with each other automatically over hidden addon messages (party, guild and a hidden channel; quiet in fights and instances; checked and rate limited). `/ql missing` copies them so they can go into the addon for everyone.

## OpenMap support

- Markers, areas and party pins work on OpenMap's seamless map, including areas for the zones around the one you're viewing
- QuestLite's switches appear in OpenMap's menu
- Your quests for a dungeon on OpenMap's dungeon map, and townsfolk (trainers, bankers, mailboxes) when Questie isn't installed

## Commands

- `/ql` opens the window; `/ql new` shows what's new
- `/ql next`, `/ql dungeons`, `/ql rep`, `/ql class`, `/ql config` open that tab
- `/ql <option>` toggles one: `tracker`, `givers`, `turnins`, `mobs`, `pins`, `areas`, `minimap`, `tooltip`, `xp`, `share`, `party`, `links`, `sound`, `accept`, `turnin`, and more (`/ql help` lists them)
- `/ql search <name>` finds a quest
- `/ql why <quest>` says why a quest isn't showing as available
- `/ql learned` how many quests were learned or shared; `/ql missing` copies them
- `/ql reset` resets the tracker; `/ql defaults` resets every setting
- `/ql debug` and `/ql report` for bug reports

## Notes

- **WoW: Forever only** (interface 16001).
- **What's bundled:** the game doesn't tell addons who gives or takes in quests, so QuestLite bundles quest start and turn-in points generated from QuestieDB's Forever data (about 580 KB). Everything else (objective text, chains, dungeon quests, rewards, reputation, objective spots and mobs) lives in the `QuestLite_Text` folder, which loads only the first time something needs it. OpenMap townsfolk live in `QuestLite_Townsfolk`.
- **Party sync** needs the same QuestLite version on both sides (2.0.0 isn't compatible with 1.6.x). Map pins for party members without QuestLite need nothing from them.
- **Blizzard's markers:** QuestLite manages the game's `questPOI` setting so the minimap area works without Blizzard's world map markers covering QuestLite's. Turn on "Blizzard quest markers on world map" to keep them.
- **OneForAll:** QuestLite's quest givers, turn-in markers and mob icons switch off the first time OneForAll is found, so markers don't double up. Turn them back on in Settings any time.

## Bug reports

Please include the output of `/ql debug` (or `/ql report`) and any red "QuestLite error" line from chat.

## License

QuestLite is licensed under the **GNU General Public License v3.0** (see `LICENSE.md`), because its quest data is derived from QuestieDB, which is GPL-3.0.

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
- Quest data derived from [QuestieDB](https://github.com/Questie/QuestieDB) (Forever data and corrections) and [Questie](https://github.com/Questie/Questie)'s quest blacklist, by the Questie and QuestieDB contributors, GPL-3.0
- Kill XP formula and the learn-and-share approach from Craft Map
