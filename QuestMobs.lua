-- Quest mob icons on nameplates: a skull on mobs you need to kill, a bag on
-- mobs that drop one of your quest items.
-- Data: the unit's own tooltip data (C_TooltipInfo.GetUnit), whose quest
-- objective lines the game fills in for quest mobs, matched against your
-- objectives; plus a name match for kill objectives. No database.
-- Switched off once automatically when OneForAll is found; can be turned
-- back on by hand.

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

local function Holder(plate)
    local h = holders[plate]
    if h then return h end
    h = CreateFrame("Frame", nil, plate)
    h:SetSize(SIZE * 2 + 2, SIZE)
    h:SetPoint("RIGHT", plate, "LEFT", 0, 0)
    h:SetFrameLevel(plate:GetFrameLevel() + 10)
    h.kill = h:CreateTexture(nil, "OVERLAY")
    h.kill:SetSize(SIZE, SIZE)
    h.kill:SetTexture(KILL)
    h.loot = h:CreateTexture(nil, "OVERLAY")
    h.loot:SetSize(SIZE, SIZE)
    h.loot:SetTexture(LOOT)
    h.loot:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    holders[plate] = h
    return h
end

local function Update(unit)
    local plate = C_NamePlate.GetNamePlateForUnit(unit) -- nil for forbidden plates
    if not plate then return end
    local kill, loot = false, false
    if Enabled() then kill, loot = Classify(unit) end
    local h = holders[plate]
    if not kill and not loot then
        if h then h:Hide() end
        return
    end
    h = Holder(plate)
    -- loot icon nearest the plate, skull to its left
    h.loot:ClearAllPoints(); h.kill:ClearAllPoints()
    h.loot:SetPoint("RIGHT", h, "RIGHT")
    h.kill:SetPoint("RIGHT", loot and h.loot or h, loot and "LEFT" or "RIGHT", loot and -2 or 0, 0)
    h.loot:SetShown(loot)
    h.kill:SetShown(kill)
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
