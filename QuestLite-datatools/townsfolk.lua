-- Builds QuestLite_Townsfolk data (OpenMap townsfolk provider) from RESULT.
local R = RESULT
local NK, OK = R.npcKeys, R.objectKeys
-- Era/Forever npcFlags (Karus the banker = 259 = 256 + gossip + quest giver)
local FLAGS = { VENDOR = 4, TRAINER = 16, INNKEEPER = 128, BANKER = 256, AUCTIONEER = 4096, STABLEMASTER = 8192, REPAIR = 16384 }
local WANT = 0
for _, v in pairs(FLAGS) do WANT = WANT | v end
local SPIRIT = 6491
local CAP = 12 -- spawn points kept per zone

local function round(v) return math.floor(v * 10 + 0.5) / 10 end
local usedAreas = {}
local function SpawnString(spawns)
    local parts = {}
    local areas = {}
    for area in pairs(spawns or {}) do areas[#areas + 1] = area end
    table.sort(areas)
    for _, area in ipairs(areas) do
        local mapID = R.areaToMap[area]
        if mapID and mapID ~= 0 then
            local pts = {}
            for _, c in ipairs(spawns[area]) do
                if #pts >= CAP then break end
                if c[1] and c[1] >= 0 and c[2] and c[2] >= 0 then pts[#pts + 1] = round(c[1]) .. "," .. round(c[2]) end
            end
            if #pts > 0 then
                usedAreas[area] = mapID
                parts[#parts + 1] = area .. ":" .. table.concat(pts, ";")
            end
        end
    end
    if #parts > 0 then return table.concat(parts, "|") end
end

local function q(s) return s and string.format("%q", s) or "nil" end
local out, n, nobj = {}, 0, 0
out[#out + 1] = "-- QuestLite townsfolk for OpenMap (trainers, bankers, innkeepers, vendors, mailboxes,"
out[#out + 1] = "-- spirit healers, rares). GENERATED, do not edit. Derived from QuestieDB, GPL-3.0."
out[#out + 1] = "-- npcs[id] = { name, subName, minLevel, maxLevel, rank, npcFlags, friendlyToFaction, spawns }"
out[#out + 1] = "-- spawns: \"areaID:x,y;x,y|areaID:...\" (x, y in 0..100), parsed when OpenMap asks"
out[#out + 1] = "QuestLiteTownsfolk = {"
out[#out + 1] = "npcs = {"
local ids = {}
for id in pairs(R.npcs) do ids[#ids + 1] = id end
table.sort(ids)
for _, id in ipairs(ids) do
    local npc = R.npcs[id]
    if type(npc) == "table" then
        local flags = npc[NK.npcFlags] or 0
        local rank = npc[NK.rank] or 0
        if (flags & WANT) ~= 0 or id == SPIRIT or rank == 2 or rank == 4 then
            local sp = SpawnString(npc[NK.spawns])
            if sp then
                n = n + 1
                out[#out + 1] = ("[%d]={%s,%s,%s,%s,%d,%d,%s,%q},"):format(id, q(npc[NK.name]),
                    q(type(npc[NK.subName]) == "string" and npc[NK.subName] or nil),
                    tostring(npc[NK.minLevel] or "nil"), tostring(npc[NK.maxLevel] or "nil"),
                    rank, flags, q(npc[NK.friendlyToFaction]), sp)
            end
        end
    end
end
out[#out + 1] = "},"
-- mailboxes: objects named "Mailbox"
out[#out + 1] = "objects = {"
local oids = {}
for id in pairs(R.objects) do oids[#oids + 1] = id end
table.sort(oids)
local mail = {}
for _, id in ipairs(oids) do
    local o = R.objects[id]
    if type(o) == "table" and o[OK.name] == "Mailbox" then
        local sp = SpawnString(o[OK.spawns])
        if sp then
            nobj = nobj + 1
            mail[#mail + 1] = id
            out[#out + 1] = ("[%d]=%q,"):format(id, sp)
        end
    end
end
out[#out + 1] = "},"
out[#out + 1] = "mailboxes = {" .. table.concat(mail, ",") .. "},"
out[#out + 1] = "zones = {"
local areas = {}
for a in pairs(usedAreas) do areas[#areas + 1] = a end
table.sort(areas)
for _, a in ipairs(areas) do out[#out + 1] = ("[%d]=%d,"):format(a, usedAreas[a]) end
out[#out + 1] = "},"
out[#out + 1] = "}"
OUTPUT_TOWNSFOLK = table.concat(out, "\n") .. "\n"
print(("townsfolk: %d NPCs, %d mailboxes, %d zones"):format(n, nobj, #areas))
