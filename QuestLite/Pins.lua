-- Quest pins on the world map and minimap, drawn through HereBeDragons-Pins.
-- HereBeDragons world map pins also show on OpenMap's stitched map automatically.
-- Locations come from Blizzard's quest POI data (C_QuestLog.GetQuestsOnMap),
-- so there is still no quest database.

local ADDON, ns = ...
local HBDPins = LibStub and LibStub("HereBeDragons-Pins-2.0", true)
if not HBDPins then return end

local WORLD_SIZE, MINI_SIZE = 22, 16
local pools = { world = {}, mini = {}, plain = {}, plainMini = {}, probe = {} }
local active = { world = {}, mini = {}, plain = {}, plainMini = {}, probe = {} }
-- Pins are kept per key (quest, hub, NPC spot) between refreshes and only
-- moved or restyled, never all torn down, so nothing blinks.
local byKey = { world = {}, mini = {}, plain = {}, plainMini = {}, probe = {} }
local used = { world = {}, mini = {}, plain = {}, plainMini = {}, probe = {} }
local function Reuse(kind, key)
    local pin = key and byKey[kind][key]
    if pin then used[kind][key] = pin; return pin end
end
local function Keep(kind, key, pin)
    if key then byKey[kind][key] = pin; used[kind][key] = pin end
    active[kind][pin] = true
    return pin
end

---------------------------------------------------------------------------
-- Pin frames
---------------------------------------------------------------------------
local function PinOnEnter(self)
    local q = ns.questByID[self.questID]
    if not q then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(q.tag .. q.title, 1, 0.82, 0)
    ns.AddQuestDetails(GameTooltip, q)
    GameTooltip:Show()
end

local function PinOnLeave() GameTooltip:Hide() end

-- "!" means quest giver, so objectives get their own icon by objective type.
-- "?" is kept for quests that are ready to turn in.
local OBJECTIVE_ICONS = {
    monster = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull",   -- kill
    item    = "Interface\\Icons\\INV_Misc_Bag_08",                     -- loot / collect
    object  = "Interface\\Icons\\Trade_Engineering",                   -- use / interact
    event   = "Interface\\Icons\\INV_Misc_Map_01",                     -- explore / event
}
local DEFAULT_OBJECTIVE_ICON = "Interface\\Icons\\INV_Misc_Map_01"

local function ObjectiveType(q)
    for _, o in ipairs(q.objectives) do
        if not o.finished then return o.type end
    end
    return nil -- explicit: a bare fall-through returns *nothing*, which broke tostring()
end

ns.ObjectiveType = ObjectiveType
ns.OBJECTIVE_ICONS = OBJECTIVE_ICONS

local function SetIcon(tex, q)
    tex:SetTexCoord(0, 1, 0, 1)
    if q.complete then
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("QuestTurnin") then
            tex:SetAtlas("QuestTurnin")
        else
            tex:SetTexture("Interface\\GossipFrame\\ActiveQuestIcon")
        end
        return
    end
    local path = OBJECTIVE_ICONS[ObjectiveType(q)] or DEFAULT_OBJECTIVE_ICON
    tex:SetTexture(path)
    if path:find("\\Icons\\") then
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- trim the square icon border
    end
end

local RING = 2 -- ring thickness in pixels
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local RING_PROGRESS = { 1, 0.82, 0 }   -- gold
local RING_COMPLETE = { 0.3, 1, 0.3 }  -- green

-- A texture inset by `inset` pixels and masked to a circle.
local function Circle(pin, layer, sublevel, inset)
    local tex = pin:CreateTexture(nil, layer, nil, sublevel)
    tex:SetPoint("TOPLEFT", inset, -inset)
    tex:SetPoint("BOTTOMRIGHT", -inset, inset)
    local mask = pin:CreateMaskTexture()
    mask:SetAllPoints(tex)
    mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    tex:AddMaskTexture(mask)
    return tex
end

local function StylePin(pin, q)
    pin.icon:SetDesaturated(false) -- a reused pin may have been a grey turn-in
    local c = q.complete and RING_COMPLETE or RING_PROGRESS
    pin.ring:SetColorTexture(c[1], c[2], c[3], 1)
    SetIcon(pin.icon, q)
