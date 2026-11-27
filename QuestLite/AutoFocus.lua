-- Auto-focus (super-track) the nearest unfinished quest objective.
-- Why: Forever's minimap can only draw an objective area for the focused
-- quest (the engine draws it; addons can only restyle it). Focusing the
-- nearest quest gives you an area on the minimap for whatever is closest,
-- and its minimap icon sticks to the edge as a direction arrow (Pins.lua).
--
-- Never fights you: if you focus a quest yourself, auto-focus stops until
-- you unfocus it again.

local ADDON, ns = ...
local HBD = LibStub and LibStub("HereBeDragons-2.0", true)
if not HBD or not C_SuperTrack then return end

local INTERVAL = 2      -- seconds between checks
local SWITCH_RATIO = 0.8 -- only switch when the new target is clearly closer
local autoID            -- the quest we focused ourselves

local function Distance2(x1, y1, x2, y2)
    local dx, dy = x2 - x1, y2 - y1
    return dx * dx + dy * dy
end

local function QuestWorldPos(id)
    local loc = ns.questLoc and ns.questLoc[id]
    if not loc then return end
    return HBD:GetWorldCoordinatesFromZone(loc.x, loc.y, loc.mapID)
end

local function Update()
    if not ns.db or not ns.db.autoFocus or not ns.questLoc then return end
    if InCombatLockdown() then return end

    local current = C_SuperTrack.GetSuperTrackedQuestID() or 0
    if current ~= 0 and current ~= autoID then return end -- you picked this one

    local px, py, pInstance = HBD:GetPlayerWorldPosition()
    if not px or ns.IsSecret(px) then return end

    local bestID, bestD, currentD
    for id in pairs(ns.questLoc) do
        local q = ns.questByID[id]
        if q and not q.complete then
            local x, y, instance = QuestWorldPos(id)
            if x and instance == pInstance then
                local d = Distance2(px, py, x, y)
                if id == current then currentD = d end
                if not bestD or d < bestD then bestID, bestD = id, d end
            end
        end
    end

    if not bestID or bestID == current then return end
    if currentD and bestD > currentD * SWITCH_RATIO * SWITCH_RATIO then return end

    autoID = bestID
    C_SuperTrack.SetSuperTrackedQuestID(bestID)
end

C_Timer.NewTicker(INTERVAL, function() ns.Safe("auto-focus", Update) end)
