# QuestLite changelog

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
