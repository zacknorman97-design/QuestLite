-- Dungeon quests ("dungeon prep"): every quest whose objectives are inside a
-- dungeon, grouped by dungeon, with who gives it and where. Appended to the
-- load-on-demand QuestLite_Text data.
local R = RESULT
local QK, NK, OK = R.questKeys, R.npcKeys, R.objectKeys
local info = GEN and GEN.info or {}

-- Dungeon list from QuestieDB's Forever zone data: [areaID] = {"Name", {altIDs}, parentArea, ...}
local src
for path, text in pairs(FILES) do
    if path:find("support/Forever/Zones/dungeons.lua", 1, true) then src = text end
end
assert(src, "dungeons.lua not found")
local dungeons, areaToDungeon = {}, {}
-- QuestieDB lists battlegrounds with the dungeons; they aren't dungeon prep.
local SKIP = { ["Warsong Gulch"] = true, ["Arathi Basin"] = true, ["Alterac Valley"] = true }
for idText, name, rest in src:gmatch('%[(%d+)%]%s*=%s*{"([^"]+)",(.-)}},') do
    local id = tonumber(idText)
    if SKIP[name] then id = nil end
    if id then
    local alts, parent = rest:match("^{([%d,]*)},(%d+)")
    if not alts then parent = rest:match("^nil,(%d+)") end
    dungeons[id] = { name = name, parent = tonumber(parent) }
    areaToDungeon[id] = id
    for a in (alts or ""):gmatch("%d+") do areaToDungeon[tonumber(a)] = id end
    end
end

