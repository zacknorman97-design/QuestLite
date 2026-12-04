-- Objective areas ("blobs") on the world map for ALL active quests.
-- Blizzard's own QuestBlobDataProvider only draws the tracked or hovered
-- quest. This uses the same QuestPOIFrame widget and the same pattern
-- (one permanent pin that is refreshed, never released), modelled on
-- Blizzard_SharedMapDataProviders/QuestBlobDataProvider.lua from the
-- Forever 1.60.1 UI source.
--
-- Performance: the areas scale with the map canvas on their own, so while
-- zooming we do nothing and redraw once when the zoom settles.

local ADDON, ns = ...
local TEMPLATE = "QuestLiteAreaPinTemplate"          -- defined in Areas.xml
local ZONE_TEMPLATE = "QuestLiteAreaZonePinTemplate" -- one zone's areas inside a continent map
local SETTLE = 0.15                         -- seconds after the last zoom/pan step

local PinMethods = {}
QuestLiteAreaPinMixin = PinMethods -- must exist before Areas.xml is parsed

function PinMethods:OnLoad()
    if self.qlReady then return end
    self.qlReady = true
    self:SetFillTexture("Interface\\WorldMap\\UI-QuestBlob-Inside")
    self:SetBorderTexture("Interface\\WorldMap\\UI-QuestBlob-Outside")
    self:SetFillAlpha(90)
    self:SetBorderAlpha(255)
    self:SetBorderScalar(1.0)
    if self.SetIgnoreGlobalPinScale then self:SetIgnoreGlobalPinScale(true) end
    if self.UseFrameLevelType then self:UseFrameLevelType("PIN_FRAME_LEVEL_QUEST_BLOB") end
end

-- The main pin covers the whole map. Zone pins (continent view) cover just
-- their zone's rectangle on the continent: rect = { minX, maxX, minY, maxY }.
function PinMethods:OnAcquired(zoneID, rect)
    self:OnLoad()
    self.zoneID, self.zoneRect = zoneID, rect
    if rect then
        self:SetPosition((rect[1] + rect[2]) / 2, (rect[3] + rect[4]) / 2)
    else
        self:SetPosition(0.5, 0.5)
    end
    self:OnCanvasSizeChanged()
end

function PinMethods:OnCanvasSizeChanged()
    ns.Safe("map areas", function()
        local map = self:GetMap()
        local r = self.zoneRect
        local w, h = r and (r[2] - r[1]) or 1, r and (r[4] - r[3]) or 1
        self:SetSize(map:DenormalizeHorizontalSize(w), map:DenormalizeVerticalSize(h))
    end)
end

-- Every zoom step: clear the areas right away (so nothing slides across the
-- map), then redraw once zooming has stopped for SETTLE seconds.
-- (Zone pins are looked after by the main pin.)
function PinMethods:OnCanvasScaleChanged()
    if self.zoneRect then return end
    ns.Safe("map areas", self.ClearForMove, self)
end

function PinMethods:ReleaseZonePins()
    if not self.zonePins then return end
    local map = self:GetMap()
    for _, zp in ipairs(self.zonePins) do
        zp:DrawNone()
        map:RemovePin(zp)
    end
    wipe(self.zonePins)
end

function PinMethods:ClearForMove()
    self:HideHover()
    if not self.cleared then
        self:DrawNone()
        self:ReleaseZonePins()
        self.cleared = true
    end
    self:QueueRefresh()
end

function PinMethods:QueueRefresh()
    self.settleAt = GetTime() + SETTLE
end

function PinMethods:OnUpdate(elapsed)
    if self.settleAt and GetTime() >= self.settleAt then
        self.settleAt = nil
        ns.Safe("map areas", self.Refresh, self)
    end
    -- Hovering an area shows that quest's tooltip (checked ~20 times a second).
    self.hoverWait = (self.hoverWait or 0) - (elapsed or 0)
    if self.hoverWait <= 0 then
        self.hoverWait = 0.05
        ns.Safe("area tooltip", self.UpdateHover, self)
    end
end

function PinMethods:HideHover()
    if self.hoverQuest then
        self.hoverQuest = nil
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end
end

function PinMethods:UpdateHover()
    if self.cleared or not self:IsVisible() or not self:IsMouseOver() then return self:HideHover() end
    local owner = GameTooltip:GetOwner()
    if owner and owner ~= self and GameTooltip:IsShown() then return end -- a pin or another frame has the tooltip
    local x, y = self:GetMap():GetNormalizedCursorPosition()
    if not x or ns.IsSecret(x) then return self:HideHover() end
    local questID
    if self.zonePins and #self.zonePins > 0 then
        for _, zp in ipairs(self.zonePins) do
            local r = zp.zoneRect
            if x >= r[1] and x <= r[2] and y >= r[3] and y <= r[4] then
                questID = zp:UpdateMouseOverTooltip((x - r[1]) / (r[2] - r[1]), (y - r[3]) / (r[4] - r[3]))
                if questID then break end
            end
        end
    else
        questID = self:UpdateMouseOverTooltip(x, y)
    end
    if not questID or ns.IsSecret(questID) then return self:HideHover() end
    local q = ns.questByID[questID]
    if not q then return self:HideHover() end
    if questID == self.hoverQuest and owner == self and GameTooltip:IsShown() then return end
    self.hoverQuest = questID
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT", 12, 4)
    GameTooltip:SetText(q.tag .. q.title, 1, 0.82, 0)
    ns.AddQuestDetails(GameTooltip, q)
    GameTooltip:Show()
