-- Runs inside the sandbox (see sandbox.lua). FILES[name] holds file texts read
-- by the Python driver; nothing here touches the filesystem.

local QDB = "qdb/"
local function file(path) return assert(FILES[path], "missing " .. path) end

---------------------------------------------------------------------------
-- Enums (zone IDs, race/class keys, flags...)
---------------------------------------------------------------------------
local Lib = { Enum = {}, Meta = {} }
local enumEnv = NewEnv({})
for _, f in ipairs({ "constants", "expansions", "zones", "quests", "factions", "professions", "npcs", "items", "icons", "phases", "waypoints" }) do
    local ok, err = pcall(RunIn, enumEnv, file(QDB .. "src/corrections/enum/" .. f .. ".lua"), f, nil, Lib)
    if not ok then print("enum " .. f .. " skipped: " .. tostring(err)) end
end
local E = Lib.Enum
local forever = (E.byExpansion and E.byExpansion.Forever) or {}
local classic = (E.byExpansion and E.byExpansion.Classic) or {}

---------------------------------------------------------------------------
-- Module stubs for QuestieLoader
---------------------------------------------------------------------------
local modules = {}
local function autoTables() return setmetatable({}, { __index = function(t, k) local v = {}; rawset(t, k, v); return v end }) end

local function withOps(keys)
    -- name -> index, plus correction aliases name_add (index+1000) / name_remove (index-1000)
    return setmetatable({}, { __index = function(_, k)
        if type(k) ~= "string" then return nil end
        local base, op = k:match("^(.-)_(add)$")
        if not base then base, op = k:match("^(.-)_(remove)$") end
        if base and keys[base] then return op == "add" and keys[base] + 1000 or keys[base] - 1000 end
        return keys[k]
    end })
end

local QuestieDB = {
    raceKeys = forever.raceKeys or classic.raceKeys,
    classKeys = forever.classKeys or classic.classKeys,
    npcFlags = forever.npcFlags or classic.npcFlags,
    sortKeys = E.sortKeys, specialFlags = E.specialFlags, questFlags = E.questFlags,
    itemClasses = E.itemClasses,
    factionIDs = E.factionIDs, npcRanks = E.npcRanks, waypointPresets = E.waypointPresets,
}
for k, v in pairs(QuestieDB) do if v == nil then QuestieDB[k] = Permissive_("QuestieDB." .. k) end end
modules.QuestieDB = QuestieDB
modules.ZoneDB = { zoneIDs = E.zoneIDs, private = {} }
modules.QuestieProfessions = {
    professionKeys = E.professionKeys or Permissive_("professionKeys"),
    specializationKeys = E.specializationKeys or Permissive_("specializationKeys"),
    rankNames = E.rankNames or Permissive_("rankNames"),
}
modules.QuestieCorrections = autoTables()

local QuestieLoader = {
    CreateModule = function(_, name) modules[name] = modules[name] or {}; return modules[name] end,
    ImportModule = function(_, name) modules[name] = modules[name] or Permissive_(name); return modules[name] end,
}
local Questie = Permissive_("Questie")
rawset(Questie, "IsForever", true)
for _, k in ipairs({ "IsSoD", "IsTBC", "IsAnniversaryEra", "IsAnniversaryHardcore", "IsSoM", "IsMoP", "IsChinaRegion", "IsTitanReforged" }) do rawset(Questie, k, false) end
rawset(Questie, "Debug", function() end)

local env = NewEnv({ QuestieLoader = QuestieLoader, Questie = Questie })

---------------------------------------------------------------------------
-- Raw Forever data
---------------------------------------------------------------------------
local function LoadRaw(path, keysField, dataField)
    RunIn(env, file(QDB .. path), path)
    local keys = QuestieDB[keysField]
    QuestieDB[keysField] = withOps(keys)
    local data = RunIn(NewEnv({}), QuestieDB[dataField], dataField)
    return data, keys
end
local quests, questKeys = LoadRaw("data/Forever/foreverQuestDB.lua", "questKeys", "questData")
local npcs, npcKeys = LoadRaw("data/Forever/foreverNpcDB.lua", "npcKeys", "npcData")
local objects, objectKeys = LoadRaw("data/Forever/foreverObjectDB.lua", "objectKeys", "objectData")
local items, itemKeys = LoadRaw("data/Forever/foreverItemDB.lua", "itemKeys", "itemData")

