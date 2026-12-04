-- Builds QuestStarts.lua text from RESULT (inside the sandbox).
local R = RESULT
local QK, NK, OK = R.questKeys, R.npcKeys, R.objectKeys
local PLAYABLE = { 1, 2, 3, 4, 5, 6, 7, 8, 95, 96 } -- Forever playable race IDs
local CLASSES = { 1, 2, 3, 4, 5, 7, 8, 9, 11 }      -- Forever playable class IDs

local function bitset(mask, bit) return mask and mask > 0 and (mask // bit) % 2 == 1 end

local function RaceList(mask)
    if not mask or mask == 0 then return nil end
    local out, all = {}, true
    for _, id in ipairs(PLAYABLE) do
        local m = R.raceMaskById[id]
        if m and bitset(mask, m) then out[#out + 1] = id else all = false end
    end
    if all then return nil end
    return out
end

local function ClassList(mask)
    if not mask or mask == 0 then return nil end
    local out, all = {}, true
    for _, id in ipairs(CLASSES) do
        if bitset(mask, 2 ^ (id - 1) // 1) then out[#out + 1] = id else all = false end
    end
    if all then return nil end
    return out
end

local function round(v) return math.floor(v * 10 + 0.5) end -- 0..1000 (0.1% steps)

local starts, info, used = {}, {}, {}
local function AddSpot(qid, mapID, x, y)
    if not mapID or mapID == 0 or not x or x < 0 or y < 0 then return false end
    local list = starts[mapID] or {}
    starts[mapID] = list
    local rx, ry = round(x), round(y)
    for i = 1, #list, 3 do
        if list[i] == qid and math.abs(list[i + 1] - rx) < 15 and math.abs(list[i + 2] - ry) < 15 then return true end
    end
    list[#list + 1] = qid; list[#list + 1] = rx; list[#list + 1] = ry
    return true
end

local function Spawns(spawns, qid, cap)
    local placed = 0
    for area, coords in pairs(spawns or {}) do
        local mapID = R.areaToMap[area]
        for _, c in ipairs(coords) do
            if placed >= cap then return placed end
            if AddSpot(qid, mapID, c[1], c[2]) then placed = placed + 1 end
        end
    end
    return placed
end

local function list(t) if type(t) == "table" and #t > 0 then return t end end
local function concat(a, b)
    local out = {}
    for _, v in ipairs(a or {}) do out[#out + 1] = v end
    for _, v in ipairs(b or {}) do out[#out + 1] = v end
    if #out > 0 then return out end
end

local texts = {}
local givers = {} -- npcID -> { questID, ... }
local kept, skipped = 0, { blacklist = 0, event = 0, child = 0, nostart = 0 }
for qid, q in pairs(R.quests) do
    if type(q) == "table" and q[QK.name] then
        local special = q[QK.specialFlags] or 0
        if R.blacklist[qid] then skipped.blacklist = skipped.blacklist + 1
        elseif bitset(special, 2) then skipped.event = skipped.event + 1       -- needs a world event
        elseif q[QK.parentQuest] and q[QK.parentQuest] ~= 0 then skipped.child = skipped.child + 1
        else
            local sb = q[QK.startedBy] or {}
            local placed, faction = 0, nil
            for _, nid in ipairs(sb[1] or {}) do
                local n = R.npcs[nid]
                if n then
                    placed = placed + Spawns(n[NK.spawns], qid, 3)
                    local f = n[NK.friendlyToFaction]
                    if f == "A" or f == "H" then faction = faction or f end
                end
            end
            for _, oid in ipairs(sb[2] or {}) do
                local o = R.objects[oid]
                if o then placed = placed + Spawns(o[OK.spawns], qid, 3) end
            end
            if placed == 0 then
                skipped.nostart = skipped.nostart + 1
            else
                kept = kept + 1
                local races = RaceList(q[QK.requiredRaces])
                local excl = concat(q[QK.exclusiveTo], nil)
                if q[QK.nextQuestInChain] and q[QK.nextQuestInChain] ~= 0 then excl = concat(excl, { q[QK.nextQuestInChain] }) end
                if q[QK.breadcrumbForQuestId] and q[QK.breadcrumbForQuestId] ~= 0 then excl = concat(excl, { q[QK.breadcrumbForQuestId] }) end
                local skill = q[QK.requiredSkill]
                info[qid] = {
                    q[QK.name], q[QK.questLevel] or 0, q[QK.requiredLevel] or 0,
                    races, ClassList(q[QK.requiredClasses]),
                    list(q[QK.preQuestGroup]), list(q[QK.preQuestSingle]), excl,
                    (type(skill) == "table" and skill[1]) and { skill[1], skill[2] or 0 } or nil,
                    (q[QK.requiredMaxLevel] and q[QK.requiredMaxLevel] > 0) and q[QK.requiredMaxLevel] or nil,
                    (not races) and faction or nil,
                    bitset(special, 1) and 1 or nil, -- repeatable
                }
                for _, nid in ipairs(sb[1] or {}) do
                    if R.npcs[nid] then givers[nid] = givers[nid] or {}; table.insert(givers[nid], qid) end
                end
                local ot = q[QK.objectivesText]
                if type(ot) == "table" and #ot > 0 then
                    local lines = {}
                    for _, l in ipairs(ot) do if type(l) == "string" and l ~= "" then lines[#lines + 1] = l end end
                    if #lines > 0 then texts[qid] = table.concat(lines, "\n") end
                end
            end
        end
    end
end

-- Turn-in points: Ends[questID] = { npcID or 0, mapID, x, y, ... } (up to 3 spots), Names[npcID] = name
local ends, names, endCount = {}, {}, 0
local function EndSpots(spawns, out, cap)
    for area, coords in pairs(spawns or {}) do
        local mapID = R.areaToMap[area]
        if mapID and mapID ~= 0 then
            for _, c in ipairs(coords) do
                if #out >= 1 + cap * 3 then return end
                if c[1] and c[1] >= 0 and c[2] >= 0 then
                    local rx, ry = round(c[1]), round(c[2])
                    local dup = false
                    for i = 2, #out, 3 do
                        if out[i] == mapID and math.abs(out[i + 1] - rx) < 15 and math.abs(out[i + 2] - ry) < 15 then dup = true end
                    end
                    if not dup then out[#out + 1] = mapID; out[#out + 1] = rx; out[#out + 1] = ry end
                end
            end
        end
    end
end
for qid, q in pairs(R.quests) do
    if type(q) == "table" and q[QK.name] and not R.blacklist[qid] then
        local fb = q[QK.finishedBy] or {}
        local out = { 0 }
        for _, nid in ipairs(fb[1] or {}) do
            local n = R.npcs[nid]
            if n then
                local before = #out
                EndSpots(n[NK.spawns], out, 3)
                if #out > before and out[1] == 0 then
                    out[1] = nid
                    if type(n[NK.name]) == "string" then names[nid] = n[NK.name] end
                end
            end
        end
        for _, oid in ipairs(fb[2] or {}) do
            local o = R.objects[oid]
            if o then EndSpots(o[OK.spawns], out, 3) end
        end
        if #out > 1 then ends[qid] = out; endCount = endCount + 1 end
    end
end

-- Serialize compactly
local function ser(v)
    local t = type(v)
    if t == "nil" then return "nil" end
    if t == "number" then return (v % 1 == 0) and string.format("%d", v) or string.format("%.3f", v) end
    if t == "string" then return string.format("%q", v) end
    local n = 0
    for k in pairs(v) do if type(k) == "number" and k > n then n = k end end
    local parts = {}
    for i = 1, n do parts[i] = ser(v[i]) end
    while #parts > 0 and parts[#parts] == "nil" do parts[#parts] = nil end
    return "{" .. table.concat(parts, ",") .. "}"
end

local out = {}
out[#out + 1] = "-- QuestLite quest starts for WoW: Forever. GENERATED, do not edit."
out[#out + 1] = "-- Derived from QuestieDB (Forever data + Static Corrections) and Questie's quest"
out[#out + 1] = "-- blacklist, (c) the Questie and QuestieDB contributors, GPL-3.0. See LICENSE.md."
out[#out + 1] = "-- Starts[uiMapID] = { questID, x, y, ... }  (x, y in 0..1000)"
out[#out + 1] = "-- Quests[questID] = { name, level, minLevel, races, classes, preGroup, preSingle,"
out[#out + 1] = "--                     exclusive, skill{id,rank}, maxLevel, faction, repeatable }"
out[#out + 1] = "-- Ends[questID] = \"npcID or 0,mapID,x,y,...\" (string, parsed when needed)  turn-in spots; Names[npcID] = name"
out[#out + 1] = "-- Givers[npcID] = { questID, ... }"
out[#out + 1] = "local _, ns = ..."
out[#out + 1] = "ns.StartsData = {"
out[#out + 1] = "Starts = {"
local maps = {}
for m in pairs(starts) do maps[#maps + 1] = m end
table.sort(maps)
for _, m in ipairs(maps) do out[#out + 1] = ("[%d]=%s,"):format(m, ser(starts[m])) end
out[#out + 1] = "},"
out[#out + 1] = "Quests = {"
local ids = {}
for id in pairs(info) do ids[#ids + 1] = id end
table.sort(ids)
for _, id in ipairs(ids) do out[#out + 1] = ("[%d]=%s,"):format(id, ser(info[id])) end
out[#out + 1] = "},"
out[#out + 1] = "Ends = {"
local eids = {}
for id in pairs(ends) do eids[#eids + 1] = id end
table.sort(eids)
for _, id in ipairs(eids) do out[#out + 1] = ("[%d]=\"%s\","):format(id, table.concat(ends[id], ",")) end
out[#out + 1] = "},"
out[#out + 1] = "Names = {"
local nnames = {}
for n in pairs(names) do nnames[#nnames + 1] = n end
table.sort(nnames)
for _, n in ipairs(nnames) do out[#out + 1] = ("[%d]=%q,"):format(n, names[n]) end
out[#out + 1] = "},"
out[#out + 1] = "Givers = {"
local nids = {}
for n in pairs(givers) do nids[#nids + 1] = n; table.sort(givers[n]) end
table.sort(nids)
for _, n in ipairs(nids) do out[#out + 1] = ("[%d]=%s,"):format(n, ser(givers[n])) end
out[#out + 1] = "},"
out[#out + 1] = "}"
OUTPUT = table.concat(out, "\n") .. "\n"

local t = {}
t[#t + 1] = "-- QuestLite quest objective text (shown on Shift-hover over a quest giver)."
t[#t + 1] = "-- GENERATED, do not edit. Derived from QuestieDB, GPL-3.0. See LICENSE.md."
t[#t + 1] = "QuestLiteObjectiveText = {"
for _, id in ipairs(ids) do if texts[id] then t[#t + 1] = ("[%d]=%q,"):format(id, texts[id]):gsub("\\\n", "\\n") end end
t[#t + 1] = "}"
OUTPUT_TEXT = table.concat(t, "\n") .. "\n"
print(("turn-ins: %d quests"):format(endCount))
print(("kept %d quests on %d maps; skipped: blacklist %d, event %d, child %d, no start location %d"):format(
    kept, #maps, skipped.blacklist, skipped.event, skipped.child, skipped.nostart))
GEN = { info = info, RaceList = RaceList, ClassList = ClassList } -- for later steps (dungeons.lua, objpos.lua)
