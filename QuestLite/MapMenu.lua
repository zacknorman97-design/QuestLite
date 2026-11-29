-- QuestLite's map switches in Blizzard's map filter menu (the spyglass button
-- at the top right of the world map), plus OpenMap's townsfolk when OpenMap
-- is installed.

local ADDON, ns = ...
if not (Menu and Menu.ModifyMenu) then return end

local SWITCHES = {
    { key = "pins",        label = "Quest objectives" },
    { key = "areas",       label = "Quest areas" },
    { key = "questGivers", label = "Quest givers (!)" },
    { key = "turnInPins",  label = "Quest turn-ins (?)" },
    { key = "partyQuests", label = "Party members' quests" },
}

local function OptionOn(key) return ns.db and ns.db[key] and true or false end
local function ToggleOption(key) ns.SetOption(key, not OptionOn(key)) end

-- OpenMap's townsfolk switches. OpenMap has no public call for these, so this
-- reads its settings directly and skips the section if anything looks different.
local function OpenMapTownsfolk()
    local OM = _G.OpenMap
    if not (OM and type(OM.GetModule) == "function") then return end
    local ok, mod = pcall(OM.GetModule, OM, "worldmap")
    if not (ok and type(mod) == "table" and type(mod.TOWNSFOLK) == "table" and type(mod.db) == "table"
        and type(mod.db.townsfolk) == "table" and type(mod.RefreshTownsfolk) == "function") then return end
    if type(mod.HasTownsfolk) == "function" and not mod.HasTownsfolk() then return end
    return mod
end

Menu.ModifyMenu("MENU_WORLD_MAP_TRACKING", function(_, root)
    ns.Safe("map filter menu", function()
        root:CreateDivider()
        root:CreateTitle("QuestLite")
        for _, s in ipairs(SWITCHES) do
            root:CreateCheckbox(s.label, function() return OptionOn(s.key) end, function() ToggleOption(s.key) end)
        end

        local mod = OpenMapTownsfolk()
        if mod then
            local sub = root:CreateButton("Townsfolk (OpenMap)")
            for _, k in ipairs(mod.TOWNSFOLK) do
                if type(k.key) == "string" and k.name then
                    sub:CreateCheckbox(k.name,
                        function() return mod.db.townsfolk[k.key] and true or false end,
                        function()
                            mod.db.townsfolk[k.key] = not mod.db.townsfolk[k.key]
                            pcall(mod.RefreshTownsfolk, mod)
                        end)
                end
            end
        end
    end)
end)