end

-- Areas only make sense at zone level: never on continent/world maps.
local ZONE_LEVEL = {}
for _, name in ipairs({ "Zone", "Dungeon", "Micro" }) do
    local v = Enum.UIMapType and Enum.UIMapType[name]
    if v then ZONE_LEVEL[v] = true end
end

-- OpenMap's stitched view can zoom out to the whole world while the map
-- still reports a zone. Below this zoom (1 = whole world fits) areas hide.
local OPENMAP_MIN_ZOOM = 3

local function ZoomedTooFar()
    local OM = OpenMapAPI
    if not (OM and OM.IsStitched and OM.IsStitched() and OM.GetView) then return false end
    local _, _, zoom = OM.GetView()
    return zoom ~= nil and zoom < OPENMAP_MIN_ZOOM
end

function PinMethods:OnMapChanged()
    local mapID = self:GetMap():GetMapID()
    local info = mapID and C_Map.GetMapInfo(mapID)
    self.mapAllowsAreas = info ~= nil and ZONE_LEVEL[info.mapType] == true
    self.isContinent = info ~= nil and Enum.UIMapType and info.mapType == Enum.UIMapType.Continent
    self.mapID = mapID
    self:Refresh(true)
end

-- What the areas depend on: the map, and for each shown quest how many of
-- its objectives are done (an area shrinks as objectives finish). Quest log
-- updates that change none of this no longer redraw (that was the flicker).
local function Signature(mapID)
    local parts = { tostring(mapID) }
    for _, q in ipairs(ns.quests) do
        if not q.complete and ns.IsAreaShown(q.questID) then
            local done = 0
            for _, o in ipairs(q.objectives) do if o.finished then done = done + 1 end end
            parts[#parts + 1] = q.questID .. ":" .. done
        end
    end
    return table.concat(parts, ",")
end

-- force: redraw even if nothing changed (after a zoom/pan cleared the areas)
local function Stitched()
    local OM = OpenMapAPI
    return OM and OM.IsStitched and OM.IsStitched() and true or false
end

-- OpenMap's stitched view often reports the whole continent at mid zoom.
-- Then each zone's areas are drawn in that zone's own spot on the continent.
-- skip: a zone not to draw (the one the map is on). near: only zones whose
-- rectangle reaches into the visible map (half a map out), for the
-- neighbours OpenMap's stitched zone view shows around the current zone.
function PinMethods:DrawZones(skip, near)
    local byZone, order = {}, {}
    for _, q in ipairs(ns.quests) do
        local l = ns.questLoc and ns.questLoc[q.questID]
        if l and l.mapID ~= skip and not q.complete and ns.IsAreaShown(q.questID) then
            if not byZone[l.mapID] then byZone[l.mapID] = {}; order[#order + 1] = l.mapID end
            table.insert(byZone[l.mapID], q.questID)
        end
    end
    self.zonePins = self.zonePins or {}
    local map = self:GetMap()
    local n = 0
    for _, zoneID in ipairs(order) do
        local ok, minX, maxX, minY, maxY = pcall(C_Map.GetMapRectOnMap, zoneID, self.mapID)
        if not ok then minX = nil end
        if near and minX and not (minX < 1.5 and maxX > -0.5 and minY < 1.5 and maxY > -0.5) then minX = nil end
        if minX and maxX and maxX > minX and maxY > minY then
            if C_QuestLog.SetMapForQuestPOIs then
                pcall(C_QuestLog.SetMapForQuestPOIs, zoneID)
                if QuestMapUpdateAllQuests then pcall(QuestMapUpdateAllQuests) end
            end
            local zp = map:AcquirePin(ZONE_TEMPLATE, zoneID, { minX, maxX, minY, maxY })
            zp:SetMapID(zoneID)
            for _, id in ipairs(byZone[zoneID]) do
                zp:DrawBlob(id, true)
                n = n + 1
            end
            self.zonePins[#self.zonePins + 1] = zp
        end
    end
    self.poiKey = nil -- the game's area data now points at the last zone drawn
    return n
end

function PinMethods:DrawContinent()
    ns.areaCount = self:DrawZones()
end

function PinMethods:Refresh(force)
    self.settleAt = nil
    if self.zoneRect then return end -- zone pins are drawn by the main pin
    local continent = self.isContinent and Stitched()
    local visible = (self.mapAllowsAreas or continent) and self.mapID and ns.db and ns.db.areas and not ZoomedTooFar()
    local sig = visible and ((continent and "C" or "Z") .. Signature(self.mapID)) or "none"
    if not force and not self.cleared and sig == self.lastSig then return end
    self.cleared = nil
    self.lastSig = sig
    self:DrawNone()
    self:ReleaseZonePins()
    ns.areaCount = 0
    if not visible then return end
    if continent then return self:DrawContinent() end
    -- OpenMap's stitched zone view shows the zones around this one too:
    -- draw their quests' areas in place (before this zone's, which needs the
    -- game's area data pointed back at this map)
    local around = 0
    if Stitched() then
        around = self:DrawZones(self.mapID, true)
        self.poiKey = nil
    end
    -- The game builds area data for one map at a time. Blizzard's quest log
    -- points it at the viewed map (SyncQuestSystemWithCurrentMap) and then
    -- refreshes it; with questPOI off that may never happen for other zones,
    -- so do the same here before drawing.
    -- Only when the map or the quest list changed: this makes the game send
    -- another round of quest updates, which used to wake everything up again.
    local poiKey = self.mapID .. "|" .. #ns.quests
    if C_QuestLog.SetMapForQuestPOIs and poiKey ~= self.poiKey then
        self.poiKey = poiKey
        pcall(C_QuestLog.SetMapForQuestPOIs, self.mapID)
        if QuestMapUpdateAllQuests then pcall(QuestMapUpdateAllQuests) end
    end
    self:SetMapID(self.mapID)
    local n = 0
    for _, q in ipairs(ns.quests) do
        if not q.complete and ns.IsAreaShown(q.questID) then
            local l = ns.questLoc and ns.questLoc[q.questID]
            if not (around > 0 and l and l.mapID ~= self.mapID) then -- neighbours already drawn
                self:DrawBlob(q.questID, true)
                n = n + 1
            end
        end
    end
    ns.areaCount = n + around
end

---------------------------------------------------------------------------
-- Data provider: one permanent pin, like Blizzard's.
---------------------------------------------------------------------------
local provider

local function Setup()
    if provider then return end
    if not (WorldMapFrame and WorldMapFrame.AddDataProvider and MapCanvasPinMixin
            and MapCanvasDataProviderMixin and C_XMLUtil and C_XMLUtil.GetTemplateInfo(TEMPLATE)) then
        return
    end

    for k, v in pairs(MapCanvasPinMixin) do
        if PinMethods[k] == nil then PinMethods[k] = v end
    end

    provider = CreateFromMixins(MapCanvasDataProviderMixin)

    function provider:OnAdded(mapCanvas)
        MapCanvasDataProviderMixin.OnAdded(self, mapCanvas)
        self.pin = self:GetMap():AcquirePin(TEMPLATE)
        self.pin.dataProvider = self
    end

    -- Everything the map calls on us is wrapped: an error here must never
    -- stop the map from refreshing Blizzard's (or other addons') icons.
    function provider:OnMapChanged()
        if self.pin then ns.Safe("map areas", self.pin.OnMapChanged, self.pin) end
    end

    function provider:RefreshAllData()
        if self.pin then ns.Safe("map areas", self.pin.OnMapChanged, self.pin) end
    end

    function provider:RemoveAllData()
        if self.pin then
            ns.Safe("map areas", self.pin.DrawNone, self.pin)
            ns.Safe("map areas", self.pin.ReleaseZonePins, self.pin)
        end
    end

    WorldMapFrame:AddDataProvider(provider)
    ns.areasActive = true

    -- OpenMap pans and zooms its stitched view without changing the map;
    -- redraw once its view comes to rest.
    local OM = OpenMapAPI
    if OM and OM.major == 1 and OM.RegisterCallback then
        local listener = {}
        -- Panning just moves the areas along with the map; only a zoom
        -- change needs them cleared and redrawn.
        local lastZoom
        OM.RegisterCallback(listener, "OpenMap_ViewChanged", function()
            local zoom = OM.GetView and select(3, OM.GetView())
            if zoom and lastZoom and math.abs(zoom - lastZoom) < 0.001 then return end
            lastZoom = zoom
            if provider.pin then provider.pin:ClearForMove() end
        end)
        OM.RegisterCallback(listener, "OpenMap_StitchedChanged", function()
            if provider.pin then provider.pin:OnMapChanged() end
            if ns.LiftWorldPins then ns.Safe("map pins", ns.LiftWorldPins) end
        end)
    end
end

ns.onLoaded[#ns.onLoaded + 1] = Setup

ns.onRebuild[#ns.onRebuild + 1] = function()
    if provider and provider.pin and WorldMapFrame:IsShown() then provider.pin:QueueRefresh() end
end
