-- Quest givers ("!") on the world map, for every zone.
-- The game gives addons no quest giver data on Forever, so this uses a small
-- bundled table of quest starts (QuestStarts.lua, generated from QuestieDB's
-- Forever data; GPL-3.0) and checks each quest against your character:
-- level, race, class, faction, completed/active quests, prerequisites,
-- exclusive quests and profession skill.
-- Switched off once automatically when OneForAll is found (it draws its own
-- givers); can be turned back on by hand.

local ADDON, ns = ...

-- Horde and Alliance sometimes differ in a quest's pre-quests or chain (see
-- FactionFix in QuestStarts.lua). Applied once, when the player's faction is
-- known, before anything reads the data.
local factionFixed = false
function ns.ApplyFactionFix()
    if factionFixed then return end
    local D = ns.StartsData
    local fx = D and D.FactionFix
    if not fx then factionFixed = true; return end
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    if faction ~= "Horde" and faction ~= "Alliance" then return end -- not known yet
    factionFixed = true
    for qid, v in pairs(fx[faction == "Horde" and "H" or "A"] or {}) do
        local q = D.Quests[qid]
        if q then
            q[4] = v[1] or nil
            q[6] = v[2] or nil
            q[7] = v[3] or nil
            q[8] = v[4] or nil
        end
    end
    D.FactionFix = nil -- the other side's rows aren't needed
    if ns.QuestDataChanged then ns.QuestDataChanged() end
end
local HBDPins = LibStub and LibStub("HereBeDragons-Pins-2.0", true)
local DATA = ns.StartsData
local function IsSecret(v) return ns.IsSecret and ns.IsSecret(v) end
if not HBDPins or not DATA then return end

local REF = ADDON .. "-givers"
local SIZE = 16
local pool, active = {}, {}
local lastSig

local function Enabled() return ns.db and ns.db.questGivers end

local function ShowTrivial()
    return C_Minimap and C_Minimap.IsTrackingHiddenQuests and C_Minimap.IsTrackingHiddenQuests()
end

---------------------------------------------------------------------------
-- Availability
---------------------------------------------------------------------------
local player = {}
local function ReadPlayer()
    player.level = UnitLevel("player") or 1
    player.race = select(3, UnitRace("player"))
    player.class = select(3, UnitClass("player"))
    local f = UnitFactionGroup("player")
    player.faction = f == "Alliance" and "A" or f == "Horde" and "H" or nil
    -- Grey ("trivial") cutoff, Classic rules: quests at or below this level are grey.
    local L = player.level
    local grey = L <= 5 and 0 or L <= 39 and (L - 5 - math.floor(L / 10)) or L <= 59 and (L - 1 - math.floor(L / 5)) or (L - 9)
    player.greyBelow = grey + 1
    player.skills = {}
    if GetProfessions and GetProfessionInfo then
        for _, index in pairs({ GetProfessions() }) do
            local ok, _, _, rank, _, _, _, skillLine = pcall(GetProfessionInfo, index)
            if ok and skillLine then player.skills[skillLine] = rank or 0 end
        end
    end
end

local completed -- questID -> true
local stateDirty = true
local function RefreshState()
    ReadPlayer()
    completed = {}
    if C_QuestLog.GetAllCompletedQuestIDs then
        for _, id in ipairs(C_QuestLog.GetAllCompletedQuestIDs() or {}) do completed[id] = true end
    end
    stateDirty = false
end
local function Done(id) return completed[id] or (C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id)) end
local function OnQuest(id) return C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id) end

local function Has(list, value)
    for _, v in ipairs(list) do if v == value then return true end end
    return false
end

local function Trivial(id, level)
    -- C_QuestLog.IsQuestTrivial is unreliable for quests you don't have (it called a
    -- level 34 quest grey at 40), so use the Classic grey level instead.
    return level and level > 0 and level < player.greyBelow or false
end

local function QName(id)
    local t = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)
    if not t or t == "" or (ns.IsSecret and ns.IsSecret(t)) then t = DATA.Quests[id] and DATA.Quests[id][1] end
    if not t and ns.ChainName then t = ns.ChainName(id) end
    return t and ('"' .. t .. '"') or ("quest " .. id)
end

