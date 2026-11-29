-- Objective area on the minimap, and Blizzard's own world map quest markers.
-- Both are driven by one game setting, "questPOI":
--   * the minimap's objective area (drawn by the game for the focused quest)
--     only shows while it's on;
--   * Blizzard's world map quest markers (including its "?" turn-ins) only
--     show while it's on, and they sit exactly on top of QuestLite's pins.
-- So QuestLite sets it explicitly, from two options:
--   world map closed -> on if "Objective area on minimap" (or Blizzard markers)
--   world map open   -> on only if "Blizzard quest markers on world map"
-- Blizzard's map pins refresh on this setting's change (QuestDataProvider.lua).
-- With both options off, the player's original value is given back.

local ADDON, ns = ...
local pendingValue -- a change asked for during combat, applied after

local function SetPOI(on)
    local value = on and "1" or "0"
    if InCombatLockdown() then pendingValue = value; return end
    pendingValue = nil
    if GetCVar("questPOI") ~= value then pcall(SetCVar, "questPOI", value) end
end

local function MapOpen() return WorldMapFrame and WorldMapFrame:IsShown() end

local function Managed(db) return db.minimapArea or db.blizzMarkers end

local function Desired(db)
    if MapOpen() then return db.blizzMarkers and true or false end
    return (db.minimapArea or db.blizzMarkers) and true or false
end

local function Apply()
    local db = ns.db
    if not db then return end
    if Managed(db) then
        if db.origQuestPOI == nil then db.origQuestPOI = GetCVar("questPOI") or "0" end
        SetPOI(Desired(db))
    elseif db.origQuestPOI ~= nil then
        SetPOI(db.origQuestPOI == "1") -- give back what the player had
        db.origQuestPOI = nil
    end
end

-- Forever's minimap never assigns textures to its quest area, so the game
-- draws it invisibly. Give it Blizzard's own map area textures.
local function StyleMinimapArea()
    if not Minimap or not Minimap.SetQuestBlobInsideTexture then return end
    Minimap:SetQuestBlobInsideTexture("Interface\\WorldMap\\UI-QuestBlob-Inside")
    Minimap:SetQuestBlobOutsideTexture("Interface\\WorldMap\\UI-QuestBlob-Outside")
    if Minimap.SetQuestBlobRingScalar then Minimap:SetQuestBlobRingScalar(0) end
end

local hooked = false
local function HookMap()
    if hooked or not WorldMapFrame then return end
    hooked = true
    WorldMapFrame:HookScript("OnShow", Apply)
    WorldMapFrame:HookScript("OnHide", Apply)
end

ns.onLoaded[#ns.onLoaded + 1] = function(name)
    if name == "PLAYER_LOGIN" then
        StyleMinimapArea()
        HookMap()
        Apply()
    elseif ns.db then
        HookMap() -- in case the world map loads late
    end
end

local lastState
ns.onRebuild[#ns.onRebuild + 1] = function()
    if not ns.db then return end
    local state = tostring(ns.db.minimapArea) .. tostring(ns.db.blizzMarkers)
    if state ~= lastState then
        lastState = state
        Apply()
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function()
    if pendingValue then
        pendingValue = nil
        Apply()
    end
end)