---------------------------------------------------------------------------
-- Static corrections (QuestieDB order: inherited, delta base, Forever authored)
---------------------------------------------------------------------------
local function copy(v)
    if type(v) ~= "table" then return v end
    local o = {}
    for k, c in pairs(v) do o[k] = copy(c) end
    return o
end
local function equal(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not equal(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
local function isList(t)
    local n = 0
    for k in pairs(t) do if type(k) ~= "number" then return false end n = n + 1 end
    return n == #t
end
local function merge(dst, src, removing)
    if isList(src) and isList(dst) then
        if removing then
            for i = #dst, 1, -1 do
                for _, v in ipairs(src) do if equal(dst[i], v) then table.remove(dst, i) break end end
            end
        else
            for _, v in ipairs(src) do
                local found = false
                for _, d in ipairs(dst) do if equal(d, v) then found = true break end end
                if not found then dst[#dst + 1] = copy(v) end
            end
        end
        return dst
    end
    for k, v in pairs(src) do
        if type(v) == "table" and type(dst[k]) == "table" then
            merge(dst[k], v, removing)
        elseif not removing and dst[k] == nil then
            dst[k] = copy(v)
        end
    end
    return dst
end

local applied = 0
local function Apply(data, rows)
    for id, row in pairs(rows or {}) do
        if type(row) == "table" then
            local e = data[id]
            if not e then e = {}; data[id] = e end
            for k, v in pairs(row) do
                if type(k) == "number" and k >= 1000 then
                    local f = k - 1000
                    if type(e[f]) == "table" and type(v) == "table" then merge(e[f], v, false) else e[f] = copy(v) end
                elseif type(k) == "number" and k <= 0 then
                    local f = k + 1000
                    if type(e[f]) == "table" and type(v) == "table" then merge(e[f], v, true) end
                else
                    e[k] = v
                end
            end
            applied = applied + 1
        end
    end
end

local CORR = QDB .. "src/corrections/Forever/"
local order = {
    { "legacy/classicQuestFixes.lua", "QuestieQuestFixes", quests },
    { "legacy/classicNPCFixes.lua", "QuestieNPCFixes", npcs },
    { "legacy/classicObjectFixes.lua", "QuestieObjectFixes", objects },
    { "legacy/classicItemFixes.lua", "QuestieItemFixes", items },
    { "generated/foreverBaseNpc.lua", "ForeverBaseNpc", npcs },
    { "generated/foreverBaseObject.lua", "ForeverBaseObject", objects },
    { "generated/foreverBaseQuest.lua", "ForeverBaseQuest", quests },
    { "generated/foreverBaseItem.lua", "ForeverBaseItem", items },
    -- player-trace corrections (who starts and takes each quest, as seen in
    -- game): QuestieDB applies these after the base and before authored fixes
    { "traces/foreverQuestTraces.lua", "ForeverQuestTraces", quests },
    { "traces/foreverNpcTraces.lua", "ForeverNpcTraces", npcs },
    { "traces/foreverItemTraces.lua", "ForeverItemTraces", items },
    { "traces/foreverObjectTraces.lua", "ForeverObjectTraces", objects },
    { "traces/foreverQuestRelationTraces.lua", "ForeverQuestRelationTraces", quests },
    { "foreverQuestFixes.lua", "ForeverQuestFixes", quests },
    { "foreverNPCFixes.lua", "ForeverNpcFixes", npcs },
    { "foreverItemFixes.lua", "ForeverItemFixes", items },
    { "foreverObjectFixes.lua", "ForeverObjectFixes", objects },
}
for _, step in ipairs(order) do
    local ok, err = pcall(function()
        RunIn(env, file(CORR .. step[1]), step[1])
        local mod = modules[step[2]]
        Apply(step[3], mod:Load())
    end)
    print(("%-34s %s"):format(step[1], ok and "applied" or ("FAILED: " .. tostring(err))))
end
print("correction rows applied:", applied)

-- Faction-specific corrections (QuestieDB's LoadFactionFixes / LoadDynamic):
-- evaluated once as Horde and once as Alliance, kept aside, and turned into a
-- small per-faction override table by generate.lua. Class-specific bits pick
-- nothing (no class here).
FACTION_ROWS = { Horde = {}, Alliance = {} }
do
    local loaders = {
        { "QuestieQuestFixes", "LoadFactionFixes" },
        { "ForeverQuestFixes", "LoadDynamic" },
    }
    for faction, out in pairs(FACTION_ROWS) do
        rawset(env, "UnitFactionGroup", function() return faction end)
        rawset(env, "UnitClassBase", function() return nil end)
        local n = 0
        for _, l in ipairs(loaders) do
            local mod = modules[l[1]]
            local ok, rows = pcall(function() return mod[l[2]](mod) end)
            if ok and type(rows) == "table" then
                for qid, row in pairs(rows) do
                    if type(row) == "table" then
                        out[qid] = out[qid] or {}
                        table.insert(out[qid], row)
                        n = n + 1
                    end
                end
            else
                print(("faction fixes %s.%s (%s): FAILED %s"):format(l[1], l[2], faction, tostring(rows)))
            end
        end
        print(("faction fixes %s: %d rows"):format(faction, n))
    end
    rawset(env, "UnitFactionGroup", nil)
    rawset(env, "UnitClassBase", nil)
end
APPLY_ROWS = Apply
COPY = copy

-- Items that start quests (QuestieDB applies this list "no new entries, no
-- overwrites": it only fills an empty startQuest on items that exist).
do
    local filled = 0
    local ok, err = pcall(function()
        RunIn(env, file(CORR .. "legacy/itemStartFixes.lua"), "legacy/itemStartFixes.lua")
        for iid, row in pairs(modules.QuestieItemStartFixes:LoadAutomaticQuestStarts()) do
            local it = items[iid]
            if it and type(row) == "table" then
                for k, v in pairs(row) do
                    if it[k] == nil then it[k] = copy(v); filled = filled + 1 end
                end
            end
        end
    end)
    print("item quest starts:", ok and (filled .. " filled") or ("FAILED: " .. tostring(err)))
end

---------------------------------------------------------------------------
-- Questie's blacklist, as Questie's Forever build evaluates it
---------------------------------------------------------------------------
modules.Expansions = { Era = 1, Tbc = 2, Wotlk = 3, Cata = 4, MoP = 5, Current = 1 }
modules.ContentPhases = setmetatable({ activePhases = { TBC = 1, SoD = 1, Anniversary = 1, SoM = 1, MoP = 1 } },
    { __index = function() return function(_, t) return t end end })
local blacklist = {}
do
    local ok, err = pcall(function()
        RunIn(env, file("questie/Database/Corrections/QuestieQuestBlacklist.lua"), "QuestieQuestBlacklist.lua")
        for id, v in pairs(modules.QuestieQuestBlacklist:Load()) do
            if v then blacklist[id] = true end
        end
    end)
    local n = 0
    for _ in pairs(blacklist) do n = n + 1 end
    print("blacklist:", ok and (n .. " quests") or ("FAILED: " .. tostring(err)))
end

---------------------------------------------------------------------------
-- Zone areaId -> uiMapID
---------------------------------------------------------------------------
local ZoneDB = modules.ZoneDB
RunIn(env, file(QDB .. "support/Forever/Zones/areaIdToUiMapId.lua"), "areaIdToUiMapId.lua")
local areaToMap = RunIn(NewEnv({}), ZoneDB.private.areaIdToUiMapId, "areaIdToUiMapId")
for k, v in pairs(RunIn(NewEnv({}), ZoneDB.private.areaIdToUiMapIdOverride or "return {}", "override")) do areaToMap[k] = v end

RESULT = {
    quests = quests, npcs = npcs, objects = objects, items = items, blacklist = blacklist, areaToMap = areaToMap,
    questKeys = questKeys, npcKeys = npcKeys, objectKeys = objectKeys, itemKeys = itemKeys,
    raceMaskById = E.raceMaskById, classKeys = QuestieDB.classKeys,
}