-- returns available, trivial, reason (why it's hidden, in plain words)
-- Quests whose only givers stand in the other faction's capital (no race
-- flag in the data, but you can't walk in and take them).
local CAPITAL = { [1453] = "A", [1455] = "A", [1457] = "A", [1454] = "H", [1456] = "H", [1458] = "H" }
local enemyOnly -- questID -> "A"/"H" when every start is in that side's capital
local function EnemyCapitalOnly(id)
    if not enemyOnly then
        enemyOnly = {}
        local side = {}
        for mapID, entries in pairs(DATA.Starts) do
            local c = CAPITAL[mapID]
            for i = 1, #entries, 3 do
                local qid = entries[i]
                if side[qid] == nil then side[qid] = c or false
                elseif side[qid] ~= c then side[qid] = false end
            end
        end
        for qid, c in pairs(side) do if c then enemyOnly[qid] = c end end
    end
    local c = enemyOnly[id]
    return c and player.faction and c ~= player.faction
end
ns.ResetCapitalCheck = function() enemyOnly = nil end

local function Available(id)
    local q = DATA.Quests[id]
    if not q then return false, false, "not in QuestLite's data" end
    local _, level, minLevel, races, classes, preGroup, preSingle, exclusive, skill, maxLevel, faction, repeatable = unpack(q, 1, 12)
    if OnQuest(id) then return false, false, "already in your quest log" end
    if Done(id) and not repeatable then return false, false, "already completed" end
    if player.level < (minLevel or 0) then return false, false, "requires level " .. minLevel end
    if maxLevel and player.level > maxLevel then return false, false, "only up to level " .. maxLevel end
    if races and not Has(races, player.race) then return false, false, "not for your race" end
    if classes and not Has(classes, player.class) then return false, false, "not for your class" end
    if faction and player.faction and faction ~= player.faction then return false, false, "other faction" end
    if EnemyCapitalOnly(id) then return false, false, "other faction" end
    if preGroup then for _, p in ipairs(preGroup) do if not Done(p) then return false, false, "requires " .. QName(p) .. " first" end end end
    if preSingle then
        local any = false
        for _, p in ipairs(preSingle) do if Done(p) then any = true break end end
        if not any then return false, false, "requires " .. QName(preSingle[1]) .. " first" end
    end
    if exclusive then for _, e in ipairs(exclusive) do
        if Done(e) then return false, false, "not available after " .. QName(e) end
        if OnQuest(e) then return false, false, QName(e) .. " is in your quest log" end
    end end
    if skill and (player.skills[skill[1]] or -1) < (skill[2] or 0) then return false, false, "requires a profession (skill " .. (skill[2] or 0) .. ")" end
    return true, Trivial(id, level)
end

-- /ql why <questID or name>
function ns.GiverWhy(arg)
    RefreshState()
    local ids = {}
    local n = tonumber(arg)
    if n then ids[1] = n else
        local want = (arg or ""):lower()
        for id, q in pairs(DATA.Quests) do if q[1]:lower() == want then ids[#ids + 1] = id end end
    end
    if #ids == 0 then return { "no bundled quest matches \"" .. tostring(arg) .. "\"" } end
    local out = { ("you: level %d, race %s, class %s, faction %s, grey at or below level %s"):format(
        player.level, tostring(player.race), tostring(player.class), tostring(player.faction), tostring(player.greyBelow - 1)) }
    for _, id in ipairs(ids) do
        local q = DATA.Quests[id]
        local ok, trivial, reason = Available(id)
        local where = {}
        for mapID, e in pairs(DATA.Starts) do
            for i = 1, #e, 3 do if e[i] == id then where[#where + 1] = ("map %d %.1f,%.1f"):format(mapID, e[i+1] / 10, e[i+2] / 10) end end
        end
        out[#out + 1] = ("%d %s [%s]: %s (%s)"):format(id, q[1], tostring(q[2]),
            ok and (trivial and "available, low level (shown only with Trivial Quests tracking)" or "available") or ("hidden: " .. reason),
            #where > 0 and table.concat(where, "; ") or "no start location")
    end
    return out
end

---------------------------------------------------------------------------
-- Pins
---------------------------------------------------------------------------
-- Objective text lives in the load-on-demand QuestLite_Text addon, loaded on first Shift-hover.
local textTried, textError
local function ObjectiveText(id)
    if not QuestLiteObjectiveText and not textTried then
        textTried = true
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        local exists = C_AddOns and C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist("QuestLite_Text")
        if exists == false then
            textError = "QuestLite_Text folder is missing from your AddOns folder"
        elseif load then
            local ok, loaded, reason = pcall(load, "QuestLite_Text")
            if not ok then textError = tostring(loaded)
            elseif not loaded and not QuestLiteObjectiveText then
                textError = "QuestLite_Text did not load (" .. tostring(reason and (_G["ADDON_" .. reason] or reason) or "unknown") .. ")"
            end
        end
        if textError then ns.Print("objective text: " .. textError) end
    end
    local t = QuestLiteObjectiveText and QuestLiteObjectiveText[id]
    if not t then return end
    local function plain(v) if v == nil or (ns.IsSecret and ns.IsSecret(v)) then return "" end return tostring(v) end
    local name, class, race = plain(UnitName("player")), plain(UnitClass("player")), plain(UnitRace("player"))
    local sex = UnitSex and UnitSex("player")
    local female = not (ns.IsSecret and ns.IsSecret(sex)) and sex == 3
    t = t:gsub("%$[Gg]%s*([^:;]-)%s*:%s*([^;]-)%s*;", function(m, f) return female and f or m end)
    t = t:gsub("%$[Nn]", function() return name end)
    t = t:gsub("%$[Cc]", function() return class end)
    t = t:gsub("%$[Rr]", function() return race end)
    t = t:gsub("%$[Bb]", "\n")
    return t
end

-- Quests that start from a dropped item: the usual "!" with a small bag in the corner.
local BAG = "Interface\\Icons\\INV_Misc_Bag_08"
local bags = {} -- pin -> its bag texture
local function SetDropBadge(pin, on)
    local bag = bags[pin]
    if on and not bag then
        bag = pin:CreateTexture(nil, "OVERLAY")
        local w = pin:GetWidth() or SIZE
        bag:SetSize(w * 0.6, w * 0.6)
        bag:SetPoint("BOTTOMRIGHT", pin, "BOTTOMRIGHT", 3, -3)
        bag:SetTexture(BAG)
        bag:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        bags[pin] = bag
    end
    if bag then bag:SetShown(on and true or false) end
end
ns.GiverPinHasBag = function(pin) return bags[pin] ~= nil and bags[pin]:IsShown() end

local hovered, shiftShown
local function FillDrop(self)
    local q = QuestLiteDropQuests and QuestLiteDropQuests[self.questID]
    if not q then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local c = ns.DifficultyColor({ level = q[2] })
    GameTooltip:SetText(("[%d] %s"):format(q[2], q[1]), c.r, c.g, c.b)
    local item = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(q[4])) or "an item"
    GameTooltip:AddLine("|T" .. BAG .. ":0|t Starts from " .. item .. (q[10] ~= "" and (", dropped by " .. q[10]) or ", dropped by mobs around here"), 1, 0.82, 0, true)
    if ns.PlayerQuestState().level < (q[3] or 0) then GameTooltip:AddLine(("Requires level %d to start"):format(q[3]), 1, 0.3, 0.3) end
    shiftShown = IsShiftKeyDown() and true or false
    if shiftShown then
        local ok, t = pcall(ObjectiveText, self.questID)
        GameTooltip:AddLine(" ")
        if ok and t then GameTooltip:AddLine(t, 1, 1, 1, true)
        else GameTooltip:AddLine("No objective text for this quest.", 0.6, 0.6, 0.6, true) end
    end
    GameTooltip:Show()
end

local function Fill(self)
    if self.drop then return FillDrop(self) end
    local q = DATA.Quests[self.questID]
    if not q then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local c = ns.DifficultyColor({ questID = self.questID, level = q[2] })
    local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(self.questID) or q[1]
    GameTooltip:SetText(("[%d] %s"):format(q[2] or 0, title or q[1]), c.r, c.g, c.b)
    GameTooltip:AddLine("Available quest", 1, 0.82, 0)
    if self.trivial then GameTooltip:AddLine("Low level", 0.6, 0.6, 0.6) end
    if ns.AddChainLines then ns.AddChainLines(GameTooltip, self.questID) end
    shiftShown = IsShiftKeyDown() and true or false
    if shiftShown then
        local ok, t = pcall(ObjectiveText, self.questID)
        GameTooltip:AddLine(" ")
        if not ok then
            GameTooltip:AddLine("Objective text error: " .. tostring(t), 1, 0.3, 0.3, true)
            ns.Print("objective text error: " .. tostring(t))
        elseif t then GameTooltip:AddLine(t, 1, 1, 1, true)
        elseif textError then GameTooltip:AddLine(textError, 1, 0.3, 0.3, true)
        else GameTooltip:AddLine("No objective text for this quest.", 0.6, 0.6, 0.6, true) end
    end
    GameTooltip:Show()
end

-- While hovering, watch Shift directly (no reliance on key events).
local watcher = CreateFrame("Frame")
watcher:Hide()
watcher:SetScript("OnUpdate", function(w)
    if not hovered or not hovered:IsShown() or not GameTooltip:IsOwned(hovered) then
        hovered = nil; w:Hide(); return
    end
    if (IsShiftKeyDown() and true or false) ~= shiftShown then ns.Safe("giver tooltip", Fill, hovered) end
end)

local function OnEnter(self)
    hovered = self
    ns.Safe("giver tooltip", Fill, self)
    watcher:Show()
end

local function OnLeave()
    hovered = nil
    watcher:Hide()
    GameTooltip:Hide()
end

local function Acquire()
    local pin = table.remove(pool)
    if not pin then
        pin = CreateFrame("Button", nil, UIParent)
        pin:SetSize(SIZE, SIZE)
        pin.icon = pin:CreateTexture(nil, "ARTWORK")
        pin.icon:SetAllPoints()
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("QuestNormal") then
            pin.icon:SetAtlas("QuestNormal")
        else
            pin.icon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
        end
        pin:SetScript("OnEnter", OnEnter)
        pin:SetScript("OnLeave", OnLeave)
        if ns.LiftForOpenMap then pin:SetScript("OnShow", ns.LiftForOpenMap) end
        pin:Hide()
    end
    active[pin] = true
    return pin
end

-- Minimap "!" for the zone you're in (OneForAll draws its own, so not with it)
local MREF = ADDON .. "-givers-minimap"
local miniPool, miniPlaced = {}, {}
local function MiniEnabled()
    return Enabled() and ns.db.giverMinimap and not (ns.OneForAllLoaded and ns.OneForAllLoaded())
end
local function MiniAcquire()
    local pin = table.remove(miniPool)
    if not pin then
        pin = CreateFrame("Button", nil, Minimap)
        pin:SetSize(14, 14)
        pin.icon = pin:CreateTexture(nil, "ARTWORK")
        pin.icon:SetAllPoints()
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("QuestNormal") then
            pin.icon:SetAtlas("QuestNormal")
        else
            pin.icon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
        end
        pin:SetScript("OnEnter", OnEnter)
        pin:SetScript("OnLeave", OnLeave)
    end
    return pin
end
local function PlayerZone()
    local map = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if not map or IsSecret(map) then return end
    local guard = 0
    while map and guard < 5 do
        local info = C_Map.GetMapInfo(map)
        if not info then return end
        if info.mapType == (Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3) then return map end
        map = info.parentMapID
        guard = guard + 1
    end
end
local function DrawMinimap(list)
    local zone = MiniEnabled() and PlayerZone()
    local want = {}
    for _, e in ipairs(zone and list or {}) do
        if e[1] == zone then
            local key = ("%s%d:%.3f:%.3f"):format(e[6] and "d" or "", e[2], e[3], e[4])
            want[key] = true
            local pin = miniPlaced[key]
            if not pin then
                pin = MiniAcquire()
                miniPlaced[key] = pin
                HBDPins:AddMinimapIconMap(MREF, pin, e[1], e[3], e[4], true, false)
            end
            pin.questID, pin.trivial, pin.drop = e[2], e[5], e[6]
            pin.icon:SetDesaturated(e[5])
            SetDropBadge(pin, e[6])
        end
    end
    for key, pin in pairs(miniPlaced) do
        if not want[key] then
            HBDPins:RemoveMinimapIcon(MREF, pin)
            pin:Hide()
            miniPool[#miniPool + 1] = pin
            miniPlaced[key] = nil
        end
    end
end

local placed = {} -- key -> pin currently on the map
local function Clear()
    HBDPins:RemoveAllWorldMapIcons(REF)
    for pin in pairs(active) do pin:Hide(); pool[#pool + 1] = pin end
    wipe(active)
    wipe(placed)
    DrawMinimap({})
    ns.giverCount = 0
end

local function Draw()
    if not Enabled() then
        if lastSig ~= "off" then Clear(); lastSig = "off" end
        return
    end
    RefreshState()

    local showTrivial = ShowTrivial()
    local list, parts = {}, { tostring(showTrivial) }
    local status = {} -- questID -> 0 hidden, 1 available, 2 trivial
    for mapID, entries in pairs(DATA.Starts) do
        for i = 1, #entries, 3 do
            local id = entries[i]
            local s = status[id]
            if s == nil then
                local ok, trivial = Available(id)
                s = (ok and (trivial and 2 or 1)) or 0
                status[id] = s
            end
            if s == 1 or (s == 2 and showTrivial) then
                list[#list + 1] = { mapID, id, entries[i + 1] / 1000, entries[i + 2] / 1000, s == 2 }
                parts[#parts + 1] = id
            end
        end
    end
    -- quests that start from an item a mob drops: pinned where it drops ("!" with a bag)
    if ns.db.dropPins ~= false then ns.Safe("drop quest pins", function()
        if not QuestLiteDropQuests then
            local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
            if load then pcall(load, "QuestLite_Text") end
        end
        local player = ns.PlayerQuestState()
        for qid, q in pairs(QuestLiteDropQuests or {}) do
            if q[7] and q[7] > 0 and ns.DropAvailable and ns.DropAvailable(qid, q, player) then
                local trivial = Trivial(qid, q[2])
                if not trivial or showTrivial then
                    list[#list + 1] = { q[7], qid, q[8] / 1000, q[9] / 1000, trivial, true }
                    parts[#parts + 1] = "d" .. qid
                end
            end
        end
    end) end
    parts[#parts + 1] = tostring(MiniEnabled() and PlayerZone())
    local sig = table.concat(parts, ",")
    if sig == lastSig then return end -- nothing changed: no redraw, no flicker
    lastSig = sig
    ns.Safe("minimap quest givers", DrawMinimap, list)
    -- Update in place: keep pins that are still wanted, add new ones, and
    -- remove only the ones that went away (no full redraw, no blink).
    local want = {}
    ns.giverCount = 0
    for _, e in ipairs(list) do
        local key = ("%s%d:%d:%.3f:%.3f"):format(e[6] and "d" or "", e[2], e[1], e[3], e[4])
        want[key] = true
        local pin = placed[key]
        if not pin then
            pin = Acquire()
            placed[key] = pin
            -- one bad spot (a map the game can't place) must not stop the rest
            local ok, err = pcall(HBDPins.AddWorldMapIconMap, HBDPins, REF, pin, e[1], e[3], e[4], HBD_PINS_WORLDMAP_SHOW_PARENT)
            if not ok then ns.Safe("quest giver pin on map " .. tostring(e[1]), error, err, 0) end
        end
        pin.questID, pin.trivial, pin.drop = e[2], e[5], e[6]
        pin.icon:SetDesaturated(e[5])
        pcall(SetDropBadge, pin, e[6])
        ns.giverCount = ns.giverCount + 1
    end
    for key, pin in pairs(placed) do
        if not want[key] then
            HBDPins:RemoveWorldMapIcon(REF, pin)
            pin:Hide()
            active[pin] = nil
            pool[#pool + 1] = pin
            placed[key] = nil
        end
    end
end

local queued = false
local function QueueDraw()
    if queued then return end
    queued = true
    C_Timer.After(1, function()
        queued = false
        ns.Safe("quest givers", Draw)
    end)
end

-- New quests were added to the data (learned or shared): redraw givers.
function ns.QuestDataChanged()
    stateDirty = true
    QueueDraw()
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED",
                     "PLAYER_LEVEL_UP", "MINIMAP_UPDATE_TRACKING", "SKILL_LINES_CHANGED", "ZONE_CHANGED_NEW_AREA" }) do
    f:RegisterEvent(e)
end
f:SetScript("OnEvent", function() stateDirty = true; QueueDraw() end)

-- Option toggled
local lastOption
ns.onRebuild[#ns.onRebuild + 1] = function()
    local now = ns.db and (tostring(ns.db.questGivers) .. tostring(ns.db.giverMinimap) .. tostring(ns.db.dropPins))
    if now ~= lastOption then
        lastOption = now
        QueueDraw()
    end
end

---------------------------------------------------------------------------
-- NPC tooltips: quests this NPC offers you right now (Shift: objectives)
---------------------------------------------------------------------------
local function NPCFromGUID(guid)
    if not guid or (ns.IsSecret and ns.IsSecret(guid)) then return end
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
end

local unitShift
local function OnUnitTooltip(tooltip, data)
    if tooltip == GameTooltip then unitShift = nil end
    if tooltip ~= GameTooltip or not (ns.db and ns.db.tooltip) or not DATA.Givers then return end
    local guid = data and data.guid
    if not guid then
        local _, unit = tooltip:GetUnit()
        if unit and not (ns.IsSecret and ns.IsSecret(unit)) then guid = UnitGUID(unit) end
    end
    local npc = NPCFromGUID(guid) or 0
    ns.Safe("drop quests", ns.AddDropQuestLines, tooltip, npc)
    local list = DATA.Givers[npc]
    if not list then return end
    if stateDirty or not completed then RefreshState() end
    local showTrivial, shift = ShowTrivial(), IsShiftKeyDown()
    unitShift = shift and true or false
    ns.AddGiverLines(tooltip, list, shift, showTrivial)
end

-- Mobs that drop an item that starts a quest: "Drops Sharptalon's Claw,
-- starts [30] Sharptalon's Claw", if you can still take that quest.
local function Has(list, v) for _, x in ipairs(list) do if x == v then return true end end return false end
-- Can you still take a quest that starts from a dropped item?
local function DropAvailable(qid, q, player)
    if not q then return false end
    if C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(qid) then return false end
    if C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(qid) then return false end
    if q[5] and player.race and not Has(q[5], player.race) then return false end
    if q[6] and player.class and not Has(q[6], player.class) then return false end
    return true
end
ns.DropAvailable = DropAvailable

function ns.AddDropQuestLines(tooltip, npc)
    if not QuestLiteDropBy then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if load then pcall(load, "QuestLite_Text") end
    end
    local list = QuestLiteDropBy and QuestLiteDropBy[npc]
    if not list then return end
    local player = ns.PlayerQuestState()
    local first = true
    for _, qid in ipairs(list) do
        local q = QuestLiteDropQuests[qid]
        if DropAvailable(qid, q, player) then
            local item = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(q[4])) or q[1]
            local have = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(q[4]) or 0
            local line = ("|TInterface\\GossipFrame\\AvailableQuestIcon:0|t Drops %s: starts [%d] %s"):format(
                item, q[2], q[1])
            if not ns.TooltipHas(tooltip, line) then
                if first then tooltip:AddLine(" "); first = false end
                local c = ns.DifficultyColor({ level = q[2] })
                if player.level < (q[3] or 0) then c = { r = 1, g = 0.3, b = 0.3 } end
                tooltip:AddLine(line, c.r, c.g, c.b, true)
                if type(have) == "number" and not IsSecret(have) and have > 0 then
                    tooltip:AddLine("   You already have it: use it to start the quest", 0.4, 1, 0.4)
                elseif player.level < (q[3] or 0) then
                    tooltip:AddLine(("   Requires level %d to start"):format(q[3]), 1, 0.3, 0.3)
                end
            end
        end
    end
end

-- Quest lines for a quest giver (NPC tooltips and minimap blips). Skips lines
-- that are already there, so a tooltip processed twice doesn't double up.
function ns.AddGiverLines(tooltip, list, shift, showTrivial)
    local first = true
    local seen = {}
    for _, id in ipairs(list) do
        local ok, trivial = Available(id)
        local q = DATA.Quests[id]
        local line = q and ("|TInterface\\GossipFrame\\AvailableQuestIcon:0|t [%d] %s"):format(q[2] or 0, q[1])
        -- already listed (by QuestLite on an earlier pass, or by OneForAll):
        -- keep just the objectives when Shift is down
        if ok and (not trivial or showTrivial) and not seen[id] and ns.TooltipHasQuest(tooltip, q[1]) then
            seen[id] = true
            if shift and not ns.TooltipHas(tooltip, q[1] .. ":") then
                local okText, t = pcall(ObjectiveText, id)
                if okText and t then
                    tooltip:AddLine(q[1] .. ":", 1, 0.82, 0)
                    tooltip:AddLine(t, 1, 1, 1, true)
                end
            end
        end
        if ok and (not trivial or showTrivial) and not seen[id] then
            seen[id] = true
            if first then tooltip:AddLine(" "); first = false end
            local c = ns.DifficultyColor({ questID = id, level = q[2] })
            if trivial then c = { r = 0.6, g = 0.6, b = 0.6 } end
            tooltip:AddLine(line, c.r, c.g, c.b)
            if shift then
                local okText, t = pcall(ObjectiveText, id)
                if okText and t then tooltip:AddLine(t, 1, 1, 1, true)
                elseif textError then tooltip:AddLine(textError, 1, 0.3, 0.3, true) end
            end
        end
    end
end

if TooltipDataProcessor and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt, data)
        ns.Safe("npc tooltip", OnUnitTooltip, tt, data)
    end)
end

---------------------------------------------------------------------------
-- Minimap blips: hovering a quest giver on the minimap (the game's tracking,
-- OneForAll's, anyone's) lists the quests that NPC has for you, by name;
-- Shift adds their objectives.
---------------------------------------------------------------------------
local giverByName
local function GiverByName()
    if giverByName then return giverByName end
    if not QuestLiteNPCNames then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if load then pcall(load, "QuestLite_Text") end
    end
    if not QuestLiteNPCNames then return nil end
    giverByName = {}
    for npc in pairs(DATA.Givers or {}) do
        local name = QuestLiteNPCNames[npc]
        if name then
            giverByName[name] = giverByName[name] or {}
            table.insert(giverByName[name], npc)
        end
    end
    return giverByName
end
ns.ResetGiverNames = function() giverByName = nil end

-- On Forever the game's minimap tooltip text is hidden from addons (every
-- line is a "secret" value), so QuestLite can't read which NPC is under the
-- cursor. Instead it works out which quest givers in its own data sit under
-- the cursor, placing them exactly the way minimap icons are placed, and lists
-- their quests.
local HBD = LibStub and LibStub("HereBeDragons-2.0", true)
local HIT_PX = 9 -- how close (in minimap pixels) a giver must be to the cursor

local function CursorOffset()
    local mm = Minimap
    local cx, cy = GetCursorPosition()
    local scale = mm:GetEffectiveScale()
    local mx, my = mm:GetCenter()
    if not (cx and mx) then return end
    return cx / scale - mx, cy / scale - my
end

local function GiversUnderCursor()
    if not (HBD and C_Minimap and C_Minimap.GetViewRadius) then return end
    local zone = PlayerZone()
    local entries = zone and DATA.Starts[zone]
    if not entries then return end
    local px, py, instance = HBD:GetPlayerWorldPosition()
    if not px or IsSecret(px) then return end
    local radius = C_Minimap.GetViewRadius()
    if not radius or IsSecret(radius) or radius <= 0 then return end
    local ox, oy = CursorOffset()
    if not ox then return end
    local w, h = Minimap:GetWidth() / 2, Minimap:GetHeight() / 2
    local rotate = GetCVar and GetCVar("rotateMinimap") == "1"
    local sinF, cosF
    if rotate then
        local facing = GetPlayerFacing and GetPlayerFacing()
        if not facing or IsSecret(facing) then return end
        sinF, cosF = math.sin(facing), math.cos(facing)
    end
    if stateDirty or not completed then RefreshState() end
    local showTrivial = ShowTrivial()
    local list, seen = {}, {}
    for i = 1, #entries, 3 do
        local id = entries[i]
        if not seen[id] then
            local gx, gy, gInstance = HBD:GetWorldCoordinatesFromZone(entries[i + 1] / 1000, entries[i + 2] / 1000, zone)
            if gx and gInstance == instance then
                local xd, yd = px - gx, py - gy
                if rotate then xd, yd = xd * cosF - yd * sinF, xd * sinF + yd * cosF end
                local dx, dy = xd / radius * w, -(yd / radius) * h
                if (dx - ox) ^ 2 + (dy - oy) ^ 2 <= HIT_PX * HIT_PX then
                    local ok, trivial = Available(id)
                    if ok and (not trivial or showTrivial) then seen[id] = true; list[#list + 1] = id end
                end
            end
        end
    end
    return #list > 0 and list or nil
end

local minimapShift, minimapUp = nil, false
local function OnMinimapTooltip(tt)
    if tt ~= GameTooltip or not (ns.db and ns.db.tooltip) then return end
    local list = GiversUnderCursor()
    if not list then minimapUp = false; return end
    minimapUp = true
    minimapShift = IsShiftKeyDown() and true or false
    ns.AddGiverLines(tt, list, minimapShift, ShowTrivial())
    tt:Show()
end
if TooltipDataProcessor and Enum.TooltipDataType and Enum.TooltipDataType.MinimapMouseover then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.MinimapMouseover, function(tt)
        ns.Safe("minimap tooltip", OnMinimapTooltip, tt)
    end)
end

-- Shift pressed or released over a minimap blip: ask the game to redo it.
local minimapWatch = CreateFrame("Frame")
minimapWatch:SetScript("OnUpdate", function()
    if not minimapUp then return end
    if not GameTooltip:IsShown() then minimapUp = false; return end
    if (IsShiftKeyDown() and true or false) ~= minimapShift then
        minimapShift = IsShiftKeyDown() and true or false
        if GameTooltip.RefreshData then GameTooltip:RefreshData() end
    end
end)

-- Pressing/releasing Shift while a unit tooltip is up redraws it.
local unitWatch = CreateFrame("Frame")
unitWatch:SetScript("OnUpdate", function()
    if unitShift == nil or not GameTooltip:IsShown() then unitShift = nil; return end
    if (IsShiftKeyDown() and true or false) ~= unitShift then
        unitShift = nil
        if GameTooltip.RefreshData then GameTooltip:RefreshData() end
    end
end)

---------------------------------------------------------------------------
-- Quest link tooltips: is this quest done, available, or not for you yet?
---------------------------------------------------------------------------
local STATUS_COLOR = {
    done = { 0.25, 1, 0.25 }, active = { 0.4, 0.75, 1 }, available = { 1, 0.82, 0 },
    trivial = { 0.6, 0.6, 0.6 }, unavailable = { 1, 0.25, 0.25 },
}

function ns.QuestStatus(id)
    if stateDirty or not completed then RefreshState() end
    local q = DATA.Quests[id]
    local repeatable = q and q[12]
    if Done(id) and not repeatable then return "done", "You have completed this quest" end
    if OnQuest(id) then return "active", "In your quest log" end
    if not q then return end -- not in the data: no guess
    local ok, trivial, reason = Available(id)
    if ok then
        if trivial then return "trivial", "Available (low level)" end
        return "available", "Available to pick up"
    end
    return "unavailable", "Not available: " .. (reason or "unknown")
end

local function AddStatus(tooltip, data)
    if not (ns.db and ns.db.tooltip) then return end
    local id = data and data.id
    if type(id) ~= "number" or (ns.IsSecret and ns.IsSecret(id)) then return end
    local state, text = ns.QuestStatus(id)
    if not state then return end
    local c = STATUS_COLOR[state]
    tooltip:AddLine(text, c[1], c[2], c[3], true)
    if ns.AddChainLines then ns.AddChainLines(tooltip, id) end
end

if TooltipDataProcessor and Enum.TooltipDataType and Enum.TooltipDataType.Quest then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Quest, function(tt, data)
        ns.Safe("quest link tooltip", AddStatus, tt, data)
    end)
end

---------------------------------------------------------------------------
-- "Where should I quest next?": zones ranked by quests you can pick up now
---------------------------------------------------------------------------
function ns.AvailableByZone()
    RefreshState()
    local zones = {}
    for mapID, entries in pairs(DATA.Starts) do
        local z
        local seen = {}
        for i = 1, #entries, 3 do
            local id = entries[i]
            if not seen[id] then
                seen[id] = true
                local ok, trivial = Available(id)
                local lvl0 = DATA.Quests[id] and DATA.Quests[id][2] or 0
                -- not grey, and not red (more than 4 levels above you)
                if ok and not trivial and lvl0 <= player.level + 4 then
                    z = z or { mapID = mapID, count = 0, min = 999, max = 0, ids = {} }
                    z.count = z.count + 1
                    z.ids[#z.ids + 1] = id
                    local lvl = DATA.Quests[id][2] or 0
                    if lvl > 0 then
                        if lvl < z.min then z.min = lvl end
                        if lvl > z.max then z.max = lvl end
                    end
                end
            end
        end
        if z then zones[#zones + 1] = z end
    end
    table.sort(zones, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.mapID < b.mapID
    end)
    return zones
end

-- For the dungeon quest panel: availability of one quest (state refreshed first).
function ns.QuestAvailability(id)
    if stateDirty or not completed then RefreshState() end
    if not DATA.Quests[id] then return nil end
    return Available(id)
end

function ns.PlayerQuestState()
    if stateDirty or not completed then RefreshState() end
    return player, completed
end