end

-- OpenMap lifts only Questie's and Zygor's HereBeDragons pins over its map
-- art; everyone else's stay under it (OpenMap Map/Extras.lua, Lift). So lift
-- ours the same way, over OpenMap.ArtTopLevel(), while its stitched map shows.
local OVER_ART = 8 -- levels above OpenMap's art (its own icons sit up to 5 above)
local function LiftForOpenMap(pin)
    if not pin.SetFixedFrameLevel then return end
    local OM = OpenMapAPI
    local stitched = OM and OM.IsStitched and OM.IsStitched()
    local top = stitched and OM.ArtTopLevel and OM.ArtTopLevel()
    if stitched and not top then
        -- older OpenMap without ArtTopLevel: just go well above the canvas
        local parent = pin:GetParent()
        top = (parent and parent.GetFrameLevel and parent:GetFrameLevel() or 0) + 500
    end
    if top then
        pin:SetFixedFrameLevel(false)
        pin:SetFrameLevel(top + OVER_ART)
        pin:SetFixedFrameLevel(true)
    else
        pin:SetFixedFrameLevel(false) -- normal map: follow HereBeDragons' pin
        local parent = pin:GetParent()
        if parent and parent.GetFrameLevel then pin:SetFrameLevel(parent:GetFrameLevel() + 1) end
    end
end

ns.LiftForOpenMap = LiftForOpenMap

function ns.LiftWorldPins()
    for _, kind in ipairs({ "world", "plain" }) do
        for pin in pairs(active[kind]) do
            if pin:IsShown() then LiftForOpenMap(pin) end
        end
    end
end

local function AcquirePin(kind, key)
    local reused = Reuse(kind, key)
    if reused then return reused end
    local pin = table.remove(pools[kind])
    if not pin then
        local size = kind == "world" and WORLD_SIZE or MINI_SIZE
        pin = CreateFrame("Button", nil, UIParent)
        pin:SetSize(size, size)
        -- Ring (colored) > dark backing > icon, each cut to a circle.
        pin.ring = Circle(pin, "BACKGROUND", 0, 0)
        pin.backing = Circle(pin, "BACKGROUND", 1, RING)
        pin.backing:SetColorTexture(0, 0, 0, 0.9)
        pin.icon = Circle(pin, "ARTWORK", 0, RING + 1)
        if kind == "world" then
            pin.level = pin:CreateFontString(nil, "OVERLAY")
            pin.level:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
            pin.level:SetTextColor(1, 1, 1)
            pin.level:SetPoint("TOP", pin, "BOTTOM", 0, -1)
        end
        pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        pin:SetScript("OnClick", function(self, mouse)
            if not self.questID then return end
            if mouse == "RightButton" then
                ns.ToggleArea(self.questID)
            else
                ns.OpenQuest(self.questID)
            end
        end)
        if kind == "world" then
            -- HereBeDragons shows the pin each time it puts it on the map.
            pin:SetScript("OnShow", LiftForOpenMap)
        end
        -- New frames start shown; start hidden so HereBeDragons' Show()
        -- really fires OnShow the first time too (fresh installs).
        pin:Hide()
        pin:SetScript("OnEnter", PinOnEnter)
        pin:SetScript("OnLeave", PinOnLeave)
    end
    return Keep(kind, key, pin)
end

