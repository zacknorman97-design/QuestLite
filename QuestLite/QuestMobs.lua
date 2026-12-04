-- Quest mob icons on nameplates: a skull on mobs you need to kill, a bag on
-- mobs that drop one of your quest items.
-- Data: the unit's own tooltip data (C_TooltipInfo.GetUnit), whose quest
-- objective lines the game fills in for quest mobs, matched against your
-- objectives; plus a name match for kill objectives. No database.
-- Switched off once automatically when OneForAll is found; can be turned
-- back on by hand.
--
-- Party members' quests (the ones on your map as party pins) mark their mobs
-- too, in blue, from QuestieDB's objective mobs (QuestLiteObjMobs, matched by
-- creature ID), and the mob's tooltip says who needs it.

local ADDON, ns = ...
if not C_NamePlate or not C_NamePlate.GetNamePlateForUnit then return end

local SIZE = 16
local KILL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local LOOT = "Interface\\Icons\\INV_Misc_Bag_08"
local holders = {} -- nameplate -> icon holder
local IsSecret = function(v) return ns.IsSecret(v) end

local function Enabled()
    return ns.db and ns.db.questMobs
end

local function Matches(objText, lineText)
    return objText == lineText or objText:find(lineText, 1, true) or lineText:find(objText, 1, true)
end

-- kill, loot for a unit
local function Classify(unit)
    if not UnitExists(unit) or UnitIsPlayer(unit) or not UnitCanAttack("player", unit) then return false, false end
    if UnitIsDead(unit) then return false, false end
    local kill, loot = false, false

    -- 1. the game's quest lines on this mob's tooltip
    local T = Enum.TooltipDataLineType
    local data = C_TooltipInfo and C_TooltipInfo.GetUnit and C_TooltipInfo.GetUnit(unit)
    if T and data and data.lines then
        for _, line in ipairs(data.lines) do
            local text = line.leftText
            if line.type == T.QuestObjective and text and not IsSecret(text) and not line.completed then
                local known = false
                for _, q in ipairs(ns.quests) do
                    for _, o in ipairs(q.objectives) do
                        if o.text and not o.finished and Matches(o.text, text) then
                            known = true
                            if o.type == "item" then loot = true else kill = true end
                        end
                    end
                end
                if not known then kill = true end
            end
        end
    end

    -- 2. kill objectives that name the mob
    if not kill then
        local name = UnitName(unit)
        if name and not IsSecret(name) then
            for _, q in ipairs(ns.quests) do
                for _, o in ipairs(q.objectives) do
                    if o.type == "monster" and not o.finished and o.text and o.text:find(name, 1, true) then
                        kill = true
                    end
                end
            end
        end
    end
    return kill, loot
end

ns.ClassifyMob = Classify -- (also handy for /ql debug-style checks)

---------------------------------------------------------------------------
-- Party members' mobs
---------------------------------------------------------------------------
local partyMobs = {} -- creatureID -> { kill = bool, loot = bool, quests = { questID, ... } }
local function BuildPartyMobs()
    wipe(partyMobs)
    local map = ns.PartyQuestMap and ns.PartyQuestMap()
    if not (map and next(map)) then return end
    if not QuestLiteObjMobs then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if load then pcall(load, "QuestLite_Text") end
    end
    if not QuestLiteObjMobs then return end
    for qid in pairs(map) do
        local str = QuestLiteObjMobs[qid]
        if str then
            local killPart, dropPart = str:match("^([^;]*);(.*)$")
            for idText in (killPart or ""):gmatch("%d+") do
                local id = tonumber(idText)
                local e = partyMobs[id] or { quests = {} }
                partyMobs[id] = e
                e.kill = true
                e.quests[#e.quests + 1] = qid
            end
            for idText in (dropPart or ""):gmatch("%d+") do
                local id = tonumber(idText)
                local e = partyMobs[id] or { quests = {} }
                partyMobs[id] = e
                e.loot = true
                e.quests[#e.quests + 1] = qid
            end
        end
    end
end

local function CreatureID(unit)
    local ok, guid = pcall(UnitGUID, unit)
    if not ok or type(guid) ~= "string" or IsSecret(guid) then return end
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
end

-- party kill, party loot, entry
local function ClassifyParty(unit)
    if not next(partyMobs) then return false, false end
    if not UnitExists(unit) or UnitIsPlayer(unit) or UnitIsDead(unit) then return false, false end
    local e = partyMobs[CreatureID(unit) or 0]
    if not e then return false, false end
    return e.kill or false, e.loot or false, e
end
ns.ClassifyPartyMob = ClassifyParty

-- "Needed by Tom: Bloodscalp Ears" on the mob's tooltip
if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt)
        if tt ~= GameTooltip or not Enabled() then return end
        local ok, _, unit = pcall(tt.GetUnit, tt)
        if not ok or not unit or IsSecret(unit) then return end
        local _, _, e = ClassifyParty(unit)
        if not e then return end
        local map = ns.PartyQuestMap and ns.PartyQuestMap() or {}
        for _, qid in ipairs(e.quests) do
            local names = map[qid]
            if names then
                local q = ns.StartsData and ns.StartsData.Quests[qid]
                local title = (C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(qid)) or (q and q[1]) or "a quest"
                if IsSecret(title) then title = q and q[1] or "a quest" end
                local line = ("|cff4da6ffParty:|r %s  |cffaaaaaa%s|r"):format(table.concat(names, ", "), title)
                if not ns.TooltipHas(tt, line) then tt:AddLine(line, 1, 1, 1, true) end
            end
        end
    end)
