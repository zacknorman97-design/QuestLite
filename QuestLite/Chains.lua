-- Quest chains in tooltips: "Part 2 of 4" and the next quest's name.
-- The chain data lives in the load-on-demand QuestLite_Text folder (generated
-- from QuestieDB's quest links) and loads the first time a tooltip needs it.

local ADDON, ns = ...

local tried
local function Data()
    if QuestLiteChains then return QuestLiteChains end
    if tried then return end
    tried = true
    local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
    if load then pcall(load, "QuestLite_Text") end
    return QuestLiteChains
end

local parsed = {} -- chain index -> { ids = {...}, names = {...} }
local function Chain(i)
    local c = parsed[i]
    if c then return c end
    local D = Data()
    local str = D and D.chains[i]
    if not str then return end
    c = { ids = {}, names = {} }
    for idText, name in str:gmatch("(%d+):([^|]*)") do
        local id = tonumber(idText)
        c.ids[#c.ids + 1] = id
        -- the chain data drops ":" from names ("KILL ON SIGHT  Dark Iron
        -- Dwarves"): the quest's own name when QuestLite has it
        local q = ns.StartsData and ns.StartsData.Quests[id]
        c.names[#c.names + 1] = (q and q[1]) or name:gsub("  ", ": ")
    end
    parsed[i] = c
    return c
end

-- returns position, total, nextQuestID, nextName (nil if not part of a chain)
function ns.ChainInfo(questID)
    local D = Data()
    local i = D and D.chainOf[questID]
    local c = i and Chain(i)
    if not c then return end
    for pos, id in ipairs(c.ids) do
        if id == questID then
            return pos, #c.ids, c.ids[pos + 1], c.names[pos + 1]
        end
    end
end

function ns.AddChainLines(tt, questID)
    if not (ns.db and ns.db.chainInfo) or type(questID) ~= "number" then return end
    local ok, pos, total, nextID, nextName = pcall(ns.ChainInfo, questID)
    if not ok or not pos then return end
    local line = ("Part %d of %d"):format(pos, total)
    if nextID then
        local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(nextID)
        if not title or title == "" or (ns.IsSecret and ns.IsSecret(title)) then title = nextName end
        line = line .. ", next: " .. title
    else
        line = line .. " (last part)"
    end
    tt:AddLine(line, 0.55, 0.78, 1, true)
end

-- Chain index for a quest, and the chain's quests in order.
function ns.ChainIndex(questID)
    local D = Data()
    return D and D.chainOf[questID]
end

function ns.ChainQuests(i)
    local c = i and Chain(i)
    if c then return c.ids, c.names end
end

-- Chains that end in an attunement (checked against every quest in the chain).
local ATTUNE = {
    [4743] = "Upper Blackrock Spire", [7848] = "Molten Core", [7761] = "Blackwing Lair",
    [6502] = "Onyxia's Lair", [6602] = "Onyxia's Lair",
    [5505] = "Scholomance", [5511] = "Scholomance",
    [9121] = "Naxxramas", [9122] = "Naxxramas", [9123] = "Naxxramas",
}
function ns.ChainAttunement(i)
    local ids = ns.ChainQuests(i)
    for _, id in ipairs(ids or {}) do if ATTUNE[id] then return ATTUNE[id] end end
end
function ns.QuestAttunement(questID) return ATTUNE[questID] end

-- Dungeons a chain leads into (any of its quests is a dungeon quest).
function ns.ChainDungeons(i)
    local out, seen = {}, {}
    local ids = ns.ChainQuests(i)
    for _, id in ipairs(ids or {}) do
        local d = ns.DungeonForQuest and ns.DungeonForQuest(id)
        if d and not seen[d] then seen[d] = true; out[#out + 1] = d end
    end
    return out
end

-- A quest's name from the chain data (for quests QuestLite knows only as part of a chain).
function ns.ChainName(questID)
    local ids, names = ns.ChainQuests(ns.ChainIndex(questID))
    for pos, id in ipairs(ids or {}) do if id == questID then return names[pos] end end
end

-- Item rewards for a quest (window only, not tooltips): { {id = itemID, name = "...", color = "ffxxxxxx"}, ... }
local rewardCache = {}
function ns.QuestRewards(questID)
    if rewardCache[questID] ~= nil then return rewardCache[questID] or nil end
    Data() -- loads QuestLite_Text, which carries QuestLiteRewards
    local str = QuestLiteRewards and QuestLiteRewards[questID]
    if not str then rewardCache[questID] = false; return end
    local out = {}
    for id, name in str:gmatch("(%d+):([^|]+)") do out[#out + 1] = { id = tonumber(id), name = name } end
    rewardCache[questID] = out
    return out
end

-- "Rewards: Item, Item" in item quality colors (quality known once the game has seen the item)
function ns.RewardText(questID, maxItems)
    local list = ns.QuestRewards(questID)
    if not list or #list == 0 then return end
    local parts = {}
    for i, r in ipairs(list) do
        if maxItems and i > maxItems then parts[#parts + 1] = ("+%d more"):format(#list - maxItems); break end
        local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(r.id)
        local hex = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] and ITEM_QUALITY_COLORS[q].hex
        parts[#parts + 1] = (hex or "|cffffffff") .. r.name .. "|r"
    end
    return table.concat(parts, ", ")
end