---------------------------------------------------------------------------
-- Turn-ins: one custom "?" per hub when zoomed out, Blizzard-style "?" over
-- each turn-in NPC when zoomed in (and always on the minimap).
---------------------------------------------------------------------------
local function TurnInOnEnter(self)
    if not self.turnIns then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    for i, t in ipairs(self.turnIns) do
        local q = ns.questByID[t.questID]
        if q then
            if i > 1 then GameTooltip:AddLine(" ") end
            if i == 1 then GameTooltip:SetText(q.tag .. q.title, 0.4, 1, 0.4)
            else GameTooltip:AddLine(q.tag .. q.title, 0.4, 1, 0.4) end
            if t.ready then
                GameTooltip:AddLine(t.npcName and ("Turn in to " .. t.npcName) or "Ready to turn in", 1, 0.82, 0)
            else
                -- what's still needed: each objective with its progress, then where it goes
                local any = false
                for _, o in ipairs(q.objectives or {}) do
                    local text = o.text
                    if type(text) == "string" and text ~= "" and not (ns.IsSecret and ns.IsSecret(text)) then
                        if not any then GameTooltip:AddLine("Still needed:", 1, 0.82, 0); any = true end
                        if o.finished then
                            GameTooltip:AddLine("  " .. text, 0.45, 0.75, 0.45)
                        else
                            GameTooltip:AddLine("  " .. text, 1, 1, 1, true)
                        end
                    end
                end
                if not any then
                    local desc = QuestLiteObjectiveText and QuestLiteObjectiveText[t.questID]
                    if type(desc) == "string" then GameTooltip:AddLine(desc, 1, 1, 1, true) end
                end
                GameTooltip:AddLine(t.npcName and ("Then turn in to " .. t.npcName .. " here") or "Then turn it in here", 0.7, 0.7, 0.7)
            end
        end
    end
    GameTooltip:Show()
end

local function SetTurnInAtlas(tex)
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("QuestTurnin") then
        tex:SetAtlas("QuestTurnin")
    else
        tex:SetTexture("Interface\\GossipFrame\\ActiveQuestIcon")
    end
end

local function AcquirePlain(kind, key)
    local reused = Reuse(kind, key)
    if reused then return reused end
    local pin = table.remove(pools[kind])
    if not pin then
        pin = CreateFrame("Button", nil, UIParent)
        pin.icon = pin:CreateTexture(nil, "ARTWORK")
        pin.icon:SetAllPoints()
        SetTurnInAtlas(pin.icon)
        pin:RegisterForClicks("LeftButtonUp")
        pin:SetScript("OnClick", function(self) if self.questID then ns.OpenQuest(self.questID) end end)
        pin:SetScript("OnEnter", TurnInOnEnter)
        pin:SetScript("OnLeave", PinOnLeave)
        if kind == "plain" then pin:SetScript("OnShow", LiftForOpenMap) end
        pin:Hide()
    end
    return Keep(kind, key, pin)
end

-- An invisible marker 1% of the map to the right of a hub: its on-screen
-- distance from the hub tells us how far the map is zoomed in.
local function AcquireProbe(key)
    local reused = Reuse("probe", key)
    if reused then return reused end
    local probe = table.remove(pools.probe)
    if not probe then
        probe = CreateFrame("Frame", nil, UIParent)
        probe:SetSize(1, 1)
        probe:Hide()
    end
    return Keep("probe", key, probe)
end

local MINI_KINDS = { mini = true, plainMini = true }

local function BeginPins()
    for kind in pairs(used) do wipe(used[kind]) end
    ns.pinCount, ns.minimapPinCount = 0, 0
end