end

local function Holder(plate)
    local h = holders[plate]
    if h then return h end
    h = CreateFrame("Frame", nil, plate)
    h:SetSize(SIZE * 4 + 6, SIZE)
    h:SetPoint("LEFT", plate, "RIGHT", 0, 0) -- right side of the nameplate
    h:SetFrameLevel(plate:GetFrameLevel() + 10)
    h.kill = h:CreateTexture(nil, "OVERLAY")
    h.kill:SetSize(SIZE, SIZE)
    h.kill:SetTexture(KILL)
    h.loot = h:CreateTexture(nil, "OVERLAY")
    h.loot:SetSize(SIZE, SIZE)
    h.loot:SetTexture(LOOT)
    h.loot:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- party versions, tinted blue
    h.pkill = h:CreateTexture(nil, "OVERLAY")
    h.pkill:SetSize(SIZE, SIZE)
    h.pkill:SetTexture(KILL)
    h.pkill:SetVertexColor(0.35, 0.65, 1)
    h.ploot = h:CreateTexture(nil, "OVERLAY")
    h.ploot:SetSize(SIZE, SIZE)
    h.ploot:SetTexture(LOOT)
    h.ploot:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    h.ploot:SetVertexColor(0.45, 0.7, 1)
    holders[plate] = h
    return h
end

local function Update(unit)
    local plate = C_NamePlate.GetNamePlateForUnit(unit) -- nil for forbidden plates
    if not plate then return end
    local kill, loot, pkill, ploot = false, false, false, false
    if Enabled() then
        kill, loot = Classify(unit)
        pkill, ploot = ClassifyParty(unit)
        -- your own icon already says it; the party one only adds what's new
        if kill then pkill = false end
        if loot then ploot = false end
    end
    local h = holders[plate]
    if not (kill or loot or pkill or ploot) then
        if h then h:Hide() end
        return
    end
    h = Holder(plate)
    -- left to right from the plate: your loot, your skull, party loot, party skull
    local prev
    for _, k in ipairs({ { h.loot, loot }, { h.kill, kill }, { h.ploot, ploot }, { h.pkill, pkill } }) do
        local tex, on = k[1], k[2]
        tex:ClearAllPoints()
        tex:SetShown(on)
        if on then
            if prev then tex:SetPoint("LEFT", prev, "RIGHT", 2, 0) else tex:SetPoint("LEFT", h, "LEFT") end
            prev = tex
        end
    end
    h:Show()
end

local function UpdateAll()
    for _, plate in ipairs(C_NamePlate.GetNamePlates and C_NamePlate.GetNamePlates() or {}) do
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if unit then ns.Safe("quest mobs", Update, unit) end
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("NAME_PLATE_UNIT_ADDED")
f:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
f:SetScript("OnEvent", function(_, event, unit)
    if event == "NAME_PLATE_UNIT_ADDED" then
        ns.Safe("quest mobs", Update, unit)
    else
        local plate = C_NamePlate.GetNamePlateForUnit(unit, true)
        if plate and holders[plate] then holders[plate]:Hide() end
    end
end)

-- Quest progress changed (or option toggled): re-check what's on screen.
local queued = false
ns.onRebuild[#ns.onRebuild + 1] = function()
    if queued then return end
    queued = true
    C_Timer.After(0.3, function() queued = false; UpdateAll() end)
end

-- Party members' quests changed: rebuild their mobs and re-check what's on screen.
function ns.OnPartyQuestsChanged()
    BuildPartyMobs()
    UpdateAll()
end
