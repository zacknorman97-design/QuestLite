-- Learn and share quests QuestLite doesn't know yet (Forever's new content
-- that QuestieDB hasn't got, like quests with no known giver).
--
--   learn   when you accept a quest that isn't in the bundled data, QuestLite
--           saves its name, level, who gave it and where you stood
--   use     learned quests are added to the quest giver data, so they get "!"
--           pins, show on zone pages, and so on, like any other quest
--   share   QuestLite users swap what they learn over hidden addon messages
--           (party/raid, guild, and a hidden QuestLite channel): new finds go
--           out right away, and every 10 minutes a small random sample of
--           everything known, so finds keep spreading. Received data is kept
--           apart from your own, checked field by field, never run as code,
--           and limited per sender. Quiet in fights and instances.
--   export  /ql missing copies them for a bug report, so they can be added to
--           the addon for everyone.
--
-- Saved (account-wide): QuestLiteDB.learnedQ[questID] and QuestLiteDB.sharedQ[questID]
--   = { n = name, l = level, m = min level, npc = npcID, g = giver name,
--       map = uiMapID, x = 0..1000, y = 0..1000, f = "A"/"H" }

local ADDON, ns = ...

local PREFIX = "QuestLiteQ"
local CHANNEL = "QuestLiteShare"
local VERSION = "1"
local MAX_MSG = 245
local SEND_GAP = 1.6
local GOSSIP_EVERY = 600
local GOSSIP_SIZE = 8
local PEER_LIMIT = 40
local RS, FS = "~", "^"

local function IsSecret(v) return ns.IsSecret and ns.IsSecret(v) end
local function Plain(v) if v == nil or IsSecret(v) then return nil end return v end
local function Enabled() return ns.db and ns.db.shareQuests end

local stats = { learned = 0, shared = 0, sent = 0, got = 0, added = 0, senders = {} }
ns.questShareStats = stats

---------------------------------------------------------------------------
-- Adding a quest to the data everything else reads
---------------------------------------------------------------------------
local bundled -- questIDs that came with the addon (never overwritten)
local function Bundled(id)
    local D = ns.StartsData
    if not bundled then
        bundled = {}
        for qid in pairs(D and D.Quests or {}) do bundled[qid] = true end
        for qid in pairs(D and D.Ends or {}) do bundled[qid] = true end
    end
    return bundled[id]
end

