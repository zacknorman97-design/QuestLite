# QuestLite changelog

## 2.0.4

- **About 170 missing quests are back**, including Test of Faith, The Fargodeep Mine, The Jasperlode Mine, The Defias Brotherhood and nearly every escort quest (Rescue OOX-17/TN!, Stinky's Escape). The data build mistook a flag meaning "completed by exploring or a scripted event" for "holiday quest" and left them all out. Dungeon Prep gets 20 back too, like Willix the Importer, Jail Break! and Gnomer-gooooone!. Only real holiday quests are left out now
- **Dungeon Prep sections fixed:** "Pick up inside" now means the giver (or the drop that starts it) is inside the dungeon. Quests you pick up outside, like Deviate Hides from Nalpak or Serpentbloom in Thunder Bluff, are under "Before you go" with where to get them. The "D" still marks quests whose objectives are inside
- **Quest chains held together again:** normal chain steps like Hamuul Runetotem and Nara Wildmane were wrongly marked "Optional: leads to ..." and shown as loose quests, which broke chains apart all over the window. Only real optional lead-ins (like Trouble in the Deeps) are marked now, from QuestieDB's own breadcrumb list
- **Forever's new dungeons in Dungeon Prep:** The Drowned City (quests 38-40), Krol'dok Stronghold (41-45), Alcaz Prison (53), Blackmaw Hold (55-60) and The Shaper's Terrace (60), from QuestieDB's latest data
- Quest data refreshed from QuestieDB and Questie as of Dec 7: 29 new quests, 20 Horde/Alliance differences. Quests Forever removed or replaced are gone too, like the old tier 0.5 upgrade quests ("An Earnest Proposition", "Just Compensation"), which now use Forever's new versions
- **Dungeon Prep, reorganised (like OneForAll's):** one row per dungeon quest, nothing else. Optional lead-ins and the chains outside the dungeon don't get rows of their own. Sections: Pick up now (outside), Pick up inside, In your quest log, Not yet. A quest behind earlier steps says how far along its path you are and what to do next, with where: "Chain 1/4 · next: KILL ON SIGHT: Dark Iron Dwarves · WANTED, Badlands (4, 47)", or why that step isn't open yet ("needs level 58"). When that step is already in your log it says so, in green. Later chain parts can no longer show as available before the parts before them
- **Chain starts you can take now are in "Pick up now":** a quest outside the dungeon that starts a chain into it (Rear Guard Patrol, A Recipe For Death, Disharmony of Flame) gets its own row there, marked "Starts the chain to The Wrath of Rath'mael", with a map button. The locked dungeon quests point back to it ("Starts with Rear Guard Patrol, listed above · 3 steps"), or say what the start still needs ("needs Disharmony of Flame first"). On a chain you're on: "Chain in your log: finish ... (step 1 of 3)", in green
- Quests that start from an item name the item ("Loot Crest of Lordaeron inside the dungeon"), even without drop data, and no longer say "(may need an earlier quest)"
- Quests with no start in the data get their own "Start not known" section instead of "Pick up now"
- **The five dungeon quests QuestieDB has no start for now have one**, looked up on warcraft.wiki.gg, Icy Veins and Warcraft Tavern: Abominable Creatures (Captain Truman, Ruins of Lordaeron), Ever After (Rugged Traveler, Blackrock Depths), Feeding Time! (Flesh-Eating Lasher, Blackmaw Hold), Digestible Research (Torn Field Journal by the entrance, The Shaper's Terrace) and Libram of Binding (Lorekeeper Lydros, Dire Maul)
- Dungeon quests only one faction can take are hidden from the other, going by the quest's race requirement (Abominable Creatures and Digestible Research are Alliance-only)
- Chain names keep their colons ("KILL ON SIGHT: Dark Iron Dwarves" showed as "KILL ON SIGHT  Dark Iron Dwarves")
- **Quest chain on the quest page follows the quest's own path:** a side quest shows the steps that lead to it (The Elite of the Elite > Right Place, Wrong Time > A Little Payback), and each step is marked Done, In log, Required, Dungeon quest or This quest
- **Branching chains elsewhere:** in the other tabs, quests that open after a step of a chain sit on that chain's card ("after part 2: Blood Red Bandanas") instead of standing alone

## 2.0.3

- Quest starter announcements link the quest properly. The link was built by hand and the server stripped it to plain text; QuestLite now asks the game for the quest first and uses its own link (plain [name] if the game doesn't have it within 2 seconds)
- If the game ever blocks an action and blames QuestLite (the "blocked from an action only available to the Blizzard UI" popup), QuestLite remembers what was blocked and `/ql debug` shows it, so it can be fixed
- **Craftsman's Writ turn-ins show with OneForAll:** when OneForAll is loaded, QuestLite leaves turn-in markers to it, but OneForAll has no turn-in data for writs, so nothing showed. QuestLite now always draws writ turn-ins. `/ql debug` shows whether turn-in markers are on and how many are drawn
- **Turn-in "?" for quests with nowhere else to go:** a quest in your log with no objective location (like a Craftsman's Writ, whose items are crafted or bought) shows its turn-in as a grey "?" until it's done, then the usual yellow one. Its tooltip lists what's still needed with your progress (finished parts in green), then who to turn it in to
- **Minimap quest giver tooltips work:** hovering a quest giver blip on the minimap lists the quests that giver has for you (Shift for objectives). The game hides minimap tooltip text from addons on Forever, so QuestLite now works out which givers are under the cursor from its own data instead of reading the name
- **Faction differences:** where Horde and Alliance have different pre-quests or chain links for the same quest, QuestLite uses your faction's version (17 quests, from QuestieDB's faction corrections)
- **More quest data:** quest givers listed only on the NPC's side and items listed as quest starters are now included (QuestieDB's item start list adds one more quest-starting drop). Craftsman's Writs never show a "!" at their turn-in NPC
- **Smoother in fights:** QuestLite rebuilds its quest list once per burst of quest log updates instead of every time, which cuts work and memory churn while you kill quest mobs
- **Party scan spread out:** checking what party members without QuestLite are on now runs over several frames, so it never causes a hitch
- `/ql debug` shows memory in use after a cleanup, and before it. The old number included garbage Lua hadn't collected yet, which made it look much bigger

## 2.0.2

- Craftsman's Writs show their turn-in "?" on the map: 137 of the 150 writs now have a turn-in NPC (the other 13 have no turn-in data yet)
- Quest data now includes QuestieDB's corrections from player traces, which record who starts and takes quests as seen in game. About 400 Forever quests that were missing are now known, and quests whose turn-in NPC was only listed there get a turn-in "?"
- Dungeon Prep shows each dungeon's level range under its name and next to its title, like "Level 24-32" or "Raid, level 60". Dungeons without a standard range (Forever's own, Deeprun Tram) show their quests' levels instead, like "Quests 21-22"
- Party sync: a party member whose full name has a space (like "Svp Reborn") was listed twice, once as synced and once as "no QuestLite", with doubled pins. Now they're one person
- Party sync: objective text with color codes, or cut in the middle of an accented letter, made the game refuse the message (the "Send failed: 9"). Both are cleaned up before sending, and the Party card now says how many messages didn't send, only while it's recent

## 2.0.1

- **Mobs that drop a quest starter:** their tooltip says what they drop and which quest it starts, like "Drops Sharptalon's Claw: starts [30] Sharptalon's Claw", while you can still take that quest. It notes when you already have the item, or when you're too low to start it. 73 quests from about 810 mobs, from QuestieDB
- **Quest starters on the map:** quests that start from an item a mob drops get a "!" with a small bag where the item drops (the mob's spot, or the busiest patch when several mobs drop it), on the world map and minimap. The tooltip says what drops it and from whom; Shift for objectives. Settings > World Map
- **Announce quest starters:** looting an item that starts a quest tells your party, like "QuestLite: looted [Sharptalon's Claw], it starts [Sharptalon's Claw]", with the quest as a clickable link. On by default; Settings > Party, or /ql announcestarter
- **Quest givers on the minimap:** QuestLite draws "!" on the minimap for the zone you're in, with the same tooltip as the world map (hold Shift for objectives). Skipped while OneForAll is loaded, since it draws its own. Settings > Minimap
- Quests whose only giver stands in the other faction's capital (like In Search of Thaelrid in Darnassus for Horde) count as the other faction's, along with what follows them, so they stop showing in your lists and as "!" pins
- A quest that appears twice (an Alliance and a Horde copy, or a chain part and a single card) shows once in the window's lists
- NPC tooltips no longer list a quest twice when OneForAll lists it too: QuestLite leaves OneForAll's line and, with Shift held, just adds the objectives
- Quest mob, kill XP and party lines on tooltips are checked before they're added, so they never show twice
- /ql tipdebug logs what a tooltip does for 30 seconds (a test tool for tooltip bugs)
- **Quest search:** a search box in the window's top bar, from any tab. Finds quests by name, then by quest giver (or the mob that drops the starter), and with "Search objectives" ticked, by objective text. Results look like the other lists, with the quest page and map buttons. Quests for your character only; "Show completed" adds the ones you've done. Also /ql search <name>
- **Dungeon Prep is easier to follow:**
  - Quests are grouped by what you do: Before you go (pickups outside, with the zones listed), Pick up inside, In your quest log, and Not yet (folded closed; click to open). A summary line up top counts each group
  - Start lines say what to do: "Talk to Tsunaman, Stonetalon Mountains (47, 64)", or for drops, "Loot Damp Note from Blackfathom Tide Priestess inside the dungeon". Drop-started quests get a bag icon
  - Folded chains show the part that comes next ("then: 2. ...") instead of hiding it
  - Section headers stand out: a gold band and rule with space above, and the count in brackets
  - Chain headers are plain white instead of blue, and the dungeon list is wider so names and counts fit
  - The quest page has labelled rows, each with its own Show on map button: Chain starts at, Starts at, Turn in. A "Next step" line says what to do now ("Do the objectives, then turn in to Je'neu Sancrea" when it's in your log)
- Optional lead-in quests (like Trouble in the Deeps, which closes once you take The Essence of Aku'Mai) are no longer treated as a required chain part. They're marked "Optional: leads to ..." and the quest they lead to no longer says "Not yet"
- Chain parts that share a name say "do part 1 first" instead of naming themselves
- Party announcements (progress, objectives done, quest complete, quest starters) link the quest, so party members can click it to read it
- The hidden QuestLiteShare channel no longer takes channel 1: it waits until the game has joined General, and gives up slot 1 if it ever lands there

## 2.0.0

The biggest update yet: the QuestLite window, party pins for everyone, and a lot more. Your settings carry over. Party sync needs everyone on 2.0.0.

- **New QuestLite window** in Blizzard's style, with six tabs (Where to Level, Dungeon Prep, Reputation, Class Quests, Party, Settings). Open it with the minimap button, `/ql`, or the tracker's right-click menu; it remembers the last tab and its size. Drag the bottom-right corner to make it bigger; the lists use the extra room and long lines wrap instead of being cut off
  - **Where to Level:** zones ranked by how many quests you can pick up right now (no grey or red ones), with how many quest chains start there and which lead to dungeon quests or an attunement (Onyxia, Molten Core, UBRS, BWL, Scholomance, Naxxramas). Hover a zone for its chains; click it for the zone's quests as chain cards (same layout as Dungeon Prep), or click its map icon to open the zone on the world map
  - **Dungeon Prep:** dungeons for your level and the quests to grab before each one: who gives them and where, what's in your log, and shown as compact cards: one per quest chain with its next step and where to start it, plus a Show on map button that opens the map and pins the quest giver. Click a chain to see every part (done, in your log, or locked) Covers 581 quests in 31 dungeons and raids
  - **Party:** live party sync status (who's sharing, how many quests, when), party options, and buttons for the bug report and missing quest list
  - **Settings:** every option, grouped by where it shows up (Quest Tracker, Tracker Appearance, World Map, Minimap, Tooltips, Nameplates & Chat, Automation & Sounds), with full-width labels, OneForAll notes under the options they affect, and Reset to defaults
- **Quest details:** click any quest in the window for its full page: objectives (and the full story once it's in your log), where to get it, its whole chain (each part clickable) and its rewards
- **Reward items you can hover:** rewards show as item icons in the window: hover for the full item, Shift-click to link it, Ctrl-click to preview it. Chain cards say what the chain ends with. From QuestieDB's item data, about 1,580 quests
- **Quest links:** clicking a quest link in chat adds a strip of hoverable reward icons under its tooltip
- `/ql debug` and the bug report now show QuestLite's memory use
- Blizzard's Settings > AddOns > QuestLite now has a button that opens the window
- `/ql` opens the window; `/ql next`, `/ql dungeons` and `/ql config` open it on that tab; `/ql help` lists the commands
- **Leaner party sync:** objective names are sent once per quest, then only the progress numbers (a kill is now about 12 bytes instead of the whole objective text), and progress is shared for every quest in your log, including ones with no map marker. Party members who missed the names ask for them automatically. Everyone in the party needs this version
- **Quest chains in tooltips:** "Part 2 of 7, next: Raising Spirits" on quest, map pin, quest giver and quest link tooltips
- **Rewards in quest tooltips:** XP and money
- **Quest item keybind:** Key Bindings > AddOns > QuestLite > "Use nearest quest item" uses your focused quest's item, or the nearest quest that has one
- **Timed quests** show a countdown in the tracker, red in the last minute
- **Auto-collapse other zones** (tracker menu or Settings): only the zone you're in and your class quests stay open; zones you open by hand stay open until you move on
- **Party loot hint:** item tooltips say which party members still need the item for a quest, like "Grick Rimes needs this (3/6)" (needs party sync)
- **Auto-share** (optional): shares a quest with your party when you accept it
- **`/ql missing`:** quests you've accepted that QuestLite has no data for, with the quest giver and where you were, ready to copy
- **`/ql report`:** debug info and errors in a box you can copy for bug reports
- Quest mob icons now sit on the right side of enemy nameplates
- Data tools: one `build_all.py` script, plus a weekly GitHub workflow that rebuilds the quest data from QuestieDB and opens a pull request when it changed
- **Window fixes:** quest lists stop at the end instead of scrolling into empty space, a quest that doesn't fit no longer spills over the bottom (its reward icons covered "scroll for more"), the dungeon list scrolls when "Show all" makes it longer than the window, long dungeon names stay on one line, and the Party status card grows to fit its text
- **Chains skip the other side's quests:** a chain that starts with an Alliance-only quest (like The Brassbolts Brothers before Gahz'rilla) no longer shows that part to Horde, and the other way round. If a quest really isn't for you, the detail page says why (faction, race or class)
- **+ for group content:** quests whose work is elite enemies out in the world, or right outside a dungeon's entrance (like the chests in Uldaman's outer cave), show as [40+]. D still means you have to go inside. About 170 quests, worked out from QuestieDB's mob ranks and dungeon entrances
- **Reputation on quest details:** the detail page lists the reputation a quest gives
- Long quest lists only rebuild when your quests change, so scrolling and opening chains stay quick
- **Smooth scrolling:** quest lists scroll by pixels with a real scroll bar (drag it, or use the wheel) instead of jumping a whole quest at a time, and keep your place when a chain opens or the window refreshes
- **Reputation tab:** factions sorted by how much reputation you can earn from quests right now, with home cities folded under their own heading. Each faction shows your standing as a bar, how far the quests you can do take you ("+4,350, enough for Honored"), and its repeatable turn-ins with how many of the items you're carrying. A marker in the list shows which factions you have turn-in items for. Shows quests up to 5 levels above you; tick "All levels" for the rest. /ql rep
- **Class Quests tab:** an "Up next" card with the class quest you can pick up now (or the next one you'll reach), then every quest for your class and race grouped by level. Chains say what they unlock where it matters (Defensive Stance, totems, Bear Form, pet taming, the paladin and warlock mounts). Tick "Show completed" to see finished ones. Quests that just leave one class out and profession quests don't count. /ql class
- **Class quest alerts:** a chat message when you level into a new class quest (and one at login if any are waiting), with a clickable quest link. Turn it off in Settings
- **Notes on quest cards:** Dungeon Prep and zone pages mark class quests and reputation with factions worth noting (not home cities), like "+75 Timbermaw Hold"
- Quests you can no longer get because you took the other branch now drop off the lists
- **Party progress in quest tooltips:** "Party members on this quest" (which the game reports for anyone, QuestLite or not) now shows each member's progress next to their name when they run QuestLite, like "Grick  Hyena Hide: 4/6", or "ready to turn in"
- **Party pins without QuestLite:** party members who don't run QuestLite now get map and minimap pins too. The game tells QuestLite which quests they have, and each one is pinned where most of its objectives are (from QuestieDB). Turn-ins aren't pinned for party members. No progress for them, since only QuestLite can share that. The game only reports their quests while you're in the same zone, so QuestLite remembers what it saw (even across /reload) and keeps their pins when you split up, refreshing the next time you're together; tooltips say when it was last seen. The Party tab lists them as "locations only". Adds about 36 KB to the QuestLite_Text folder
- /ql probe: checks which of your party members' quests the game reports (a test tool)
- /ql scan: checks party members without QuestLite right now and says what was found (a test tool)
- **Cleaner party pin tooltips:** the quest title with its level, what the quest asks for (from QuestLite's bundled quest text), one line per party member (with "2/3 done", "ready to turn in", or when they were last seen), their objective progress always shown for QuestLite users (no Shift needed), and a single blue "Party quest" footer
- **Party quest mobs on nameplates:** mobs your party members need (for quests you don't have) get a blue skull or blue bag next to your own icons, and their tooltip says who needs them and for what ("Party: Tom  Bloodscalp Ears"). Works with or without QuestLite on their end, from QuestieDB's objective mobs (about 76 KB more in the QuestLite_Text folder). Follows the quest mob icon setting
- **What's New page:** opens by itself the first time you open the window after an update, or any time from "What's new" next to the version number, or /ql new
- **New login line:** version, how many quests you have and how many are ready to turn in, and how to open the window. The first login after an update says what's new instead (/ql new for the full list). Can be turned off in Settings
- **Kill XP on mob tooltips:** what a kill is worth, the rested amount, and how many kills to your next level (Classic formula: elites double, grey mobs none). /ql xp turns it off
- **Quests near me:** a button in Where to Level lists the quests you can pick up within 500 yards, nearest first, with the distance on each
- **Learns quests it doesn't know:** accept a quest that isn't in QuestLite's data and it saves the quest, its giver and where, then adds it like any other quest (giver pins, zone pages). QuestLite users share these with each other automatically (party, guild and a hidden channel; quiet in fights and instances; checked and rate limited), so Forever's gaps fill in as people play. /ql learned shows the counts, /ql missing copies them for the addon's data, /ql share turns it off
- **OpenMap:** in its stitched view, the quest areas of the zones around the one you're looking at are drawn too, and pins drawn during a fight get lifted over the map art once it ends
- The item tooltip from a quest link's reward icons opens beside the quest instead of on top of it
- Scroll bars only show when there's something to scroll
- The What's New page lists everything new since 1.6.5, grouped, and hides the tab behind it while open


## 1.6.6

- Party sync no longer gets cut off by the game's addon message limit: messages are paced, several quests' progress share one message, and anything the game holds back is sent again a moment later
- QuestLite no longer counts your own party sync messages as coming from a party member
- Everyone in the party needs 1.6.6 for party sync

## 1.6.5

- Party quests: hold Shift while hovering a party member's quest pin to see their objective progress (both of you need 1.6.5)
- Party announcements: finishing the last objective of a quest now posts just one line, "complete!", instead of both "done" and "complete!"

## 1.6.4

- Fixed quest item buttons next to the tracker not using the item when clicked

## 1.6.3

- Fixed quest areas disappearing on OpenMap's stitched map at mid zoom, when it shows the whole continent: each zone's areas now draw in that zone's spot on the continent

## 1.6.2

- Quest link tooltips show where you stand with that quest: You have completed this quest (green), In your quest log (blue), Available to pick up (yellow), Available but low level (grey), or Not available with the reason, like: requires "Raising Spirits" first (red)

## 1.6.1

- Quest links from Questie users, like "[[11] Making Repairs (91316)]", now show as normal clickable quest links in chat, colored by difficulty
- Fixed Blizzard's quest tracker popping back up after zoning, loading screens and layout changes

## 1.6.0

- Party members' quests on your map: objectives for quests they have and you don't show as smaller pins with that player's class icon, on the world map and minimap (they need QuestLite too)
- OpenMap: class trainers, bankers, innkeepers, vendors, mailboxes and more on OpenMap's world map without Questie installed (the new QuestLite_Townsfolk folder, loaded only when OpenMap is installed)
- QuestLite's map switches (objectives, areas, quest givers, turn-ins, party quests) and OpenMap's townsfolk kinds in Blizzard's map filter menu (the spyglass button)
- Steadier map: pins and quest givers now update only what changed instead of redrawing everything, and shaded areas no longer redraw while you pan the map
- OpenMap's townsfolk and the minimap's tracking now stay in step both ways: turning Bankers (or innkeepers, mailboxes, repair, auctioneers, stable masters, class or profession trainers) on or off in one turns it on or off in the other
- `/ql debug` now shows your QuestLite version, party sync status (quests sent and received from each party member) and OpenMap townsfolk status

## 1.5.8 (first public release)


First release for WoW: Forever (interface 16001).

- Zone-grouped quest tracker in Forever's stock style: difficulty-colored zone headers, ready-to-turn-in quests on top with a green check, party member counts, full quest tooltips
- Quest tracker controls: click to open in the quest log and map, right-click menus for quests (untrack, focus, area, share, abandon) and zones (collapse, untrack all, abandon all)
- Soft, rounded backgrounds (Blizzard's own tracker panel art) behind the tracker and zone headers, both adjustable
- Zones sorted nearest first (or by level or name), with class quests and then your current zone always on top, and profession quests always at the bottom
- Quest item buttons beside the tracker (combat-safe), Shift-right-click to share a quest
- Quest log capacity counter, failed quest and required gold lines, too-high quests sorted last
- Adjustable tracker: text sizes, background opacity, width and height, sorting, Ctrl-drag to move, mouse wheel scrolling
- Objective markers on the world map and minimap, with icons by objective type and difficulty-colored levels (42+ for elite)
- Objective areas on the world map for every active quest, and on the minimap for your focused quest
- Auto-focus on the nearest quest
- Quest givers on the world map for every zone (bundled quest-start table from QuestieDB, filtered to what your character can take) and quest mob icons (kill / loot) on nameplates; switched off automatically when OneForAll is found (can be turned back on)
- Licensed GPL-3.0
- Hold Shift while hovering a quest giver to see the quest's objectives before you pick it up (text loads on first use from the small QuestLite_Text folder)
- Hover a quest's shaded area on the map to see its tooltip
- Turn-in "?": one easy-to-spot marker per turn-in hub when zoomed out (with a count), switching to Blizzard-style "?" over each turn-in NPC as you zoom in; Blizzard-style "?" on the minimap; hover shows who to turn in to
- Quest giver NPC tooltips list the quests they offer you right now; hold Shift for each quest's objectives
- `/ql why <quest name or ID>` explains why a quest giver is or isn't shown
- Turn-in markers (?) on the map; option to show Blizzard's own quest markers instead of hiding them
- OpenMap support: markers and areas on the seamless map, switches in OpenMap's menu, quests on its dungeon map
- Quest progress on mob and item tooltips (bags, loot, links), quest complete alert, optional party announcements
- Optional auto accept and turn-in (Shift to skip)