-- Dungeon entrances ({area, x, y}, ...), with later overrides (Forever's) winning.
local entrances = {}
for line in src:gmatch("[^\n]+") do
    local id = tonumber(line:match("^%s*%[(%d+)%]%s*=%s*{\"") or "")
    local over = tonumber(line:match("dungeons%[(%d+)%]%[4%]%s*=") or "")
    local part = over and line or (id and line:match(",(%{%{[^\n]*)$"))
    local key = over or id
    if key and part then
        local list = {}
        for a, x, y in part:gmatch("{%s*(%d+)%s*,%s*([%d%.]+)%s*,%s*([%d%.]+)%s*}") do
            list[#list + 1] = { tonumber(a), tonumber(x), tonumber(y) }
        end
        if #list > 0 then entrances[key] = list end
    end
end

GEN = GEN or {}
GEN.dungeonAreas = areaToDungeon

local IK = R.itemKeys
-- Does this quest's work happen inside dungeon d? (its mobs, objects or item drops spawn there)
local function SpawnsIn(spawns, d)
    for area in pairs(spawns or {}) do if areaToDungeon[area] == d then return true end end
    return false
end
local function NeedsDungeon(q, d)
    local o = q[QK.objectives]
    if type(o) ~= "table" then return false end
    for _, e in ipairs(o[1] or {}) do -- creatures
        local n = R.npcs[type(e) == "table" and e[1] or e]
        if n and SpawnsIn(n[NK.spawns], d) then return true end
    end
    for _, e in ipairs(o[2] or {}) do -- objects
        local ob = R.objects[type(e) == "table" and e[1] or e]
        if ob and SpawnsIn(ob[OK.spawns], d) then return true end
    end
    for _, e in ipairs(o[3] or {}) do -- items: where they drop
        local it = R.items and R.items[type(e) == "table" and e[1] or e]
        if it and IK then
            for _, nid in ipairs(it[IK.npcDrops] or {}) do
                local n = R.npcs[nid]
                if n and SpawnsIn(n[NK.spawns], d) then return true end
            end
            for _, oid in ipairs(it[IK.objectDrops] or {}) do
                local ob = R.objects[oid]
                if ob and SpawnsIn(ob[OK.spawns], d) then return true end
            end
        end
    end
    return false
end

local function FirstSpawn(spawns)
    for area, coords in pairs(spawns or {}) do
        local c = coords[1]
        local mapID = R.areaToMap[area]
        if c and c[1] and c[1] >= 0 and mapID and mapID ~= 0 then return area, mapID, c[1], c[2] end
    end
end

-- Group content: objectives that are elite mobs, or that sit just outside a
-- dungeon's entrance (Uldaman's outer cave, say). Shown as "+" in the window.
local ELITE = { [1] = true, [2] = true, [3] = true }
local NEAR = 15 -- map units from an entrance
local function Sources(q)
    local npcs, objs = {}, {}
    local o = q[QK.objectives]
    if type(o) ~= "table" then return npcs, objs end
    for _, e in ipairs(o[1] or {}) do npcs[#npcs + 1] = type(e) == "table" and e[1] or e end
    for _, e in ipairs(o[2] or {}) do objs[#objs + 1] = type(e) == "table" and e[1] or e end
    for _, e in ipairs(o[3] or {}) do
        local it = R.items and R.items[type(e) == "table" and e[1] or e]
        if it and IK then
            for _, nid in ipairs(it[IK.npcDrops] or {}) do npcs[#npcs + 1] = nid end
            for _, oid in ipairs(it[IK.objectDrops] or {}) do objs[#objs + 1] = oid end
        end
    end
    return npcs, objs
end
-- An elite you meet out in the world (dungeon and raid bosses don't count:
-- those quests get the dungeon's own marker or none).
local function OutdoorElite(n)
    if not (n and ELITE[n[NK.rank] or 0]) then return false end
    if n[NK.friendlyToFaction] then return false end -- someone you talk to, not fight
    for area in pairs(n[NK.spawns] or {}) do
        if not areaToDungeon[area] then return true end
    end
    return false
end
local function EliteWork(q)
    local o = q[QK.objectives]
    if type(o) ~= "table" then return false end
    for _, e in ipairs(o[1] or {}) do -- creatures to kill
        local n = R.npcs[type(e) == "table" and e[1] or e]
        if OutdoorElite(n) then return true end
    end
    for _, e in ipairs(o[3] or {}) do -- items only elites drop
        local it = R.items and R.items[type(e) == "table" and e[1] or e]
        local drops = it and IK and it[IK.npcDrops]
        if drops and #drops > 0 and not (it[IK.objectDrops] and #it[IK.objectDrops] > 0) then
            local all = true
            for _, nid in ipairs(drops) do
                local n = R.npcs[nid]
                if not OutdoorElite(n) then all = false break end
            end
            if all then return true end
        end
    end
    return false
end
-- Most of an objective's spawns sit right by the dungeon's entrance.
local function NearEntrance(q, d)
    local ents = entrances[d]
    if not ents then return false end
    local npcs, objs = Sources(q)
    local function Check(spawns)
        local total, near = 0, 0
        for area, coords in pairs(spawns or {}) do
            for _, c in ipairs(coords) do
                if c[1] and c[1] >= 0 then
                    total = total + 1
                    for _, en in ipairs(ents) do
                        if en[1] == area and math.abs(c[1] - en[2]) <= NEAR and math.abs(c[2] - en[3]) <= NEAR
                            and ((c[1] - en[2]) ^ 2 + (c[2] - en[3]) ^ 2) <= NEAR * NEAR then near = near + 1 break end
                    end
                end
            end
        end
        return total > 0 and near * 2 >= total
    end
    for _, id in ipairs(npcs) do local n = R.npcs[id]; if n and Check(n[NK.spawns]) then return true end end
    for _, id in ipairs(objs) do local ob = R.objects[id]; if ob and Check(ob[OK.spawns]) then return true end end
    return false
end
local groupWork = {}
for qid, q in pairs(R.quests) do
    if type(q) == "table" and q[QK.name] and not R.blacklist[qid] and EliteWork(q) then groupWork[qid] = true end
end

local byDungeon, count = {}, 0
for qid, q in pairs(R.quests) do
    if type(q) == "table" and q[QK.name] and not R.blacklist[qid] then
        local zone = q[QK.zoneOrSort]
        local d = zone and zone > 0 and areaToDungeon[zone]
        -- (specialFlags bit 2 means "completed by exploration or a scripted
        -- event", like an escort: those are real dungeon quests, so kept)
        if d then
            local sb = (STARTED_BY and STARTED_BY(qid, q)) or q[QK.startedBy] or {}
            local giver, mapID, x, y, inside, faction
            for _, nid in ipairs(sb[1] or {}) do
                local n = R.npcs[nid]
                if n then
                    local area
                    area, mapID, x, y = FirstSpawn(n[NK.spawns])
                    giver = n[NK.name]
                    local f = n[NK.friendlyToFaction]
                    if f == "A" or f == "H" then faction = f end
                    inside = area and areaToDungeon[area] == d or false
                    if mapID then break end
                end
            end
            if not giver then
                for _, oid in ipairs(sb[2] or {}) do
                    local o = R.objects[oid]
                    if o then
                        local area
                        area, mapID, x, y = FirstSpawn(o[OK.spawns])
                        giver = o[OK.name]
                        inside = area and areaToDungeon[area] == d or false
                        if mapID then break end
                    end
                end
            end
            if not giver and sb[3] and #sb[3] > 0 then giver = "item"; inside = true end
            -- QuestLite's own corrections (corrections.lua) for starts QuestieDB lacks
            local fix = not giver and QL_CORRECTIONS and QL_CORRECTIONS.dungeonStarts[qid]
            if fix then giver, inside, faction, mapID, x, y = fix.giver, fix.inside, fix.faction, nil, nil, nil end
            -- a quest only one side can take: from its race requirement
            if not faction then
                local races = GEN.RaceList(q[QK.requiredRaces])
                if races then
                    local a, h = false, false
                    for _, r in ipairs(races) do
                        if r == 1 or r == 3 or r == 4 or r == 7 or r == 11 then a = true end
                        if r == 2 or r == 5 or r == 6 or r == 8 or r == 10 then h = true end
                    end
                    if a and not h then faction = "A" elseif h and not a then faction = "H" end
                end
            end
            if not NeedsDungeon(q, d) and NearEntrance(q, d) then groupWork[qid] = true end
            byDungeon[d] = byDungeon[d] or {}
            table.insert(byDungeon[d], {
                qid, q[QK.name], q[QK.questLevel] or 0, q[QK.requiredLevel] or 0,
                giver, mapID, x and math.floor(x * 10 + 0.5) or nil, y and math.floor(y * 10 + 0.5) or nil,
                faction, inside and 1 or nil, NeedsDungeon(q, d) and 1 or nil,
                -- [12] the item that starts it, for "Loot <item> inside the dungeon"
                giver == "item" and sb[3][1] or nil,
            })
            count = count + 1
        end
    end
end

local function q(s) return s and string.format("%q", s) or "nil" end
local t = { "-- dungeons[areaID] = { name, parentAreaMapID, { {questID, name, level, minLevel, giver, mapID, x, y, faction, inside, needsDungeon}, ... } }",
    "QuestLiteDungeons = {" }
local ids = {}
for id in pairs(byDungeon) do ids[#ids + 1] = id end
table.sort(ids)
for _, id in ipairs(ids) do
    local list = byDungeon[id]
    table.sort(list, function(a, b) if a[3] ~= b[3] then return a[3] < b[3] end return a[1] < b[1] end)
    local rows = {}
    for _, e in ipairs(list) do
        rows[#rows + 1] = ("{%d,%s,%d,%d,%s,%s,%s,%s,%s,%s,%s%s}"):format(e[1], q(e[2]), e[3], e[4], q(e[5]),
            tostring(e[6] or "nil"), tostring(e[7] or "nil"), tostring(e[8] or "nil"), q(e[9]), tostring(e[10] or "nil"), tostring(e[11] or "nil"),
            e[12] and ("," .. e[12]) or "")
    end
    local d = dungeons[id]
    t[#t + 1] = ("[%d]={%s,%s,{%s}},"):format(id, q(d.name), tostring(d.parent and R.areaToMap[d.parent] or "nil"), table.concat(rows, ","))
end
t[#t + 1] = "}"
OUTPUT_TEXT = OUTPUT_TEXT .. table.concat(t, "\n") .. "\n"
-- group content set
local g, gn = {}, 0
for qid in pairs(groupWork) do g[#g + 1] = qid end
table.sort(g)
gn = #g
local gl = {}
for _, qid in ipairs(g) do gl[#gl + 1] = ("[%d]=1"):format(qid) end
OUTPUT_TEXT = OUTPUT_TEXT .. "-- quests whose work is elite mobs or right outside a dungeon (shown as +)\nQuestLiteGroup = {" .. table.concat(gl, ",") .. "}\n"
print(("dungeons: %d dungeons, %d quests; group quests: %d"):format(#ids, count, gn))
