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
