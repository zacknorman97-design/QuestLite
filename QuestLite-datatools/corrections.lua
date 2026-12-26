-- QuestLite's own corrections, for quests whose start QuestieDB doesn't have
-- yet. Checked against warcraft.wiki.gg, Icy Veins and Warcraft Tavern
-- (Dec 2026). Each entry: giver (as shown in game), inside (picked up inside
-- the dungeon), faction ("A", "H" or nil for both), source (for the record).
-- When QuestieDB adds a start for one of these, its data wins; delete the entry.
QL_CORRECTIONS = {
    dungeonStarts = {
        [95250] = { giver = "Captain Truman", inside = true, faction = "A",
            source = "warcraft.wiki.gg/wiki/Abominable_Creatures" },                 -- Ruins of Lordaeron
        [82062] = { giver = "Rugged Traveler", inside = true,
            source = "icy-veins.com: hidden ledge under the bridge east of the Ring of Law" }, -- Blackrock Depths
        [92067] = { giver = "Flesh-Eating Lasher", inside = true,
            source = "warcrafttavern.com: by the pond between Bloodmane and the Behemoth" },  -- Blackmaw Hold
        [95790] = { giver = "Torn Field Journal (by the entrance)", inside = true, faction = "A",
            source = "warcrafttavern.com / icy-veins.com" },                          -- The Shaper's Terrace
        [98685] = { giver = "Lorekeeper Lydros", inside = true,
            source = "warcraft.wiki.gg/wiki/Libram_of_Binding_(quest)" },              -- Dire Maul
    },
}
