-- Objective spots: one point per quest where most of its objective mobs,
-- objects or item drops are (the middle of the busiest patch). Used to pin a
-- party member's quests when they don't run QuestLite. Appended to the
-- load-on-demand QuestLite_Text data.
local R = RESULT
local QK, NK, OK, IK = R.questKeys, R.npcKeys, R.objectKeys, R.itemKeys
local info = GEN and GEN.info or {}
local dungeonArea = GEN and GEN.dungeonAreas or {}
local CELL = 5 -- map units

local function Collect(q)
    local pts = {}
    local function Add(spawns)
        for area, coords in pairs(spawns or {}) do
            if not dungeonArea[area] then
                local mapID = R.areaToMap[area]
                if mapID and mapID ~= 0 then
                    for _, c in ipairs(coords) do
                        if c[1] and c[1] >= 0 then pts[#pts + 1] = { mapID, c[1], c[2] } end
                    end
                end
            end
        end
    end
    local o = q[QK.objectives]
    if type(o) ~= "table" then return pts end
    for _, e in ipairs(o[1] or {}) do local n = R.npcs[type(e) == "table" and e[1] or e]; if n then Add(n[NK.spawns]) end end
    for _, e in ipairs(o[2] or {}) do local ob = R.objects[type(e) == "table" and e[1] or e]; if ob then Add(ob[OK.spawns]) end end
    for _, e in ipairs(o[3] or {}) do
        local it = R.items and R.items[type(e) == "table" and e[1] or e]
        if it then
            for _, nid in ipairs(it[IK.npcDrops] or {}) do local n = R.npcs[nid]; if n then Add(n[NK.spawns]) end end
            for _, oid in ipairs(it[IK.objectDrops] or {}) do local ob = R.objects[oid]; if ob then Add(ob[OK.spawns]) end end
        end
    end
    return pts
end

local function Spot(pts)
    if #pts == 0 then return end
    -- busiest cell (counting its neighbours), then the average of the points around it
    local cells = {}
    for _, p in ipairs(pts) do
        local k = p[1] .. ":" .. math.floor(p[2] / CELL) .. ":" .. math.floor(p[3] / CELL)
        cells[k] = (cells[k] or 0) + 1
    end
    local best, bestN
    for _, p in ipairs(pts) do
        local cx, cy = math.floor(p[2] / CELL), math.floor(p[3] / CELL)
        local n = 0
        for dx = -1, 1 do for dy = -1, 1 do n = n + (cells[p[1] .. ":" .. (cx + dx) .. ":" .. (cy + dy)] or 0) end end
        if not bestN or n > bestN then best, bestN = p, n end
    end
    local sx, sy, c = 0, 0, 0
    for _, p in ipairs(pts) do
        if p[1] == best[1] and math.abs(p[2] - best[2]) <= CELL * 1.5 and math.abs(p[3] - best[3]) <= CELL * 1.5 then
            sx, sy, c = sx + p[2], sy + p[3], c + 1
        end
    end
    return best[1], math.floor(sx / c * 10 + 0.5), math.floor(sy / c * 10 + 0.5)
end

local ids = {}
for qid in pairs(info) do ids[#ids + 1] = qid end
table.sort(ids)
local t, n = { "-- QuestLiteObjPos[questID] = { uiMapID, x, y } (x, y 0..1000): where most of the quest's objectives are",
    "QuestLiteObjPos = {" }, 0
for _, qid in ipairs(ids) do
    local q = R.quests[qid]
    if q then
        local map, x, y = Spot(Collect(q))
        if map then t[#t + 1] = ("[%d]={%d,%d,%d},"):format(qid, map, x, y); n = n + 1 end
    end
end
t[#t + 1] = "}"

-- Objective mobs: which creatures a quest needs killed, and which drop its
-- items. Used to mark party members' quest mobs on nameplates.
local MAXDROP = 20
local m, nm = { "-- QuestLiteObjMobs[questID] = \"kill,ids;drop,ids\" (creature IDs)", "QuestLiteObjMobs = {" }, 0
for _, qid in ipairs(ids) do
    local q = R.quests[qid]
    local o = q and q[QK.objectives]
    if type(o) == "table" then
        local kill, drop, seenK, seenD = {}, {}, {}, {}
        for _, e in ipairs(o[1] or {}) do
            local id = type(e) == "table" and e[1] or e
            if id and not seenK[id] and R.npcs[id] then seenK[id] = true; kill[#kill + 1] = id end
        end
        for _, e in ipairs(o[5] or {}) do -- kill credit (several mobs count for one)
            if type(e) == "table" and type(e[1]) == "table" then
                for _, id in ipairs(e[1]) do if not seenK[id] and R.npcs[id] then seenK[id] = true; kill[#kill + 1] = id end end
            end
        end
        for _, e in ipairs(o[3] or {}) do
            local it = R.items and R.items[type(e) == "table" and e[1] or e]
            for _, id in ipairs(it and it[IK.npcDrops] or {}) do
                if #drop < MAXDROP and not seenD[id] and R.npcs[id] then seenD[id] = true; drop[#drop + 1] = id end
            end
        end
        if #kill + #drop > 0 then
            m[#m + 1] = ("[%d]=\"%s;%s\","):format(qid, table.concat(kill, ","), table.concat(drop, ","))
            nm = nm + 1
        end
    end
end
m[#m + 1] = "}"
t[#t + 1] = table.concat(m, "\n")
-- Quests started by an item a mob drops: which mobs drop the item, so their
-- tooltips can say so. QuestLiteDropQuests[qid] = { name, level, minLevel,
-- itemID, races or false, classes or false }; QuestLiteDropBy[npcID] = { qid, ... }
local dq, db, ndq = { "QuestLiteDropQuests = {" }, {}, 0
local function List(l) return l and ("{" .. table.concat(l, ",") .. "}") or "false" end
for qid, q in pairs(R.quests) do
    if type(q) == "table" and not R.blacklist[qid] then
        local sb = (STARTED_BY and STARTED_BY(qid, q)) or q[QK.startedBy]
        for _, iid in ipairs(sb and sb[3] or {}) do
            local it = R.items[iid]
            local drops = it and it[IK.npcDrops]
            if drops and #drops > 0 then
                local races = GEN.RaceList and GEN.RaceList(q[QK.requiredRaces])
                local classes = GEN.ClassList and GEN.ClassList(q[QK.requiredClasses])
                -- where it drops: the busiest patch of the mobs that drop it
                local pts = {}
                for _, npc in ipairs(drops) do
                    local n = R.npcs[npc]
                    for area, coords in pairs(n and n[NK.spawns] or {}) do
                        if not dungeonArea[area] then
                            local mapID = R.areaToMap[area]
                            if mapID and mapID ~= 0 then
                                for _, c in ipairs(coords) do
                                    if c[1] and c[1] >= 0 then pts[#pts + 1] = { mapID, c[1], c[2] } end
                                end
                            end
                        end
                    end
                end
                local map, x, y = Spot(pts)
                local first = R.npcs[drops[1]]
                local mob = #drops == 1 and first and first[NK.name] or ""
                dq[#dq + 1] = ("[%d]={%q,%d,%d,%d,%s,%s,%d,%d,%d,%q},"):format(qid, q[QK.name], q[QK.questLevel] or 0,
                    q[QK.requiredLevel] or 0, iid, List(races), List(classes), map or 0, x or 0, y or 0, mob)
                ndq = ndq + 1
                for _, npc in ipairs(drops) do
                    db[npc] = db[npc] or {}
                    table.insert(db[npc], qid)
                end
                break
            end
        end
    end
end
dq[#dq + 1] = "}"
local dbl, npcs = { "QuestLiteDropBy = {" }, {}
for npc in pairs(db) do npcs[#npcs + 1] = npc end
table.sort(npcs)
for _, npc in ipairs(npcs) do dbl[#dbl + 1] = ("[%d]={%s},"):format(npc, table.concat(db[npc], ",")) end
dbl[#dbl + 1] = "}"
t[#t + 1] = "-- quests started by items that mobs drop\n" .. table.concat(dq, "\n") .. "\n" .. table.concat(dbl, "\n")
print(("drop-started quests: %d, from %d mobs"):format(ndq, #npcs))
local text = table.concat(t, "\n") .. "\n"
OUTPUT_TEXT = OUTPUT_TEXT .. text
print(("objective spots: %d quests; objective mobs: %d quests; %d bytes"):format(n, nm, #text))