local injected = {}
local function Inject(qid, e)
    local D = ns.StartsData
    if not D or Bundled(qid) or injected[qid] then return false end
    injected[qid] = true
    D.Quests[qid] = { e.n, e.l or 0, e.m or 0, nil, nil, nil, nil, nil, nil, nil, e.f, nil }
    if e.map and e.x and e.y then
        D.Starts[e.map] = D.Starts[e.map] or {}
        local list = D.Starts[e.map]
        list[#list + 1] = qid
        list[#list + 1] = e.x
        list[#list + 1] = e.y
    end
    if e.npc then
        D.Givers[e.npc] = D.Givers[e.npc] or {}
        table.insert(D.Givers[e.npc], qid)
        if e.g then
            if not QuestLiteNPCNames then
                local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
                if load then pcall(load, "QuestLite_Text") end
            end
            if QuestLiteNPCNames and not QuestLiteNPCNames[e.npc] then QuestLiteNPCNames[e.npc] = e.g end
        end
    end
    return true
end

local refreshQueued = false
local function DataChanged()
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(2, function()
        refreshQueued = false
        if ns.ResetQuestIndex then ns.ResetQuestIndex() end
        if ns.SearchIndexChanged then ns.SearchIndexChanged() end
        if ns.ResetGiverNames then ns.ResetGiverNames() end
        if ns.ResetCapitalCheck then ns.ResetCapitalCheck() end
        if ns.QuestDataChanged then ns.QuestDataChanged() end
    end)
end

---------------------------------------------------------------------------
-- Records: one learned quest as text fields
---------------------------------------------------------------------------
local function Clean(s) return (tostring(s or ""):gsub("[%^~|\n]", " "):sub(1, 60)) end

local function Record(qid, e)
    return table.concat({ qid, Clean(e.n), e.l or 0, e.m or 0, e.npc or 0, Clean(e.g),
        e.map or 0, e.x or 0, e.y or 0, e.f or "" }, FS)
end

-- Parse and check a received record. nil if anything looks off.
local function Parse(line)
    local f = {}
    for field in (line .. FS):gmatch("(.-)%" .. FS) do f[#f + 1] = field end
    if #f ~= 10 then return end
    local qid, level, minL, npc, map, x, y = tonumber(f[1]), tonumber(f[3]), tonumber(f[4]), tonumber(f[5]),
        tonumber(f[7]), tonumber(f[8]), tonumber(f[9])
    if not (qid and qid > 0 and qid < 2 ^ 31 and level and minL and npc and map and x and y) then return end
    if level < 0 or level > 70 or minL < 0 or minL > 70 or x < 0 or x > 1000 or y < 0 or y > 1000 then return end
    local name = f[2]
    if name == "" or #name > 60 then return end
    local faction = f[10]
    if faction ~= "" and faction ~= "A" and faction ~= "H" then return end
    local e = { n = name, l = level, m = minL, f = faction ~= "" and faction or nil }
    if npc > 0 then e.npc, e.g = npc, f[6] ~= "" and f[6] or nil end
    if map > 0 then
        local info = C_Map.GetMapInfo(map)
        if not info then return end
        e.map, e.x, e.y = map, math.floor(x), math.floor(y)
    end
    return qid, e
end

---------------------------------------------------------------------------
-- Learning
---------------------------------------------------------------------------
local queue, queued = {}, {}
local function Enqueue(qid, e)
    local line = Record(qid, e)
    if #line > MAX_MSG - 4 or queued[line] then return end
    queued[line] = true
    queue[#queue + 1] = line
end

local function NPCFromGUID(guid)
    guid = Plain(guid)
    if type(guid) ~= "string" then return end
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if kind == "Creature" then return tonumber(id) end
end

local function Learn(qid)
    if not (qid and QuestLiteDB) or Bundled(qid) then return end
    QuestLiteDB.learnedQ = QuestLiteDB.learnedQ or {}
    if QuestLiteDB.learnedQ[qid] then return end
    local title = Plain(C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(qid))
    if not title or title == "" then return end
    local e = { n = title }
    local index = C_QuestLog.GetLogIndexForQuestID(qid)
    local info = index and C_QuestLog.GetInfo and C_QuestLog.GetInfo(index)
    local level = info and Plain(info.level)
    local me = Plain(UnitLevel("player"))
    e.l = level or me or 0
    e.m = math.min(e.l, me or e.l) -- you could take it at this level, so it needs no more
    local npc = NPCFromGUID(UnitGUID("npc"))
    if npc then e.npc, e.g = npc, Plain(UnitName("npc")) end
    -- only a quest from an NPC has a place to pin (not one from an item or a party share)
    local mapID = npc and C_Map.GetBestMapForUnit and Plain(C_Map.GetBestMapForUnit("player"))
    local pos = mapID and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, "player")
    if pos then
        local x, y = pos:GetXY()
        x, y = Plain(x), Plain(y)
        if x and y and (x > 0 or y > 0) then e.map, e.x, e.y = mapID, math.floor(x * 1000 + 0.5), math.floor(y * 1000 + 0.5) end
    end
    local faction = Plain(UnitFactionGroup("player"))
    e.f = faction == "Alliance" and "A" or faction == "Horde" and "H" or nil
    QuestLiteDB.learnedQ[qid] = e
    stats.learned = stats.learned + 1
    if QuestLiteDB.sharedQ then QuestLiteDB.sharedQ[qid] = nil end -- yours wins
    Inject(qid, e)
    DataChanged()
    if Enabled() then Enqueue(qid, e) end
end

---------------------------------------------------------------------------
-- Sharing
---------------------------------------------------------------------------
local function ChannelIndex()
    local id = GetChannelName and Plain(GetChannelName(CHANNEL))
    if type(id) == "number" and id > 0 then return id end
end

local function Send(msg)
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage
    if not send then return end
    local sent = false
    local chan = ChannelIndex()
    if chan then sent = pcall(send, PREFIX, msg, "CHANNEL", chan) or sent end
    if IsInGuild and IsInGuild() then sent = pcall(send, PREFIX, msg, "GUILD") or sent end
    if IsInRaid and IsInRaid() then
        sent = pcall(send, PREFIX, msg, "RAID") or sent
    elseif IsInGroup and IsInGroup() then
        sent = pcall(send, PREFIX, msg, "PARTY") or sent
    end
    if sent then stats.sent = stats.sent + 1 end
end

local function Flush()
    if #queue == 0 then return end
    local parts, size = { VERSION }, #VERSION
    while queue[1] and size + 1 + #queue[1] <= MAX_MSG do
        local line = table.remove(queue, 1)
        queued[line] = nil
        parts[#parts + 1] = line
        size = size + 1 + #line
    end
    if #parts > 1 then Send(table.concat(parts, RS)) end
end

local function Gossip()
    local pool = {}
    for _, store in ipairs({ QuestLiteDB and QuestLiteDB.learnedQ or {}, QuestLiteDB and QuestLiteDB.sharedQ or {} }) do
        for qid, e in pairs(store) do if not Bundled(qid) then pool[#pool + 1] = { qid, e } end end
    end
    for _ = 1, math.min(GOSSIP_SIZE, #pool) do
        local pick = table.remove(pool, math.random(#pool))
        Enqueue(pick[1], pick[2])
    end
end

local peers = {}
local function Allowed(sender)
    local now = GetTime()
    local p = peers[sender]
    if not p or now - p.since > 600 then p = { n = 0, since = now }; peers[sender] = p end
    p.n = p.n + 1
    return p.n <= PEER_LIMIT
end

local function OnMessage(prefix, msg, _, sender)
    if prefix ~= PREFIX or not Enabled() then return end
    msg, sender = Plain(msg), Plain(sender)
    if type(msg) ~= "string" or type(sender) ~= "string" or #msg > 255 then return end
    local me = Plain(UnitName("player"))
    local short = Ambiguate and Ambiguate(sender, "short") or sender:match("^[^-]+")
    if short == me or not Allowed(sender) then return end
    local first, added = true, 0
    for part in (msg .. RS):gmatch("(.-)" .. RS) do
        if first then
            if part ~= VERSION then return end
            first = false
        elseif part ~= "" then
            stats.got = stats.got + 1
            local qid, e = Parse(part)
            if qid and not Bundled(qid) and not (QuestLiteDB.learnedQ and QuestLiteDB.learnedQ[qid]) then
                QuestLiteDB.sharedQ = QuestLiteDB.sharedQ or {}
                if not QuestLiteDB.sharedQ[qid] then
                    QuestLiteDB.sharedQ[qid] = e
                    if Inject(qid, e) then added = added + 1 end
                end
            end
        end
    end
    if added > 0 then
        stats.added = stats.added + added
        stats.senders[short] = true
        DataChanged()
    end
end

-- Slot 1 belongs to General: QuestLite only joins once the game has put
-- something there, so the share channel never takes number 1 (or pushes the
-- game's own channels to odd numbers). If it ended up at 1 anyway, it leaves.
local function SlotUsed(i)
    local id = GetChannelName and Plain(GetChannelName(i))
    return type(id) == "number" and id > 0
end

local function HideFromChat()
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local cf = _G["ChatFrame" .. i]
        if cf and ChatFrame_RemoveChannel then pcall(ChatFrame_RemoveChannel, cf, CHANNEL) end
    end
end

local joinTries = 0
local function JoinChannel()
    local mine = ChannelIndex()
    if mine == 1 then
        if LeaveChannelByName then pcall(LeaveChannelByName, CHANNEL) end
        return false
    end
    if mine then return true end
    if not SlotUsed(1) then return false end -- the game hasn't joined General yet
    if JoinTemporaryChannel then pcall(JoinTemporaryChannel, CHANNEL)
    elseif JoinChannelByName then pcall(JoinChannelByName, CHANNEL) end
    C_Timer.After(2, HideFromChat)
    return true
end

-- Try now and again every 20 seconds for a few minutes (General can be slow to
-- join on login, and doesn't exist at all in some places).
local function TryJoin()
    if not Enabled() then return end
    if JoinChannel() then joinTries = 0; return end
    joinTries = joinTries + 1
    if joinTries <= 30 then C_Timer.After(20, TryJoin) end
end

---------------------------------------------------------------------------
-- Setup
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("QUEST_ACCEPTED")
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("CHANNEL_UI_UPDATE")
f:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end
        ns.Safe("learned quests", function()
            local n = 0
            for qid, e in pairs(QuestLiteDB and QuestLiteDB.learnedQ or {}) do if Inject(qid, e) then n = n + 1 end end
            for qid, e in pairs(QuestLiteDB and QuestLiteDB.sharedQ or {}) do if Inject(qid, e) then n = n + 1 end end
            if n > 0 then DataChanged() end
        end)
        C_Timer.After(15, TryJoin)
    elseif event == "QUEST_ACCEPTED" then
        local qid = ...
        ns.Safe("learn quest", Learn, qid)
    elseif event == "CHANNEL_UI_UPDATE" then
        -- channels changed: if ours sits at 1, give the slot back
        if ChannelIndex() == 1 then ns.Safe("share channel", function() JoinChannel(); joinTries = 0; C_Timer.After(20, TryJoin) end) end
    elseif event == "CHAT_MSG_ADDON" then
        ns.Safe("shared quests", OnMessage, ...)
    end
end)

local sendT, gossipT = 0, GOSSIP_EVERY - 90
f:SetScript("OnUpdate", function(_, dt)
    sendT, gossipT = sendT + dt, gossipT + dt
    if not Enabled() then return end
    local busy = InCombatLockdown() or (IsInInstance and select(1, IsInInstance()))
    if sendT >= SEND_GAP and not busy then
        sendT = 0
        ns.Safe("share quests", Flush)
    end
    if gossipT >= GOSSIP_EVERY then
        gossipT = 0
        ns.Safe("share quests", Gossip)
    end
end)

-- /ql learned
function ns.LearnedSummary()
    local mine, theirs = 0, 0
    for _ in pairs(QuestLiteDB and QuestLiteDB.learnedQ or {}) do mine = mine + 1 end
    for _ in pairs(QuestLiteDB and QuestLiteDB.sharedQ or {}) do theirs = theirs + 1 end
    local senders = 0
    for _ in pairs(stats.senders) do senders = senders + 1 end
    return mine, theirs, senders
end

-- For /ql missing: learned quests as lines for the bundled data
function ns.LearnedExport()
    local out = {}
    for _, store in ipairs({ QuestLiteDB and QuestLiteDB.learnedQ or {}, QuestLiteDB and QuestLiteDB.sharedQ or {} }) do
        for qid, e in pairs(store) do out[#out + 1] = "QL1" .. FS .. Record(qid, e) end
    end
    table.sort(out)
    return out
end
