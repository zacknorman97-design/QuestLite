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

---------------------------------------------------------------------------
-- Keep OpenMap's townsfolk and the minimap's tracking in step, both ways:
-- turning Bankers on in either place turns it on in the other. Only kinds the
-- minimap can track are linked (not vendors, rares or spirit healers).
---------------------------------------------------------------------------
local LINKS = { -- OpenMap kind -> minimap tracking filter
    banker = "Banker", innkeeper = "Innkeeper", mailbox = "Mailbox", repair = "Repair",
    auctioneer = "Auctioneer", stable = "Stablemaster",
    classTrainer = "TrainerClass", profTrainer = "TrainerProfession",
}

local function TrackingIndexes()
    local out = {}
    local F = Enum and Enum.MinimapTrackingFilter
    if not (F and C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingFilter) then return out end
    local byFilter = {}
    for kind, name in pairs(LINKS) do if F[name] then byFilter[F[name]] = kind end end
    for i = 1, C_Minimap.GetNumTrackingTypes() or 0 do
        local ok, f = pcall(C_Minimap.GetTrackingFilter, i)
        local id = ok and type(f) == "table" and f.filterID
        if id and byFilter[id] then out[byFilter[id]] = i end
    end
    return out
end

local function MinimapOn(index)
    local info = C_Minimap.GetTrackingInfo and C_Minimap.GetTrackingInfo(index)
    return type(info) == "table" and info.active and true or false
end

local lastMap, lastMini = {}, {}
local syncing = false

-- Remember where both sides stand (no changes).
local function Snapshot(mod, idx)
    for kind, index in pairs(idx) do
        lastMap[kind] = mod.db.townsfolk[kind] and true or false
        lastMini[kind] = MinimapOn(index)
    end
end

-- OpenMap changed -> follow on the minimap.
local function MapChanged(mod)
    if syncing then return end
    local idx = TrackingIndexes()
    syncing = true
    for kind, index in pairs(idx) do
        local on = mod.db.townsfolk[kind] and true or false
        if on ~= lastMap[kind] then
            lastMap[kind] = on
            if MinimapOn(index) ~= on then pcall(C_Minimap.SetTracking, index, on) end
            lastMini[kind] = on
        end
    end
    syncing = false
end

-- Minimap changed -> follow on OpenMap.
local function MinimapChanged(mod)
    if syncing then return end
    local idx = TrackingIndexes()
    local changed = false
    for kind, index in pairs(idx) do
        local on = MinimapOn(index)
        if on ~= lastMini[kind] then
            lastMini[kind] = on
            if (mod.db.townsfolk[kind] and true or false) ~= on then
                mod.db.townsfolk[kind] = on
                changed = true
            end
            lastMap[kind] = on
        end
    end
    if changed then
        syncing = true
        pcall(mod.RefreshTownsfolk, mod)
        syncing = false
        if mod.RefreshPanel then pcall(mod.RefreshPanel, mod) end
    end
end

local linker = CreateFrame("Frame")
linker:RegisterEvent("PLAYER_LOGIN")
linker:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        -- give OpenMap a moment to finish starting up
        C_Timer.After(2, function()
            local mod = OpenMapTownsfolk()
            if not mod or not C_Minimap or not C_Minimap.SetTracking then return end
            Snapshot(mod, TrackingIndexes())
            -- every townsfolk switch in OpenMap (its menu or ours) ends in RefreshTownsfolk
            hooksecurefunc(mod, "RefreshTownsfolk", function(m) ns.Safe("townsfolk link", MapChanged, m) end)
            self:RegisterEvent("MINIMAP_UPDATE_TRACKING")
            self.mod = mod
            ns.townsfolkLinked = true
        end)
    elseif event == "MINIMAP_UPDATE_TRACKING" and self.mod then
        ns.Safe("townsfolk link", MinimapChanged, self.mod)
    end
end)
