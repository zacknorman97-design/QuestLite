-- Party members' quests on your map.
-- The game doesn't let addons read another player's quest log, so each
-- QuestLite in the party quietly sends its own quest locations to the others
-- over the party addon channel. You see smaller pins showing that player's
-- class icon in a class-colored ring for quests they have and you don't.
--
-- Wire format (prefix "QuestLite", PARTY channel, each message < 255 bytes):
--   R                          please send me your quests
--   S<seq>                     start of a snapshot
--   D<seq>:id,map,x,y,t;...    entries (x, y in 0..1000; t = m/i/o/e/c, c = ready to turn in)
--   E<seq>                     end of snapshot
--   S<seq>:<CLASS>:<token>     (the token lets us ignore our own messages)
--   N<id>:name~name^<id>:...   objective names, once per quest (or when asked)
--   P<id>:4/6,+,-^<id>:...     progress only: counts, or + done / - not yet
--   Q<id>,<id>                 "please send the names for these quests"

local ADDON, ns = ...
local HBDPins = LibStub and LibStub("HereBeDragons-Pins-2.0", true)
if not HBDPins or not C_ChatInfo or not C_ChatInfo.SendAddonMessage then return end

local PREFIX = "QuestLite"
local REF = ADDON .. "-party"
local TYPE_CODE = { monster = "m", item = "i", object = "o", event = "e" }
local CODE_TYPE = { m = "monster", i = "item", o = "object", e = "event" }

local function Enabled() return ns.db and ns.db.partyQuests end
local function InParty() return IsInGroup() and not IsInRaid() end

local function IsSecret(v) return ns.IsSecret and ns.IsSecret(v) end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------
local seq, lastSent, sendQueued, forceNext = 0, nil, false, false

local stats = { sent = 0, sentAt = nil, failed = nil, from = {} }

local function Channel()
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    return "PARTY"
end

-- The game allows an addon only a small burst of messages, then about one a
-- second. Everything goes through this queue: a short burst, then paced, and
-- a throttled message waits and is tried again instead of being lost.
local R_ENUM = Enum and Enum.SendAddonMessageResult
local THROTTLED = {
    [(R_ENUM and R_ENUM.AddonMessageThrottle) or 3] = true,
    [(R_ENUM and R_ENUM.ChannelThrottle) or 8] = true,
}
local outbox, pumping, burst = {}, false, 0
stats.throttled = 0

local function Pump()
    local msg = outbox[1]
    if not msg then pumping = false; burst = 0; return end
    if not InParty() then wipe(outbox); pumping = false; return end
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, Channel())
    if ok and type(result) == "number" and THROTTLED[result] then
        stats.throttled = stats.throttled + 1
        burst = 99
        C_Timer.After(2, Pump) -- keep it and try again shortly
        return
    end
    table.remove(outbox, 1)
    if not ok or (type(result) == "number" and result ~= 0) or result == false then
        stats.failedCount = (stats.failedCount or 0) + 1
        stats.failedAt = GetTime()
        stats.failed = tostring(ok and result or "error")
    end
    burst = burst + 1
    C_Timer.After(burst < 4 and 0.25 or 1.1, Pump)
end

