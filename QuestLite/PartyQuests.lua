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
--   O<id>:+text~-text^<id>:... objective progress (+ done, - not yet), several
--                              quests per message; only quests whose progress changed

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

local lastObj = {} -- questID -> objective text last sent

local function ObjString(q)
    local parts = {}
    for _, o in ipairs(q.objectives or {}) do
        if type(o.text) == "string" and not IsSecret(o.text) and o.text ~= "" then
            parts[#parts + 1] = (o.finished and "+" or "-") .. o.text:gsub("[~\r\n]", " ")
        end
    end
    local str = table.concat(parts, "~")
    if #str > 235 then str = str:sub(1, 235) end
    return str
end

-- Progress for each quest we share, only where it changed (or everything on request).
local function ObjectiveMessages(force)
    local out, keep = {}, {}
    for _, q in ipairs(ns.quests or {}) do
        if ns.questLoc and ns.questLoc[q.questID] and not q.complete then
            keep[q.questID] = true
            local str = ObjString(q)
            if force or lastObj[q.questID] ~= str then
                lastObj[q.questID] = str
                out[#out + 1] = q.questID .. ":" .. str
            end
        end
    end
    for id in pairs(lastObj) do if not keep[id] then lastObj[id] = nil end end
    -- several quests per message: "O" .. id:text ^ id:text ...
    local msgs, cur = {}, "O"
    for _, chunk in ipairs(out) do
        if #cur > 1 and #cur + #chunk + 1 > 245 then msgs[#msgs + 1] = cur; cur = "O" end
        cur = cur .. (#cur > 1 and "^" or "") .. chunk
    end
    if #cur > 1 then msgs[#msgs + 1] = cur end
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
    elseif kind == "O" then
        m.obj = m.obj or {}
        for chunk in text:sub(2):gmatch("[^%^]+") do
            local id, body = chunk:match("^(%d+):(.*)$")
            if id then
                local lines = {}
                for part in body:gmatch("[^~]+") do
                    lines[#lines + 1] = { done = part:sub(1, 1) == "+", text = part:sub(2) }
                end
                m.obj[tonumber(id)] = lines
            end
        end
        if ns.RefreshPartyTooltip then ns.RefreshPartyTooltip() end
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

local hovered, hoverShift
local function Fill(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(Title(self.questID), 1, 0.82, 0)
    hoverShift = IsShiftKeyDown() and true or false
    for _, who in ipairs(self.who) do
        GameTooltip:AddLine(who.colored, 1, 1, 1)
        if hoverShift then
            local m = members[who.name]
            local lines = m and m.obj and m.obj[self.questID]
            if lines and #lines > 0 then
                for _, l in ipairs(lines) do
                    if l.done then GameTooltip:AddLine("  " .. l.text, 0.4, 1, 0.4, true)
                    else GameTooltip:AddLine("  " .. l.text, 0.9, 0.9, 0.9, true) end
                end
            else
                GameTooltip:AddLine("  no progress shared yet", 0.6, 0.6, 0.6)
            end
        end
    end
    GameTooltip:AddLine("Party quest", 0.6, 0.6, 0.6)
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
        stats.failed and (" |cffff4444(send failed: " .. stats.failed .. ")|r") or "")
        .. ((stats.throttled or 0) > 0 and (" |cffffcc00(slowed by the game " .. stats.throttled .. "x, all retried)|r") or "")
    local any = false
    for name, st in pairs(stats.from) do
        any = true
        out[#out + 1] = ("  from %s: %d quests, %ds ago"):format(name, st.count, GetTime() - st.at)
    end
    if not any then out[#out + 1] = "  nothing received from party members yet (they need the same QuestLite version)" end
    if stats.secret then out[#out + 1] = "  some party data was hidden by the game" end
    out[#out + 1] = ("  party pins drawn: %d"):format(ns.partyPinCount or 0)
    return out
end

local lastSig
local function Draw()
    DropGoneMembers()
    -- questID -> list of { name, colored, t, loc }
    local byQuest, order, parts = {}, {}, {}
    if Enabled() and InParty() then
        local names = {}
        for name in pairs(members) do names[#names + 1] = name end
        table.sort(names)
        for _, name in ipairs(names) do
            local class = members[name].class
            local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
            for id, l in pairs(members[name].quests) do
                if l.t ~= "c" and not (ns.questByID and ns.questByID[id]) then -- objectives you don't have
                    if not byQuest[id] then byQuest[id] = {}; order[#order + 1] = id end
                    table.insert(byQuest[id], { name = name, t = l.t, loc = l, color = c, class = class,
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

-- Our quests or their locations changed: share; your own log changed: redraw
-- (a quest you just picked up stops showing as a party pin).
ns.onRebuild[#ns.onRebuild + 1] = function()
    QueueSend(false)
    QueueDraw()
end
