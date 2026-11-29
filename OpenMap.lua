-- OpenMap integration (only runs when OpenMap is loaded).
--   A. QuestLite switches inside OpenMap's menu (OM.RegisterMenuToggle)
--   C. Your quests for a dungeon on OpenMap's dungeon map (OM.RegisterDungeonSection)
-- Quest pins (B) need nothing here: HereBeDragons pins show on OpenMap automatically.
-- API reference: https://github.com/openmap-world/openmap/blob/main/docs/api.md

local ADDON, ns = ...
local MAX_LINES = 40 -- OpenMap's limit per section

---------------------------------------------------------------------------
-- C. Dungeon map section
---------------------------------------------------------------------------
local function Lower(s) return type(s) == "string" and s:lower() or nil end

local function BossName(b)
    if type(b) == "string" then return b end
    if type(b) == "table" then return b.name end
end

local function QuestMatches(q, dungeonNames, bossNames)
    local header = Lower(q.header)
    if header and dungeonNames[header] then return true end
    for _, o in ipairs(q.objectives) do
        local text = Lower(o.text)
        if text then
            for boss in pairs(bossNames) do
                if text:find(boss, 1, true) then return true end
            end
        end
    end
    return false
end

local function DungeonSection(info)
    if not ns.db or not ns.db.dungeon or type(info) ~= "table" then return nil end

    local dungeonNames, bossNames = {}, {}
    for _, inst in ipairs(info.instances or {}) do
        local name = Lower(inst.name)
        if name then dungeonNames[name] = true end
        for _, b in ipairs(inst.bosses or {}) do
            local boss = Lower(BossName(b))
            if boss and #boss > 3 then bossNames[boss] = true end
        end
    end

    local lines = {}
    for _, q in ipairs(ns.quests) do
        if #lines >= MAX_LINES then break end
        if QuestMatches(q, dungeonNames, bossNames) then
            local color = q.complete and "|cff66ff66" or "|cffffd100"
            lines[#lines + 1] = color .. q.tag .. q.title .. "|r"
            for _, o in ipairs(q.objectives) do
                if #lines >= MAX_LINES then break end
                if o.text then
                    local oc = o.finished and "|cff808080" or "|cffffffff"
                    lines[#lines + 1] = "   " .. oc .. o.text .. "|r"
                end
            end
        end
    end

    if #lines == 0 then return nil end
    return "Your quests (QuestLite)", lines
end

---------------------------------------------------------------------------
-- Setup
---------------------------------------------------------------------------
local done = false

local function Setup()
    local OM = OpenMapAPI
    if done or not OM or OM.major ~= 1 then return end
    done = true
    ns.openMapActive = true

    -- A. Menu switches
    if OM.RegisterMenuToggle then
        for _, opt in ipairs(ns.OPTIONS) do
            OM.RegisterMenuToggle(ADDON, {
                id = "QuestLite_" .. opt.key,
                label = ns.OptionLabel and ns.OptionLabel(opt) or opt.label,
                tab = "show",
                section = "QuestLite",
                get = function() return ns.db[opt.key] and true or false end,
                set = function(on) ns.SetOption(opt.key, on and true or false) end,
            })
        end
    end

    -- C. Dungeon map section
    if OM.RegisterDungeonSection then
        OM.RegisterDungeonSection(ADDON, DungeonSection)
    end
end

-- Runs when our SavedVariables load (OpenMap loads first thanks to OptionalDeps)
-- and again if OpenMap happens to load later.
ns.onLoaded[#ns.onLoaded + 1] = function(name)
    if name == ADDON or name == "OpenMap" then Setup() end
end

---------------------------------------------------------------------------
-- D. Townsfolk for OpenMap (class trainers, bankers, innkeepers, vendors,
-- mailboxes, spirit healers, rares). OpenMap reads these from Questie's
-- database; without Questie it has none. QuestLite hands it a small table
-- (the QuestLite_Townsfolk folder, loaded only when OpenMap is installed and
-- Questie isn't) through OpenMap's own provider hook.
---------------------------------------------------------------------------
local TF_FLAGS = { VENDOR = 4, TRAINER = 16, INNKEEPER = 128, BANKER = 256, AUCTIONEER = 4096, STABLEMASTER = 8192, REPAIR = 16384 }
local TF_FIELDS = { name = 1, subName = 2, minLevel = 3, maxLevel = 4, rank = 5, npcFlags = 6, friendlyToFaction = 7, spawns = 8 }

local function IsLoaded(name)
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    return f and f(name)
end

local function RegisterTownsfolk()
    local OM = OpenMapAPI
    if not (OM and type(OM.RegisterTownsfolkProvider) == "function") then return end
    if IsLoaded("Questie") or _G.QuestieLoader then ns.townsfolk = "Questie's (installed)"; return end
    if QuestLiteDB and QuestLiteDB.townsfolk == false then ns.townsfolk = "off"; return end
    if not QuestLiteTownsfolk then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        local ok, loaded, reason = pcall(load, "QuestLite_Townsfolk")
        if not (ok and (loaded or QuestLiteTownsfolk)) then
            ns.townsfolk = "|cffff4444QuestLite_Townsfolk didn't load (" .. tostring(ok and reason or loaded) .. ")|r"
            return
        end
    end
    local T = QuestLiteTownsfolk
    if not T then return end

    local cache = {}
    local function Spawns(key, str)
        local c = cache[key]
        if c then return c end
        c = {}
        for area, pts in str:gmatch("(%d+):([^|]+)") do
            local list = {}
            for x, y in pts:gmatch("([%d%.]+),([%d%.]+)") do list[#list + 1] = { tonumber(x), tonumber(y) } end
            c[tonumber(area)] = list
        end
        cache[key] = c
        return c
    end

    local pointers = {}
    for id in pairs(T.npcs) do pointers[id] = true end
    local db = {
        NPCPointers = pointers,
        npcFlags = TF_FLAGS,
        QueryNPCSingle = function(id, field)
            local n = T.npcs[id]
            local i = n and TF_FIELDS[field]
            if not i then return end
            if i == 8 then return Spawns("n" .. id, n[8]) end
            return n[i]
        end,
        QueryObjectSingle = function(id, field)
            local s = field == "spawns" and T.objects[id]
            return s and Spawns("o" .. id, s) or nil
        end,
    }
    local zones = { GetUiMapIdByAreaId = function(_, area) return T.zones[area] end }
    local ok, err = pcall(OM.RegisterTownsfolkProvider, ADDON, {
        db = db, zones = zones,
        mailboxes = function() return T.mailboxes end,
    })
    local count = 0
    for _ in pairs(pointers) do count = count + 1 end
    ns.townsfolk = ok and ("QuestLite's (" .. count .. " NPCs)") or ("|cffff4444failed: " .. tostring(err) .. "|r")
end

-- OpenMap loads before QuestLite (optional dependency). Hand the data over as
-- soon as QuestLite's saved settings are in (ADDON_LOADED), which is still
-- before OpenMap first builds its map at login.
local tfFrame = CreateFrame("Frame")
tfFrame:RegisterEvent("ADDON_LOADED")
tfFrame:SetScript("OnEvent", function(self, _, name)
    if name ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    ns.Safe("OpenMap townsfolk", RegisterTownsfolk)
end)