local function Send(msg)
    if #outbox >= 40 then return end -- never pile up
    outbox[#outbox + 1] = msg
    if not pumping then pumping = true; Pump() end
end

-- Our own messages come back to us; a per-session token in our snapshot
-- header lets us recognize (and ignore) them.
local TOKEN
local function Token()
    if TOKEN then return TOKEN end
    local guid = UnitGUID and UnitGUID("player")
    if guid and not IsSecret(guid) then TOKEN = (guid:gsub("[^%w]", "")):sub(-10) end
    if not TOKEN or TOKEN == "" then
        local name = UnitName("player")
        TOKEN = tostring(math.random(100000, 999999)) .. ((name and not IsSecret(name)) and #name or 0) .. math.floor((GetTime() * 1000) % 1000)
    end
    return TOKEN
end
local selfNames = {}

local function BuildEntries()
    local out = {}
    for _, q in ipairs(ns.quests or {}) do
        local l = ns.questLoc and ns.questLoc[q.questID]
        if l and not q.complete then -- only objectives; no turn-ins
            local t = q.complete and "c" or TYPE_CODE[ns.ObjectiveType and ns.ObjectiveType(q) or ""] or "e"
            out[#out + 1] = ("%d,%d,%d,%d,%s"):format(q.questID, l.mapID,
                math.floor(l.x * 1000 + 0.5), math.floor(l.y * 1000 + 0.5), t)
        end
    end
    table.sort(out)
    return out
end

-- Objective progress, in two parts so updates stay tiny:
--   names are sent once per quest ("Feed Satchel", "Coyote slain"), and
--   progress is just numbers ("4/6") or a done flag (+/-) for objectives without a count.
local sentNames = {}    -- questID -> names string already sent
local sentProgress = {} -- questID -> progress string already sent
local namesRequested = {} -- questIDs a party member asked names for

-- "Feed Satchel: 4/6" -> "Feed Satchel", "4/6"; "Speak with Tor'gan" -> name, nil
local function SplitObjective(text)
    local name, have, need = text:match("^(.-):%s*(%d+)%s*/%s*(%d+)%s*$")
    if name then return name, have .. "/" .. need end
    have, need, name = text:match("^(%d+)%s*/%s*(%d+)%s+(.+)$")
    if name then return name, have .. "/" .. need end
    return text, nil
end

-- "|" starts an escape sequence and the game refuses addon messages with a
-- broken one (send result 9), so it goes too.
local function Clean(str) return (str:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[~%^\r\n:,|]", " ")) end

-- Cut to at most n bytes without splitting a multi-byte character (a split
-- one makes the whole message invalid).
local function CutUTF8(str, n)
    if #str <= n then return str end
    local cut = n
    while cut > 0 do
        local b = str:byte(cut + 1)
        if not b or b < 0x80 or b >= 0xC0 then break end -- next byte starts a character
        cut = cut - 1
    end
    return str:sub(1, cut)
end

local function QuestParts(q)
    local names, prog = {}, {}
    for _, o in ipairs(q.objectives or {}) do
        if type(o.text) == "string" and not IsSecret(o.text) and o.text ~= "" then
            local name, count = SplitObjective(o.text)
            names[#names + 1] = Clean(name)
            prog[#prog + 1] = count or (o.finished and "+" or "-")
        end
    end
    local n = table.concat(names, "~")
    n = CutUTF8(n, 200)
    return n, table.concat(prog, ",")
end

-- Pack "Xid:payload" chunks into as few messages as fit.
local function Pack(kind, chunks)
    local msgs, cur = {}, kind
    for _, chunk in ipairs(chunks) do
        if #cur > 1 and #cur + #chunk + 1 > 245 then msgs[#msgs + 1] = cur; cur = kind end
        cur = cur .. (#cur > 1 and "^" or "") .. chunk
    end
    if #cur > 1 then msgs[#msgs + 1] = cur end
    return msgs
end

-- Progress for every quest in your log (not only ones on the map), names
-- only when new or asked for.
local function ObjectiveMessages(force)
    local nameChunks, progChunks, keep = {}, {}, {}
    for _, q in ipairs(ns.quests or {}) do
        if not q.complete then
            local id = q.questID
            keep[id] = true
            local names, prog = QuestParts(q)
            if names ~= "" then
                if force or namesRequested[id] or sentNames[id] ~= names then
                    sentNames[id] = names
                    nameChunks[#nameChunks + 1] = id .. ":" .. names
                end
                if force or sentProgress[id] ~= prog then
                    sentProgress[id] = prog
                    progChunks[#progChunks + 1] = id .. ":" .. prog
                end
            end
        end
    end
    wipe(namesRequested)
    for id in pairs(sentNames) do if not keep[id] then sentNames[id] = nil; sentProgress[id] = nil end end
    local msgs = Pack("N", nameChunks) -- names first, so progress always has something to attach to
    for _, m in ipairs(Pack("P", progChunks)) do msgs[#msgs + 1] = m end
    return msgs
end

local function SendSnapshot()
    sendQueued = false
    if not Enabled() or not InParty() then return end
    local force = forceNext
    forceNext = false
    local entries = BuildEntries()
    local sig = table.concat(entries, ";")
    local objMsgs = ObjectiveMessages(force)
    if sig == lastSent and not force then
        for _, m in ipairs(objMsgs) do Send(m) end
        return
    end
    lastSent = sig
    seq = (seq % 999) + 1
    local _, myClass = UnitClass("player")
    local msgs = { "S" .. seq .. ":" .. ((myClass and not IsSecret(myClass)) and myClass or "") .. ":" .. Token() }
    local head = "D" .. seq .. ":"
    local cur = head
    for _, e in ipairs(entries) do
        if #cur + #e + 1 > 240 then msgs[#msgs + 1] = cur; cur = head end
        cur = cur .. e .. ";"
    end
    if cur ~= head then msgs[#msgs + 1] = cur end
    msgs[#msgs + 1] = "E" .. seq
    for _, m in ipairs(objMsgs) do msgs[#msgs + 1] = m end
    stats.sent, stats.sentAt = #entries, GetTime()
    for _, m in ipairs(msgs) do Send(m) end
end

local function QueueSend(force)
    if force then forceNext = true end
    if sendQueued then return end
    sendQueued = true
    C_Timer.After(2, function() ns.Safe("party quests", SendSnapshot) end)
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
local members = {}  -- short name -> { quests = { [id] = {mapID,x,y,type} }, building = {...}, seq }

-- Does this party member run QuestLite? On Forever a sender's name can be
-- longer than what the party frame gives addons ("Svp Reborn" vs "Svp"), so
-- a name that matches up to a space counts as the same person.
local function SyncedAs(name)
    if not name then return end
    if stats.from[name] then return name end
    for k in pairs(stats.from) do
        if k:sub(1, #name + 1) == name .. " " or name:sub(1, #k + 1) == k .. " " then return k end
    end
end

-- Is this sender still in our party? Messages only arrive over the group
-- channel, so we only need this to drop people who have left. Names on
-- Forever can contain spaces and party unit names can be hidden from addons,
-- so ask the game by name and only treat a clear "no" as gone.
local function StillInParty(name)
    if not InParty() then return false end
    if UnitInParty then
        local ok, inParty = pcall(UnitInParty, name)
        if ok and type(inParty) == "boolean" and not IsSecret(inParty) then return inParty end
    end
    return true
end

local QueueDraw

local function OnMessage(text, sender)
    if not sender or IsSecret(sender) or IsSecret(text) then stats.secret = true return end
    local name = Ambiguate and Ambiguate(sender, "short") or sender:match("^[^-]+")
    if selfNames[name] then return end
    local me = UnitName("player")
    if me and not IsSecret(me) and name == me then return end
    if text:sub(1, 1) == "S" and text:find(":" .. Token(), 1, true) then -- our own snapshot came back
        selfNames[name] = true
        members[name] = nil
        stats.from[name] = nil
        return
    end
    if not InParty() then return end
    local kind = text:sub(1, 1)
    if kind == "R" then
        QueueSend(true)
        return
    end
    local m = members[name] or { quests = {} }
    members[name] = m
    if kind == "S" then
        local sq, class = text:match("^S(%d+):?(%u*)")
        m.seq, m.building = sq or text:sub(2), {}
        if class and class ~= "" then m.class = class end
    elseif kind == "D" then
        local s, body = text:match("^D(%d+):(.*)$")
        if s ~= m.seq or not m.building then return end
        for id, map, x, y, t in body:gmatch("(%d+),(%d+),(%d+),(%d+),(%a);") do
            m.building[tonumber(id)] = { mapID = tonumber(map), x = tonumber(x) / 1000, y = tonumber(y) / 1000, t = t }
        end
    elseif kind == "N" then -- objective names (sent once per quest)
        m.names = m.names or {}
        for chunk in text:sub(2):gmatch("[^%^]+") do
            local id, body = chunk:match("^(%d+):(.*)$")
            if id then
                local list = {}
                for part in body:gmatch("[^~]+") do list[#list + 1] = part end
                m.names[tonumber(id)] = list
            end
        end
        if ns.RefreshPartyTooltip then ns.RefreshPartyTooltip() end
    elseif kind == "P" then -- progress numbers
        m.prog = m.prog or {}
        local missingNames = {}
        for chunk in text:sub(2):gmatch("[^%^]+") do
            local id, body = chunk:match("^(%d+):(.*)$")
            if id then
                id = tonumber(id)
                local list = {}
                for part in (body .. ","):gmatch("([^,]*),") do list[#list + 1] = part end
                m.prog[id] = list
                if not (m.names and m.names[id]) then missingNames[#missingNames + 1] = id end
            end
        end
        -- Missed the names (joined late, message lost)? Ask once in a while.
        if #missingNames > 0 and (not m.askedAt or GetTime() - m.askedAt > 20) then
            m.askedAt = GetTime()
            Send("Q" .. table.concat(missingNames, ","))
        end
        if ns.RefreshPartyTooltip then ns.RefreshPartyTooltip() end
    elseif kind == "Q" then -- someone asks for names of these quests
        for id in text:sub(2):gmatch("%d+") do namesRequested[tonumber(id)] = true end
        QueueSend(false)
    elseif kind == "E" then
        if text:sub(2) == m.seq and m.building then
            m.quests, m.building = m.building, nil
            local n = 0
            for _ in pairs(m.quests) do n = n + 1 end
            stats.from[name] = { count = n, at = GetTime() }
            QueueDraw()
        end
    end
end

local function DropGoneMembers()
    for name in pairs(members) do
        if not StillInParty(name) then members[name] = nil; stats.from[name] = nil end
    end
end

---------------------------------------------------------------------------
-- Party members without QuestLite: the game still tells us which quests they
-- have (C_QuestLog.IsUnitOnQuest), so we ask about every quest QuestLite knows
-- and pin them where most of the objectives are (or the turn-in, for quests
-- with nothing to kill or collect). No progress: only QuestLite can share that.
---------------------------------------------------------------------------
local seen = {} -- name -> { class, quests = { [id] = loc } }
local spotCache = {}
local function QuestSpot(id)
    local c = spotCache[id]
    if c ~= nil then return c or nil end
    if not QuestLiteObjPos then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if load then pcall(load, "QuestLite_Text") end
    end
    local p = QuestLiteObjPos and QuestLiteObjPos[id]
    if p then
        c = { mapID = p[1], x = p[2] / 1000, y = p[3] / 1000, t = "o" }
    else
        local str = ns.StartsData and ns.StartsData.Ends and ns.StartsData.Ends[id]
        local v = {}
        for n in (str or ""):gmatch("[^,]+") do v[#v + 1] = tonumber(n) end
        if v[2] and v[3] and v[4] then c = { mapID = v[2], x = v[3] / 1000, y = v[4] / 1000, t = "c" } end
    end
    spotCache[id] = c or false
    return c
end

local scanStats = { runs = 0 }
-- The game only reports a party member's quests while they're in your zone, so
-- what we learn is remembered (across /reload too) and their pins stay after
-- you split up; the next time you're together the list refreshes.
local restored = false
local function Saved()
    if not ns.db then return {} end
    ns.db.partySeen = ns.db.partySeen or {}
    return ns.db.partySeen
end
local function Remember(name, entry)
    local ids = {}
    for id in pairs(entry.quests) do ids[#ids + 1] = id end
    Saved()[name] = { class = entry.class, at = entry.at, ids = table.concat(ids, ",") }
end
local function Restore(name)
    local sv = Saved()[name]
    if not sv then return end
    local list = {}
    for idText in (sv.ids or ""):gmatch("%d+") do
        local id = tonumber(idText)
        local loc = QuestSpot(id)
        if loc then list[id] = loc end
    end
    return { class = sv.class, quests = list, sig = sv.ids, at = sv.at }
end

-- Asking the game about every quest for every party member is a few thousand
-- calls: in the background it runs in slices across frames so it never hitches.
local SLICE = 600
local scanYield -- set while a background scan runs
local function ScanUnsyncedNow()
    scanStats.runs, scanStats.at = scanStats.runs + 1, GetTime()
    scanStats.members = {}
    if not (Enabled() and InParty()) then
        scanStats.skipped = not Enabled() and "party quests are off" or "not in a party"
        if next(seen) then wipe(seen); QueueDraw() end
        if ns.db and not InParty() then ns.db.partySeen = nil end
        return
    end
    scanStats.skipped = nil
    local D = ns.StartsData
    local changed, present = false, {}
    for i = 1, GetNumSubgroupMembers() do
        local unit = "party" .. i
        local name = UnitName(unit)
        local st = { unit = unit, name = name and not IsSecret(name) and name or "?" }
        scanStats.members[#scanStats.members + 1] = st
        if name and not IsSecret(name) then
            present[name] = true
            if not restored and not seen[name] and not SyncedAs(name) then
                seen[name] = Restore(name)
                if seen[name] then changed = true end
            end
        end
        if not name or IsSecret(name) then st.why = "name hidden by the game"
        elseif SyncedAs(name) then st.why = "runs QuestLite (synced)"
        elseif selfNames[name] then st.why = "that's you"
        elseif not UnitIsConnected(unit) then st.why = "offline (keeping what we last saw)" end
        if name and not IsSecret(name) and UnitIsConnected(unit) then
            if SyncedAs(name) then
                if seen[name] then seen[name] = nil; Saved()[name] = nil; changed = true end
            elseif not selfNames[name] then -- they don't sync: ask the game
                local _, class = UnitClass(unit)
                local list = {}
                st.found, st.located, st.errors = 0, 0, 0
                local n = 0
                for qid in pairs(D and D.Quests or {}) do
                    n = n + 1
                    if scanYield and n % SLICE == 0 then scanYield() end
                    local ok, on = pcall(C_QuestLog.IsUnitOnQuest, unit, qid)
                    if not ok then st.errors = st.errors + 1 end
                    if ok and on == true then
                        st.found = st.found + 1
                        local loc = QuestSpot(qid)
                        if loc then list[qid] = loc; st.located = st.located + 1 end
                    end
                end
                local old = seen[name]
                if st.found == 0 and old then
                    -- out of range (another zone): keep what we saw last time
                    st.kept = old.at
                else
                    local sig = {}
                    for id in pairs(list) do sig[#sig + 1] = id end
                    table.sort(sig)
                    sig = table.concat(sig, ",")
                    if not old or old.sig ~= sig then changed = true end
                    seen[name] = { class = class and not IsSecret(class) and class or nil, quests = list, sig = sig, at = time() }
                    Remember(name, seen[name])
                end
            elseif seen[name] then
                seen[name] = nil; Saved()[name] = nil; changed = true -- they started syncing
            end
        end
    end
    restored = true
    for name in pairs(seen) do if not present[name] then seen[name] = nil; Saved()[name] = nil; changed = true end end
    for name in pairs(Saved()) do if not present[name] then Saved()[name] = nil end end
    if changed then QueueDraw() end
end

local function Ago(at)
    local s = math.max(0, time() - (at or time()))
    if s < 90 then return "just now" end
    if s < 5400 then return math.floor(s / 60 + 0.5) .. " min ago" end
    return math.floor(s / 3600 + 0.5) .. " h ago"
end
-- Background version: one slice per frame; a scan asked for while one runs
-- starts again once it's done.
local scanRunning, scanAgain = false, false
local function ScanUnsynced()
    if scanRunning then scanAgain = true; return end
    scanRunning = true
    local co = coroutine.create(function()
        scanYield = coroutine.yield
        ScanUnsyncedNow()
    end)
    local function Step()
        local ok, err = coroutine.resume(co)
        if not ok then
            scanYield, scanRunning = nil, false
            ns.Safe("party scan", error, err, 0)
            return
        end
        if coroutine.status(co) == "dead" then
            scanYield, scanRunning = nil, false
            if scanAgain then scanAgain = false; C_Timer.After(0.5, function() ns.Safe("party scan", ScanUnsynced) end) end
        else
            C_Timer.After(0, Step)
        end
    end
    Step()
end
ns.ScanUnsyncedParty = ScanUnsynced

-- /ql scan: run it now and say what happened, step by step.
function ns.PartyScanReport()
    if not scanRunning then ScanUnsyncedNow() end -- /ql scan: all at once, then report
    local out = {}
    if scanStats.skipped then out[1] = "party scan skipped: " .. scanStats.skipped; return out end
    out[1] = ("party scan: %d party member%s, objective spots %s"):format(#scanStats.members, #scanStats.members == 1 and "" or "s",
        QuestLiteObjPos and "loaded" or "|cffff4444not loaded (update the QuestLite_Text folder too)|r")
    for _, st in ipairs(scanStats.members) do
        if st.why then
            out[#out + 1] = ("  %s: skipped, %s"):format(st.name, st.why)
        else
            if st.kept then
                out[#out + 1] = ("  %s: not in your zone, so the game says nothing; showing what we saw %s"):format(st.name, Ago(st.kept))
            else
                out[#out + 1] = ("  %s: %d quests found, %d with a spot on the map%s"):format(st.name, st.found or 0, st.located or 0,
                    (st.errors or 0) > 0 and (" (" .. st.errors .. " lookups failed)") or "")
            end
        end
    end
    out[#out + 1] = ("  party pins drawn: %d (quests you also have don't get one)"):format(ns.partyPinCount or 0)
    return out
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local pool, active = {}, {}
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local SIZE = 18

local function Circle(pin, layer, sub, inset)
    local tex = pin:CreateTexture(nil, layer, nil, sub)
    tex:SetPoint("TOPLEFT", inset, -inset)
    tex:SetPoint("BOTTOMRIGHT", -inset, inset)
    local mask = pin:CreateMaskTexture()
    mask:SetAllPoints(tex)
    mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    tex:AddMaskTexture(mask)
    return tex
end

local function Title(id)
    local t = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)
    if t and not IsSecret(t) and t ~= "" then return t end
    local q = ns.StartsData and ns.StartsData.Quests and ns.StartsData.Quests[id]
    return q and q[1] or ("Quest " .. id)
end

-- { {text = "Feed Satchel: 4/6", done = false}, ... } from names + progress
local function MemberObjectives(m, questID)
    local names = m and m.names and m.names[questID]
    local prog = m and m.prog and m.prog[questID]
    if not (names and prog) then return nil end
    local out = {}
    for i, name in ipairs(names) do
        local p = prog[i] or ""
        local have, need = p:match("^(%d+)/(%d+)$")
        if have then
            out[#out + 1] = { text = name .. ": " .. p, done = tonumber(have) >= tonumber(need), have = have, need = need, name = name }
        else
            out[#out + 1] = { text = name, done = p == "+", name = name }
        end
    end
    return out
end

local hovered, hoverShift
local function Fill(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    -- title with the quest's level, colored like your own quests
    local q = ns.StartsData and ns.StartsData.Quests and ns.StartsData.Quests[self.questID]
    local level = q and q[2]
    local c = level and level > 0 and ns.DifficultyColor and ns.DifficultyColor({ level = level })
    GameTooltip:SetText((level and level > 0 and ("[" .. level .. "] ") or "") .. Title(self.questID),
        c and c.r or 1, c and c.g or 0.82, c and c.b or 0)
    hoverShift = IsShiftKeyDown() and true or false
    -- what the quest asks for, from QuestLite's bundled quest text
    if not QuestLiteObjectiveText then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if load then pcall(load, "QuestLite_Text") end
    end
    local objective = QuestLiteObjectiveText and QuestLiteObjectiveText[self.questID]
    if type(objective) == "string" and objective ~= "" then
        local me = UnitName("player")
        if me and not IsSecret(me) then objective = objective:gsub("%$[Nn]", me) end
        GameTooltip:AddLine(objective, 0.85, 0.85, 0.85, true)
        GameTooltip:AddLine(" ")
    end
    local anySynced, anyUnsynced = false, false
    for _, who in ipairs(self.who) do
        if who.unsynced then
            anyUnsynced = true
            local sd = seen[who.name]
            local right = (sd and sd.at and time() - sd.at > 90) and ("seen " .. Ago(sd.at)) or ""
            GameTooltip:AddDoubleLine(who.colored, right, 1, 1, 1, 0.6, 0.6, 0.6)
        else
            anySynced = true
            local lines = MemberObjectives(members[who.name], self.questID)
            local done, total = 0, 0
            for _, l in ipairs(lines or {}) do total = total + 1; if l.done then done = done + 1 end end
            local right = total > 0 and (done == total and "|cff40ff40ready to turn in|r" or ("%d/%d done"):format(done, total)) or ""
            GameTooltip:AddDoubleLine(who.colored, right, 1, 1, 1, 0.8, 0.8, 0.8)
            if lines then
                for _, l in ipairs(lines) do
                    if l.done then GameTooltip:AddLine("   " .. l.text, 0.45, 0.75, 0.45)
                    else GameTooltip:AddLine("   " .. l.text, 0.9, 0.9, 0.9) end
                end
            end
        end
    end
    -- one quiet footer line
    local extra = {}
    if anyUnsynced and not anySynced then extra[#extra + 1] = "no QuestLite progress" end
    GameTooltip:AddLine("|cff4da6ffParty quest|r" .. (#extra > 0 and ("|cff808080  ·  " .. table.concat(extra, "  ·  ") .. "|r") or ""), 1, 1, 1)
    GameTooltip:Show()
end

local function OnEnter(self)
    hovered = self
    ns.Safe("party tooltip", Fill, self)
end

local function OnLeave()
    hovered = nil
    GameTooltip:Hide()
end

-- Shift pressed/released while hovering, or new progress arrived: redraw it.
function ns.RefreshPartyTooltip()
    if hovered and hovered:IsShown() and GameTooltip:IsOwned(hovered) then ns.Safe("party tooltip", Fill, hovered) end
end
local shiftWatch = CreateFrame("Frame")
shiftWatch:SetScript("OnUpdate", function()
    if not hovered then return end
    if not hovered:IsShown() or not GameTooltip:IsOwned(hovered) then hovered = nil; return end
    if (IsShiftKeyDown() and true or false) ~= hoverShift then ns.RefreshPartyTooltip() end
end)

local function SetClassLook(pin, class)
    local c = class and not IsSecret(class) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then pin.ring:SetColorTexture(c.r, c.g, c.b, 1) else pin.ring:SetColorTexture(0.6, 0.6, 0.6, 1) end
    if class and not IsSecret(class) then
        pin.icon:SetTexture("Interface\\Icons\\ClassIcon_" .. class:sub(1, 1) .. class:sub(2):lower())
    else
        pin.icon:SetTexture("Interface\\Icons\\INV_Misc_GroupNeedMore")
    end
    pin.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end

local function Acquire()
    local pin = table.remove(pool)
    if not pin then
        pin = CreateFrame("Button", nil, UIParent)
        pin:SetSize(SIZE, SIZE)
        pin.ring = Circle(pin, "BACKGROUND", 0, 0)
        pin.backing = Circle(pin, "BACKGROUND", 1, 2)
        pin.backing:SetColorTexture(0, 0, 0, 0.9)
        pin.icon = Circle(pin, "ARTWORK", 0, 3)
        pin:SetScript("OnEnter", OnEnter)
        pin:SetScript("OnLeave", OnLeave)
        if ns.LiftForOpenMap then pin:SetScript("OnShow", ns.LiftForOpenMap) end
        pin:Hide()
    end
    active[pin] = true
    return pin
end

local miniPool, miniActive = {}, {}
local function AcquireMini()
    local pin = table.remove(miniPool)
    if not pin then
        pin = CreateFrame("Button", nil, UIParent)
        pin:SetSize(13, 13)
        pin.ring = Circle(pin, "BACKGROUND", 0, 0)
        pin.backing = Circle(pin, "BACKGROUND", 1, 1.5)
        pin.backing:SetColorTexture(0, 0, 0, 0.9)
        pin.icon = Circle(pin, "ARTWORK", 0, 2)
        pin:SetScript("OnEnter", OnEnter)
        pin:SetScript("OnLeave", OnLeave)
        pin:Hide()
    end
    miniActive[pin] = true
    return pin
end

local function Clear()
    HBDPins:RemoveAllWorldMapIcons(REF)
    HBDPins:RemoveAllMinimapIcons(REF)
    for pin in pairs(active) do pin:Hide(); pool[#pool + 1] = pin end
    for pin in pairs(miniActive) do pin:Hide(); miniPool[#miniPool + 1] = pin end
    wipe(active); wipe(miniActive)
end

function ns.PartyDebug()
    local out = {}
    local inParty = InParty()
    out[1] = ("party quests: %s | in party: %s (%s) | sent %d quests %s%s"):format(
        Enabled() and "on" or "off", inParty and "yes" or "no", Channel(), stats.sent,
        stats.sentAt and ("%ds ago"):format(GetTime() - stats.sentAt) or "never",
        stats.failed and (" |cffff4444(%d sends failed, last code %s)|r"):format(stats.failedCount or 1, stats.failed) or "")
        .. ((stats.throttled or 0) > 0 and (" |cffffcc00(slowed by the game " .. stats.throttled .. "x, all retried)|r") or "")
    local any = false
    for name, st in pairs(stats.from) do
        any = true
        out[#out + 1] = ("  from %s: %d quests, %ds ago"):format(name, st.count, GetTime() - st.at)
    end
    if not any then out[#out + 1] = "  nothing received from party members yet (they need the same QuestLite version)" end
    if stats.secret then out[#out + 1] = "  some party data was hidden by the game" end
    for name, sd in pairs(seen) do
        if not SyncedAs(name) then
            local n = 0
            for _ in pairs(sd.quests) do n = n + 1 end
            out[#out + 1] = ("  %s has no QuestLite: %d of their quests found through the game"):format(name, n)
        end
    end
    out[#out + 1] = ("  party pins drawn: %d"):format(ns.partyPinCount or 0)
    return out
end

local lastSig
local partyQuestMap = {} -- questID -> { colored names } (what the pins show)
-- Party members' quests you don't have, for nameplates and mob tooltips.
function ns.PartyQuestMap() return partyQuestMap end
local function Draw()
    DropGoneMembers()
    -- questID -> list of { name, colored, t, loc }
    local byQuest, order, parts = {}, {}, {}
    if Enabled() and InParty() then
        local names = {}
        for name in pairs(members) do names[#names + 1] = name end
        table.sort(names)
        for name in pairs(seen) do if not members[name] and not SyncedAs(name) then names[#names + 1] = name end end
        table.sort(names)
        for _, name in ipairs(names) do
            local src = members[name] or seen[name]
            local unsynced = not members[name]
            local class = src.class
            local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
            for id, l in pairs(src.quests) do
                -- objectives you don't have; never turn-ins
                if l.t ~= "c" and not (ns.questByID and ns.questByID[id]) then
                    if not byQuest[id] then byQuest[id] = {}; order[#order + 1] = id end
                    table.insert(byQuest[id], { name = name, t = l.t, loc = l, color = c, class = class, unsynced = unsynced,
                        colored = c and ("|c" .. c.colorStr .. name .. "|r") or name })
                    parts[#parts + 1] = ("%s:%d:%d:%.3f:%.3f:%s"):format(name, id, l.mapID, l.x, l.y, l.t)
                end
            end
        end
    end
    table.sort(parts)
    parts[#parts + 1] = tostring(ns.db and ns.db.minimap)
    local sig = table.concat(parts, "|")
    if sig == lastSig then return end
    lastSig = sig
    -- party quests changed: nameplates re-check their mobs
    partyQuestMap = {}
    for _, id in ipairs(order) do
        local names = {}
        for _, w in ipairs(byQuest[id]) do names[#names + 1] = w.colored end
        partyQuestMap[id] = names
    end
    if ns.OnPartyQuestsChanged then ns.Safe("party mobs", ns.OnPartyQuestsChanged) end
    Clear()
    for _, id in ipairs(order) do
        local who = byQuest[id]
        local first = who[1]
        local pin = Acquire()
        pin.questID, pin.who = id, who
        SetClassLook(pin, first.class)
        pin:SetAlpha(0.9) -- a touch softer than your own pins
        HBDPins:AddWorldMapIconMap(REF, pin, first.loc.mapID, first.loc.x, first.loc.y, HBD_PINS_WORLDMAP_SHOW_CONTINENT)
        if ns.db.minimap then
            local mini = AcquireMini()
            mini.questID, mini.who = id, who
            SetClassLook(mini, first.class)
            mini:SetAlpha(0.9)
            HBDPins:AddMinimapIconMap(REF, mini, first.loc.mapID, first.loc.x, first.loc.y, true, false)
        end
    end
    ns.partyPinCount = #order
end

local drawQueued = false
QueueDraw = function()
    if drawQueued then return end
    drawQueued = true
    C_Timer.After(0.5, function()
        drawQueued = false
        ns.Safe("party quests", Draw)
    end)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("GROUP_ROSTER_UPDATE")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
local wasInParty = false
f:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        if C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, text, channel, sender = ...
        if prefix == PREFIX and Enabled() then
            ns.Safe("party quests", OnMessage, text, sender)
        end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        QueueSend(false) -- your quest locations follow the continent you're on
    else -- roster change or zoning: share ours, ask for theirs
        local now = InParty()
        if now and Enabled() then
            if not wasInParty or event == "GROUP_ROSTER_UPDATE" then
                Send("R")
                QueueSend(true)
            end
        end
        wasInParty = now
        QueueDraw()
    end
end)

-- Scan non-QuestLite members: a few seconds after the group changes (synced
-- members answer first), when a party member's quest log changes, and every
-- 20 seconds as a fallback.
local scanQueued = false
local function QueueScan(delay)
    if scanQueued then return end
    scanQueued = true
    C_Timer.After(delay or 3, function()
        scanQueued = false
        ns.Safe("party scan", ScanUnsynced)
    end)
end
local scanEvents = CreateFrame("Frame")
scanEvents:RegisterEvent("GROUP_ROSTER_UPDATE")
scanEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(scanEvents.RegisterEvent, scanEvents, "UNIT_QUEST_LOG_CHANGED")
scanEvents:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_QUEST_LOG_CHANGED" then
        if type(unit) == "string" and unit:find("^party") then QueueScan(1) end
    else
        QueueScan(6)
    end
end)
if C_Timer.NewTicker then C_Timer.NewTicker(20, function() if InParty() then QueueScan(0) end end) end

-- Our quests or their locations changed: share; your own log changed: redraw
-- (a quest you just picked up stops showing as a party pin).
ns.onRebuild[#ns.onRebuild + 1] = function()
    QueueSend(false)
    QueueDraw()
end

---------------------------------------------------------------------------
-- Party loot hint: item tooltips say which party members still need the item
-- for a quest (from the objective progress they share, e.g. "Feed Satchel: 3/6").
---------------------------------------------------------------------------
local function Escape(s) return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end

function ns.PartyNeedsItem(itemName)
    local out = {}
    if not (itemName and itemName ~= "" and not IsSecret(itemName)) then return out end
    local pattern = "^" .. Escape(itemName) .. ":%s*(%d+)%s*/%s*(%d+)"
    for name, m in pairs(members) do
        for questID in pairs(m.prog or {}) do
            for _, l in ipairs(MemberObjectives(m, questID) or {}) do
                if l.have and not l.done and l.name == itemName then
                    local c = m.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[m.class]
                    out[#out + 1] = { name = name, have = l.have, need = l.need,
                        colored = c and ("|c" .. c.colorStr .. name .. "|r") or name }
                end
            end
        end
    end
    return out
end

if TooltipDataProcessor and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
        ns.Safe("party loot hint", function()
            if not (Enabled() and ns.db.partyLootHint and InParty()) then return end
            local id = data and data.id
            if type(id) ~= "number" or IsSecret(id) then return end
            local itemName = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id))
            for _, who in ipairs(ns.PartyNeedsItem(itemName)) do
                tt:AddLine(("%s needs this (%s/%s)"):format(who.colored, who.have, who.need), 1, 0.82, 0)
            end
        end)
    end)
end

-- A synced party member's progress on a quest, as one short line
-- ("Hyena Hide: 4/6, Mottled Boar: 2/8"), or "ready to turn in". nil if they
-- don't run QuestLite (or haven't sent this quest).
function ns.PartyMemberProgress(name, questID)
    local m = members[name]
    local objs = m and MemberObjectives(m, questID)
    if not objs or #objs == 0 then return nil end
    local parts, allDone = {}, true
    for _, o in ipairs(objs) do
        if not o.done then allDone = false end
        parts[#parts + 1] = o.done and ("|cff808080" .. o.text .. "|r") or o.text
    end
    if allDone then return "|cff40ff40ready to turn in|r" end
    return table.concat(parts, ", ")
end

-- For the window's Party tab.
function ns.PartyStatus()
    local list = {}
    for name, st in pairs(stats.from) do
        local m = members[name]
        local c = m and m.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[m.class]
        list[#list + 1] = { colored = c and ("|c" .. c.colorStr .. name .. "|r") or name, count = st.count,
            ago = math.floor(GetTime() - st.at) }
    end
    for name, sd in pairs(seen) do
        if not SyncedAs(name) then
            local c = sd.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[sd.class]
            local n = 0
            for _ in pairs(sd.quests) do n = n + 1 end
            list[#list + 1] = { colored = c and ("|c" .. c.colorStr .. name .. "|r") or name, count = n, unsynced = true,
                seenAgo = sd.at and time() - sd.at > 90 and Ago(sd.at) or nil }
        end
    end
    table.sort(list, function(a, b) return a.colored < b.colored end)
    return {
        enabled = Enabled() and true or false, inParty = InParty() and true or false,
        sent = stats.sent or 0, sentAgo = stats.sentAt and math.floor(GetTime() - stats.sentAt) or nil,
        throttled = stats.throttled or 0,
        -- only recent failures: one bad message an hour ago isn't news
        failed = stats.failedAt and GetTime() - stats.failedAt < 300 and (stats.failedCount or 1) or nil, members = list,
    }
end