-- Take away only the pins that weren't placed again this time.
local function EndPins()
    for kind, keys in pairs(byKey) do
        for key, pin in pairs(keys) do
            if not used[kind][key] then
                if MINI_KINDS[kind] then HBDPins:RemoveMinimapIcon(ADDON, pin)
                else HBDPins:RemoveWorldMapIcon(ADDON, pin) end
                pin:Hide()
                keys[key] = nil
                active[kind][pin] = nil
                pools[kind][#pools[kind] + 1] = pin
            end
        end
    end
end

local function ClearPins()
    BeginPins()
    EndPins()
end

---------------------------------------------------------------------------
-- Finding quest locations
---------------------------------------------------------------------------
local function TopMapFor(mapID)
    local top = mapID
    local info = C_Map.GetMapInfo(mapID)
    while info and info.parentMapID and info.parentMapID ~= 0 do
        local parent = C_Map.GetMapInfo(info.parentMapID)
        if not parent or parent.mapType == Enum.UIMapType.Cosmic then break end
        top, info = parent.mapID, parent
    end
    return top
end
ns.TopMapFor = TopMapFor

-- Only zone-level maps carry quest POIs we care about.
local SCAN_TYPES = {}
for _, name in ipairs({ "Zone", "Dungeon", "Micro" }) do
    local value = Enum.UIMapType and Enum.UIMapType[name]
    if value then SCAN_TYPES[value] = true end
end

local function Place(q, mapID, x, y)
    -- Ready-to-turn-in quests: a "?" pin if "Turn-in markers" is on (it's
    -- switched off automatically when OneForAll, which draws its own, is found).
    if q.complete then return end -- turn-ins are drawn by PlaceTurnIns
    local size = ns.db.pinSize or WORLD_SIZE
    if ns.db.pins then
        local pin = AcquirePin("world", "q" .. q.questID)
        pin:SetSize(size, size)
        pin.questID = q.questID
        pin.turnIns = nil
        pin:SetScript("OnEnter", PinOnEnter)
        pin:SetAlpha(1); pin:EnableMouse(true)
        StylePin(pin, q)
        -- Level under the pin, difficulty-colored, with + for elite/group quests.
        if q.level and q.level > 0 and not q.complete then -- turn-ins don't need a level
            local c = ns.DifficultyColor(q)
            pin.level:SetText(q.level .. (q.elite and "+" or ""))
            pin.level:SetTextColor(c.r, c.g, c.b)
        else
            pin.level:SetText("")
        end
        if HBDPins:AddWorldMapIconMap(ADDON, pin, mapID, x, y, HBD_PINS_WORLDMAP_SHOW_CONTINENT) then
            ns.pinCount = ns.pinCount + 1
        end
    end
    if ns.db.minimap then
        local pin = AcquirePin("mini", "q" .. q.questID)
        local mini = math.floor(size * 0.75 + 0.5)
        pin:SetSize(mini, mini)
        pin.questID = q.questID
        StylePin(pin, q)
        -- The focused quest's icon sticks to the minimap edge when it is out
        -- of range, so it works as a direction arrow.
        local focused = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID
            and C_SuperTrack.GetSuperTrackedQuestID() == q.questID
        if HBDPins:AddMinimapIconMap(ADDON, pin, mapID, x, y, true, focused and true or false) then
            ns.minimapPinCount = ns.minimapPinCount + 1
        end
    end
end

local endCache = {}
local function EndInfo(questID)
    local c = endCache[questID]
    if c ~= nil then return c or nil end
    local str = ns.StartsData and ns.StartsData.Ends and ns.StartsData.Ends[questID]
    if not str then endCache[questID] = false; return end
    local v = {}
    for n in str:gmatch("[^,]+") do v[#v + 1] = tonumber(n) end
    local info = { npc = v[1] ~= 0 and v[1] or nil, spots = {} }
    for i = 2, #v - 2, 3 do info.spots[#info.spots + 1] = { mapID = v[i], x = v[i + 1] / 1000, y = v[i + 2] / 1000 } end
    endCache[questID] = info
    return info
end

ns.QuestEndInfo = EndInfo

-- Where to put a quest's turn-in "?": the turn-in NPC's spot from the bundled
-- data (closest to the game's own marker if it has one), else the game's marker.
local function TurnInSpot(q, poi)
    local info = EndInfo(q.questID)
    local npcName = info and info.npc and ns.StartsData.Names and ns.StartsData.Names[info.npc]
    local best, bestD
    if info then
        for _, sp in ipairs(info.spots) do
            local d = 0
            if poi then
                if sp.mapID == poi.mapID then d = (sp.x - poi.x) ^ 2 + (sp.y - poi.y) ^ 2 else d = math.huge end
            end
            if not bestD or d < bestD then best, bestD = sp, d end
        end
        if poi and bestD == math.huge then best = nil end -- data is on another map than the game's marker
    end
    if not best and poi then best = poi end
    if not best then return end
    return best.mapID, best.x, best.y, npcName
end

local HUB_RADIUS = 0.03 -- turn-ins closer than 3% of the map share one zoomed-out "?"
local turnInHubs = {}   -- { pin, probe, plains = {} }

local function AnyReady(list)
    for _, t in ipairs(list) do if t.ready then return true end end
    return false
end

-- Craftsman's Writs turn in at NPCs only QuestLite's data knows (from player
-- traces), so they're drawn even when turn-in markers are left to OneForAll.
local function IsWrit(questID)
    local q = ns.questByID[questID]
    return q and type(q.title) == "string" and q.title:find("^Craftsman's Writ") ~= nil
end

local function PlaceTurnIns(list)
    wipe(turnInHubs)
    ns.turnInCount = 0
    if not ns.db.turnInPins then
        local writs = {}
        for _, t in ipairs(list) do if IsWrit(t.questID) then writs[#writs + 1] = t end end
        list = writs
    end
    ns.turnInCount = #list
    local size = ns.db.pinSize or WORLD_SIZE
    -- 1) one spot per NPC (several quests to the same NPC share one "?")
    local spots, byKey = {}, {}
    for _, t in ipairs(list) do
        local key = ("%d:%.3f:%.3f"):format(t.mapID, t.x, t.y)
        local sp = byKey[key]
        if not sp then
            sp = { mapID = t.mapID, x = t.x, y = t.y, turnIns = {} }
            byKey[key] = sp; spots[#spots + 1] = sp
        end
        sp.turnIns[#sp.turnIns + 1] = t
    end
    -- 2) hubs: spots near each other on the same map
    local hubs = {}
    for _, sp in ipairs(spots) do
        local hub
        for _, h in ipairs(hubs) do
            if h.mapID == sp.mapID and math.abs(h.x - sp.x) < HUB_RADIUS and math.abs(h.y - sp.y) < HUB_RADIUS then hub = h break end
        end
        if not hub then hub = { mapID = sp.mapID, x = sp.x, y = sp.y, spots = {}, turnIns = {} }; hubs[#hubs + 1] = hub end
        hub.spots[#hub.spots + 1] = sp
        for _, t in ipairs(sp.turnIns) do hub.turnIns[#hub.turnIns + 1] = t end
    end
    for _, hub in ipairs(hubs) do
        local sx, sy = 0, 0
        for _, sp in ipairs(hub.spots) do sx, sy = sx + sp.x, sy + sp.y end
        hub.x, hub.y = sx / #hub.spots, sy / #hub.spots
        local ids = {}
        for _, t in ipairs(hub.turnIns) do ids[#ids + 1] = t.questID end
        table.sort(ids)
        local hubKey = "h" .. hub.mapID .. ":" .. table.concat(ids, ",")
        local entry = { plains = {} }
        if ns.db.pins then
            -- zoomed out: our style, one per hub
            local pin = AcquirePin("world", hubKey)
            pin:SetSize(size, size)
            -- the hub looks "ready" if anything in it is
            local lead = hub.turnIns[1]
            for _, t in ipairs(hub.turnIns) do if t.ready then lead = t break end end
            local q = ns.questByID[lead.questID]
            pin.questID = q.questID
            pin.turnIns = hub.turnIns
            StylePin(pin, q)
            if not lead.ready then
                SetTurnInAtlas(pin.icon)
                pin.icon:SetDesaturated(true)
                pin.ring:SetColorTexture(0.6, 0.6, 0.6, 1)
            else
                pin.icon:SetDesaturated(false)
            end
            pin.level:SetText(#hub.turnIns > 1 and tostring(#hub.turnIns) or "")
            pin.level:SetTextColor(0.4, 1, 0.4)
            pin:SetScript("OnEnter", TurnInOnEnter)
            if HBDPins:AddWorldMapIconMap(ADDON, pin, hub.mapID, hub.x, hub.y, HBD_PINS_WORLDMAP_SHOW_CONTINENT) then
                ns.pinCount = ns.pinCount + 1
            end
            entry.pin = pin
            local probe = AcquireProbe(hubKey)
            HBDPins:AddWorldMapIconMap(ADDON, probe, hub.mapID, math.min(hub.x + 0.01, 1), hub.y, HBD_PINS_WORLDMAP_SHOW_CONTINENT)
            entry.probe = probe
            -- zoomed in: Blizzard style over each turn-in NPC
            for _, sp in ipairs(hub.spots) do
                local plain = AcquirePlain("plain", ("s%d:%.3f:%.3f"):format(sp.mapID, sp.x, sp.y))
                local ps = math.floor(size * 0.8 + 0.5)
                plain:SetSize(ps, ps)
                plain.questID = sp.turnIns[1].questID
                plain.turnIns = sp.turnIns
                plain.icon:SetDesaturated(not AnyReady(sp.turnIns))
                HBDPins:AddWorldMapIconMap(ADDON, plain, sp.mapID, sp.x, sp.y, HBD_PINS_WORLDMAP_SHOW_CONTINENT)
                entry.plains[#entry.plains + 1] = plain
            end
        end
        if ns.db.minimap then
            for _, sp in ipairs(hub.spots) do
                local mini = AcquirePlain("plainMini", ("s%d:%.3f:%.3f"):format(sp.mapID, sp.x, sp.y))
                local ms = math.floor(size * 0.65 + 0.5)
                mini:SetSize(ms, ms)
                mini.questID = sp.turnIns[1].questID
                mini.turnIns = sp.turnIns
                mini.icon:SetDesaturated(not AnyReady(sp.turnIns))
                if HBDPins:AddMinimapIconMap(ADDON, mini, sp.mapID, sp.x, sp.y, true, false) then
                    ns.minimapPinCount = ns.minimapPinCount + 1
                end
            end
        end
        turnInHubs[#turnInHubs + 1] = entry
    end
    ns.ApplyTurnInZoom(true)
end

-- Switch between hub "?" and per-NPC "?" as the map zooms.
local ZOOM_IN_PX, ZOOM_OUT_PX = 20, 16 -- on-screen pixels per 1% of the map (with a little hysteresis)
local zoomedIn = false
function ns.ApplyTurnInZoom(force)
    local px
    for _, e in ipairs(turnInHubs) do
        if e.pin and e.probe and e.pin:IsVisible() and e.probe:IsVisible() then
            local x1 = e.pin:GetCenter()
            local x2 = e.probe:GetCenter()
            if x1 and x2 then
                px = math.abs(x2 * e.probe:GetEffectiveScale() - x1 * e.pin:GetEffectiveScale()) / UIParent:GetEffectiveScale()
                break
            end
        end
    end
    local want = zoomedIn
    if px then
        if px >= ZOOM_IN_PX then want = true elseif px < ZOOM_OUT_PX then want = false end
    end
    if want == zoomedIn and not force then return end
    zoomedIn = want
    for _, e in ipairs(turnInHubs) do
        if e.pin then e.pin:SetAlpha(zoomedIn and 0 or 1); e.pin:EnableMouse(not zoomedIn) end
        for _, p in ipairs(e.plains) do p:SetAlpha(zoomedIn and 1 or 0); p:EnableMouse(zoomedIn) end
    end
end

local zoomWatch = CreateFrame("Frame")
local zoomElapsed = 0
zoomWatch:SetScript("OnUpdate", function(_, elapsed)
    zoomElapsed = zoomElapsed + elapsed
    if zoomElapsed < 0.1 then return end
    zoomElapsed = 0
    if #turnInHubs > 0 and WorldMapFrame and WorldMapFrame:IsShown() then
        ns.Safe("turn-in zoom", ns.ApplyTurnInZoom)
    end
end)

-- Last drawn state; pins are only rebuilt when this changes, so quest log
-- updates that don't move or restyle a pin don't make them flicker.
local lastSig

local function Refresh()
    ns.questLoc = ns.questLoc or {}
    local found, loc = {}, {}
    local playerMap = ns.db and #ns.quests > 0 and C_Map.GetBestMapForUnit("player")
    if playerMap then
        local maps = C_Map.GetMapChildrenInfo(TopMapFor(playerMap), nil, true) or {}
        maps[#maps + 1] = { mapID = playerMap, mapType = Enum.UIMapType.Zone }
        for _, m in ipairs(maps) do
            if SCAN_TYPES[m.mapType] then
                for _, poi in ipairs(C_QuestLog.GetQuestsOnMap(m.mapID) or {}) do
                    local q = ns.questByID[poi.questID]
                    if q and not loc[poi.questID] and poi.x and poi.y then
                        loc[poi.questID] = { mapID = m.mapID, x = poi.x, y = poi.y }
                        found[#found + 1] = q
                    end
                end
            end
        end
    end
    ns.questLoc = loc

    -- Everything a pin shows: place, icon (next objective type), done state,
    -- level, focus, size and the on/off switches.
    local focused = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID() or 0
    local db = ns.db or {}
    -- (your level too: pin level colors change as you level up)
    local parts = { tostring(db.pins), tostring(db.minimap), tostring(db.pinSize), tostring(focused), tostring(db.turnInPins),
        tostring(UnitLevel and UnitLevel("player")) }
    for _, q in ipairs(found) do
        local l = loc[q.questID]
        parts[#parts + 1] = ("%d:%.3f:%.3f:%s:%s:%s"):format(q.questID, l.x, l.y,
            tostring(q.complete), tostring(ObjectiveType(q)), tostring(q.level))
    end
    -- Turn-ins: every quest ready to hand in, wherever its turn-in NPC is.
    -- A quest with nowhere to go for its objectives (Craftsman's Writs: the
    -- items are crafted or bought) shows its turn-in as a grey "?" until done.
    local turnIns = {}
    for _, q in ipairs(ns.quests) do
        if q.complete or not loc[q.questID] then
            local mapID, x, y, npcName = TurnInSpot(q, q.complete and loc[q.questID] or nil)
            if mapID then
                turnIns[#turnIns + 1] = { questID = q.questID, mapID = mapID, x = x, y = y, npcName = npcName, ready = q.complete }
                parts[#parts + 1] = ("T%d:%d:%.3f:%.3f:%s"):format(q.questID, mapID, x, y, tostring(q.complete))
            end
        end
    end
    local sig = table.concat(parts, "|")
    if sig == lastSig then return end
    local firstLocations = lastSig == nil
    lastSig = sig
    if firstLocations and ns.RedrawTracker then ns.RedrawTracker() end -- distances now known

    BeginPins()
    for _, q in ipairs(found) do
        local l = loc[q.questID]
        Place(q, l.mapID, l.x, l.y)
    end
    PlaceTurnIns(turnIns)
    EndPins()
end

local pending = false
local function QueueRefresh()
    if pending then return end
    pending = true
    C_Timer.After(0.5, function()
        pending = false
        ns.Safe("map pins", Refresh)
    end)
end

ns.onRebuild[#ns.onRebuild + 1] = QueueRefresh

-- Belt and braces: lift again whenever the world map opens (next frame,
-- after HereBeDragons has placed everything).
local mapHooked = false
ns.onLoaded[#ns.onLoaded + 1] = function()
    if mapHooked or not WorldMapFrame then return end
    mapHooked = true
    WorldMapFrame:HookScript("OnShow", function()
        C_Timer.After(0, function() ns.Safe("map pins", ns.LiftWorldPins) end)
    end)
    local OM = OpenMapAPI
    if OM and OM.major == 1 and OM.RegisterCallback then
        OM.RegisterCallback({}, "OpenMap_ViewChanged", function()
            ns.Safe("map pins", ns.LiftWorldPins)
        end)
    end
end

-- Pins drawn during a fight may not have taken their lift over OpenMap's
-- art: lift again once it ends.
local regen = CreateFrame("Frame")
regen:RegisterEvent("PLAYER_REGEN_ENABLED")
regen:SetScript("OnEvent", function()
    if OpenMapAPI and WorldMapFrame and WorldMapFrame:IsShown() then ns.Safe("map pins", ns.LiftWorldPins) end
end)

local zoneWatcher = CreateFrame("Frame")
zoneWatcher:RegisterEvent("ZONE_CHANGED_NEW_AREA")
zoneWatcher:RegisterEvent("PLAYER_ENTERING_WORLD")
zoneWatcher:RegisterEvent("SUPER_TRACKING_CHANGED")
zoneWatcher:SetScript("OnEvent", QueueRefresh)
