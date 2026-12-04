-- Kill XP on mob tooltips: what a kill is worth, the rested bonus, and how
-- many kills to your next level. Classic formula (from Craft Map): elites
-- count double, grey mobs give none; group and other bonuses aren't included.

local ADDON, ns = ...
local function IsSecret(v) return ns.IsSecret and ns.IsSecret(v) end
local function Plain(v) if v == nil or IsSecret(v) then return nil end return v end

local function ZeroDiff(lvl)
    if lvl <= 7 then return 5 elseif lvl <= 9 then return 6 elseif lvl <= 11 then return 7
    elseif lvl <= 15 then return 8 elseif lvl <= 19 then return 9 elseif lvl <= 29 then return 11
    elseif lvl <= 39 then return 12 elseif lvl <= 44 then return 13 elseif lvl <= 49 then return 14
    elseif lvl <= 54 then return 15 elseif lvl <= 59 then return 16 end
    return 17
end

local function GreyLevel(lvl)
    if lvl <= 5 then return 0 elseif lvl <= 39 then return lvl - math.floor(lvl / 10) - 5
    elseif lvl <= 59 then return lvl - math.floor(lvl / 5) - 1 end
    return lvl - 9
end

function ns.KillXP(mobLevel, playerLevel, elite)
    if not mobLevel or mobLevel < 1 or not playerLevel then return nil end
    local base = playerLevel * 5 + 45
    local xp
    if mobLevel >= playerLevel then
        xp = base * (1 + 0.05 * math.min(mobLevel - playerLevel, 4))
    elseif mobLevel > GreyLevel(playerLevel) then
        xp = base * (1 - (playerLevel - mobLevel) / ZeroDiff(playerLevel))
    else
        return 0
    end
    if elite then xp = xp * 2 end
    return math.floor(xp + 0.5)
end

local function AddLine(tt, unit)
    if UnitIsDead(unit) or UnitIsPlayer(unit) or not UnitCanAttack("player", unit) then return end
    local plvl = Plain(UnitLevel("player"))
    local maxLvl = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
    if not plvl or plvl >= maxLvl then return end
    local mlvl = Plain(UnitLevel(unit))
    if not mlvl or mlvl < 1 then return end -- "??" mobs
    local class = Plain(UnitClassification(unit))
    local elite = class == "elite" or class == "rareelite" or class == "worldboss"
    local xp = ns.KillXP(mlvl, plvl, elite)
    if not xp then return end
    if xp == 0 then
        if not ns.TooltipHas(tt, "XP: none (too low)") then tt:AddLine("XP: none (too low)", 0.5, 0.5, 0.5) end
        return
    end
    local text = ("XP: %d"):format(xp)
    local rested = Plain(GetXPExhaustion and GetXPExhaustion())
    if rested and rested > 0 then text = text .. (" (%d rested)"):format(xp + math.min(xp, rested)) end
    local cur, max = Plain(UnitXP("player")), Plain(UnitXPMax("player"))
    if cur and max and max > cur then
        text = text .. ("  |cffaaaaaa%d kills to level|r"):format(math.ceil((max - cur) / xp))
    end
    if UnitIsTapDenied and Plain(UnitIsTapDenied(unit)) then text = text .. "  |cffff6060(tapped)|r" end
    if not ns.TooltipHas(tt, text) then tt:AddLine(text, 0.6, 0.6, 1) end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt)
        if tt ~= GameTooltip or not (ns.db and ns.db.killXP) then return end
        local ok, _, unit = pcall(tt.GetUnit, tt)
        unit = ok and Plain(unit)
        if unit then ns.Safe("kill xp", AddLine, tt, unit) end
    end)
end
