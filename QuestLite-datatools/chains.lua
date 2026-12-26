-- Quest chains for QuestLite tooltips ("Part 2 of 4", next quest), appended to
-- the load-on-demand QuestLite_Text data. Uses nextQuestInChain links.
local R = RESULT
local QK = R.questKeys
local nextOf, hasPrev = {}, {}
for qid, q in pairs(R.quests) do
    if type(q) == "table" and q[QK.name] and not R.blacklist[qid] then
        local n = q[QK.nextQuestInChain]
        local nq = n and n ~= 0 and R.quests[n]
        if type(nq) == "table" and nq[QK.name] and not R.blacklist[n] and n ~= qid then
            nextOf[qid] = n
            hasPrev[n] = true
        end
    end
end
local chains, chainOf = {}, {}
local starts = {}
for qid in pairs(nextOf) do if not hasPrev[qid] then starts[#starts + 1] = qid end end
table.sort(starts)
for _, s in ipairs(starts) do
    local list, seen, cur = {}, {}, s
    while cur and not seen[cur] and #list < 20 do
        seen[cur] = true
        list[#list + 1] = cur
        cur = nextOf[cur]
    end
    if #list >= 2 then
        local parts = {}
        for _, id in ipairs(list) do
            parts[#parts + 1] = id .. ":" .. tostring(R.quests[id][QK.name]):gsub("[|:]", " ")
        end
        chains[#chains + 1] = table.concat(parts, "|")
        for _, id in ipairs(list) do if not chainOf[id] then chainOf[id] = #chains end end
    end
end
local t = {}
t[#t + 1] = "-- chains[i] = \"questID:name|questID:name|...\" in order; chainOf[questID] = i"
t[#t + 1] = "QuestLiteChains = { chains = {"
for _, c in ipairs(chains) do t[#t + 1] = ("%q,"):format(c) end
t[#t + 1] = "}, chainOf = {"
local ids = {}
for id in pairs(chainOf) do ids[#ids + 1] = id end
table.sort(ids)
local line = {}
for _, id in ipairs(ids) do
    line[#line + 1] = ("[%d]=%d,"):format(id, chainOf[id])
    if #line >= 12 then t[#t + 1] = table.concat(line); line = {} end
end
if #line > 0 then t[#t + 1] = table.concat(line) end
t[#t + 1] = "} }"
OUTPUT_TEXT = OUTPUT_TEXT .. table.concat(t, "\n") .. "\n"
print(("chains: %d chains covering %d quests"):format(#chains, #ids))

-- Item rewards per quest (from QuestieDB's item data: which quests reward each
-- item). Shown only in the QuestLite window. "itemID:name|itemID:name"
do
    local IK = R.itemKeys
    local rewards = {}
    if R.items and IK then
        for iid, it in pairs(R.items) do
            local qr = it[IK.questRewards]
            if type(qr) == "table" and type(it[IK.name]) == "string" then
                for _, qid in ipairs(qr) do
                    if R.quests[qid] and not R.blacklist[qid] then
                        rewards[qid] = rewards[qid] or {}
                        table.insert(rewards[qid], { iid, (it[IK.name]:gsub("[|:]", " ")) })
                    end
                end
            end
        end
    end
    local ids = {}
    for id in pairs(rewards) do ids[#ids + 1] = id end
    table.sort(ids)
    local t = { "-- rewards[questID] = \"itemID:name|itemID:name\" (items only)", "QuestLiteRewards = {" }
    for _, id in ipairs(ids) do
        table.sort(rewards[id], function(a, b) return a[1] < b[1] end)
        local parts = {}
        for _, r in ipairs(rewards[id]) do parts[#parts + 1] = r[1] .. ":" .. r[2] end
        t[#t + 1] = ("[%d]=%q,"):format(id, table.concat(parts, "|"))
    end
    t[#t + 1] = "}"
    local text = table.concat(t, "\n") .. "\n"
    OUTPUT_TEXT = OUTPUT_TEXT .. text
    print(("rewards: %d quests with item rewards, %d bytes"):format(#ids, #text))
end

-- Quest giver NPC names (for the window's zone pages): npcIDs that start quests QuestLite shows.
do
    local NK = R.npcKeys
    local names, n = {}, 0
    for qid, q in pairs(R.quests) do
        if type(q) == "table" then
            local sb = STARTED_BY and STARTED_BY(qid, q) or q[QK.startedBy]
            for _, nid in ipairs(sb and sb[1] or {}) do
                local npc = R.npcs[nid]
                if npc and not names[nid] and type(npc[NK.name]) == "string" then names[nid] = npc[NK.name]; n = n + 1 end
            end
        end
    end
    local ids = {}
    for id in pairs(names) do ids[#ids + 1] = id end
    table.sort(ids)
    local t = { "QuestLiteNPCNames = {" }
    local line = {}
    for _, id in ipairs(ids) do
        line[#line + 1] = ("[%d]=%q,"):format(id, names[id])
        if #line >= 6 then t[#t + 1] = table.concat(line); line = {} end
    end
    if #line > 0 then t[#t + 1] = table.concat(line) end
    t[#t + 1] = "}"
    local text = table.concat(t, "\n") .. "\n"
    OUTPUT_TEXT = OUTPUT_TEXT .. text
    print(("giver names: %d NPCs, %d bytes"):format(n, #text))
end
