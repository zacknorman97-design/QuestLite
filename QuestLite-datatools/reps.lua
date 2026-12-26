-- Reputation rewards ("Reputation" tab): for each quest QuestLite knows a
-- giver for, the factions it raises and by how much. Appended to the
-- load-on-demand QuestLite_Text data.
local R = RESULT
local QK = R.questKeys
local info = GEN and GEN.info or {}
local SKIP = { [67] = true, [469] = true } -- "Horde" / "Alliance" team headers

local ids = {}
for qid, q in pairs(R.quests) do
    if type(q) == "table" and info[qid] then
        local rr = q[QK.reputationReward]
        if type(rr) == "table" and #rr > 0 then ids[#ids + 1] = qid end
    end
end
table.sort(ids)
local t, n = { "-- QuestLiteRep[questID] = { factionID, amount, factionID, amount, ... }", "QuestLiteRep = {" }, 0
for _, qid in ipairs(ids) do
    local parts = {}
    for _, e in ipairs(R.quests[qid][QK.reputationReward]) do
        if e[1] and not SKIP[e[1]] and e[2] and e[2] ~= 0 then
            parts[#parts + 1] = ("%d,%d"):format(math.floor(e[1] + 0.5), math.floor(e[2] + 0.5))
        end
    end
    if #parts > 0 then
        t[#t + 1] = ("[%d]={%s},"):format(qid, table.concat(parts, ","))
        n = n + 1
    end
end
t[#t + 1] = "}"
-- Repeatable turn-ins: the items each one takes, so the window can count your bags.
local items, ni = { "-- QuestLiteRepItems[questID] = { itemID, count, ... } (repeatable reputation turn-ins)", "QuestLiteRepItems = {" }, 0
for _, qid in ipairs(ids) do
    local q = R.quests[qid]
    local special = q[QK.specialFlags] or 0
    local o = q[QK.objectives]
    if (special & 1) == 1 and type(o) == "table" and o[3] then
        local parts = {}
        for _, e in ipairs(o[3]) do
            local id = type(e) == "table" and e[1] or e
            local count = 0
            -- QuestieDB keeps counts in the objective text ("10 Minion's Scourgestones")
            local text = q[QK.objectivesText] and q[QK.objectivesText][1] or ""
            local item = R.items and R.items[id]
            local name = item and item[R.itemKeys.name]
            if name then
                local n = text:match("(%d+)%s+" .. name:sub(1, 8):gsub("%p", "%%%0"))
                count = tonumber(n) or 0 -- 0: not known
            end
            parts[#parts + 1] = ("%d,%d"):format(id, count)
        end
        if #parts > 0 then items[#items + 1] = ("[%d]={%s},"):format(qid, table.concat(parts, ",")); ni = ni + 1 end
    end
end
items[#items + 1] = "}"
t[#t + 1] = table.concat(items, "\n")
local text = table.concat(t, "\n") .. "\n"
OUTPUT_TEXT = OUTPUT_TEXT .. text
print(("reputation: %d quests, %d repeatable turn-ins, %d bytes"):format(n, ni, #text))
