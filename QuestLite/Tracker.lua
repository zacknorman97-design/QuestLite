-- Questie-style quest tracker: quests grouped by zone, collapsible zones and
-- quests, per-quest untrack, right-click menus, movable, lockable.
-- Replaces Blizzard's objective tracker when "hideBlizzTracker" is on.

local ADDON, ns = ...

local PAD, HEADER = 2, 24

local function SetAtlasSafe(tex, atlas)
    if not tex then return end
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        tex:SetAtlas(atlas)
    end
end
local tracker, rows, rowPool = nil, {}, {}
local scroll = 0 -- first visible row (mouse wheel)

---------------------------------------------------------------------------
-- Saved state helpers
---------------------------------------------------------------------------
local function State()
    local db = ns.db
    db.untracked = db.untracked or {}        -- questID -> true
    db.collapsedZones = db.collapsedZones or {}
    db.openZones = db.openZones or {} -- opened by hand while auto-collapse is on
    db.collapsedQuests = db.collapsedQuests or {}
    db.trackerSort = db.trackerSort or "level"
    return db
end

local function IsTracked(id) return not State().untracked[id] end

local function SetTracked(id, on)
    State().untracked[id] = (not on) or nil
    ns.SetOption("tracker", ns.db.tracker) -- triggers a redraw
end

---------------------------------------------------------------------------
-- Stock styling (values from Forever's Blizzard_ObjectiveTracker source)
---------------------------------------------------------------------------
local FALLBACK = {
    Normal = { r = 0.8, g = 0.8, b = 0.8 },          NormalHighlight = { r = 1, g = 1, b = 1 },
    Header = { r = 0.75, g = 0.61, b = 0 },          HeaderHighlight = { r = 1, g = 0.82, b = 0 },
    Complete = { r = 0.6, g = 0.6, b = 0.6 },
}
local function Color(name)
    local t = OBJECTIVE_TRACKER_COLOR or FALLBACK
    return t[name] or FALLBACK[name]
end

local DASH = QUEST_DASH or "- "
local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:0|t" -- green check, sized to the text
local ATLAS = {
    topBar        = "ui-questtracker-primary-objective-header",
    zoneBar       = "UI-QuestTracker-Secondary-Objective-Header",
    collapseAll   = "ui-questtrackerbutton-collapse-all",
    expandAll     = "ui-questtrackerbutton-expand-all",
    zoneCollapse  = "ui-questtrackerbutton-secondary-collapse",
    zoneExpand    = "ui-questtrackerbutton-secondary-expand",
    filter        = "ui-questtrackerbutton-filter",
    redHighlight  = "ui-questtrackerbutton-red-highlight",
}

-- Quest title color the way Forever's tracker picks it: difficulty color only
-- when the "Quest difficulty color" map filter is on, otherwise header gold.
local function QuestColor(q)
    local o = QuestUtilsOverrides
    if o and o.GetQuestTitleDifficultyColor then
        local c = o.GetQuestTitleDifficultyColor(q.questID)
        if c then return c, c end
    end
    return Color("Header"), Color("HeaderHighlight")
end

-- Soft rounded panel: the same nine-slice Blizzard's objective tracker uses
-- for its Edit Mode background (layout "UniqueCornersLayout", kit
-- "common-opacity-background"). Returns nil if unavailable (flat fallback).
local SOFT_KIT = "common-opacity-background"
local function SoftPanel(parent, scale)
    if not (NineSliceUtil and NineSliceUtil.ApplyLayoutByName and C_Texture and C_Texture.GetAtlasInfo
            and C_Texture.GetAtlasInfo(SOFT_KIT .. "-NineSlice-Center")) then
        return nil
    end
    local ok, panel = pcall(function()
        local f = CreateFrame("Frame", nil, parent, "NineSlicePanelTemplate")
        NineSliceUtil.ApplyLayoutByName(f, "UniqueCornersLayout", SOFT_KIT)
        if scale then f:SetScale(scale) end
        return f
    end)
    return ok and panel or nil
end

local DifficultyColor = function(q) return ns.DifficultyColor(q) end

local function Brighter(c)
    return { r = math.min(1, c.r + 0.25), g = math.min(1, c.g + 0.25), b = math.min(1, c.b + 0.25) }
end

-- Font: copy the stock font object's face, flags and shadow, at our size.
-- Always set explicitly: rows are reused between zone headers and quest
-- lines, so relying on a previous font state leaks sizes between them.
local function ApplyFont(fs, fontObject, size)
    fontObject = fontObject or GameFontNormal
    if not fontObject then return end
    local file, stockSize, flags = fontObject:GetFont()
    fs:SetFontObject(fontObject)
    if file then fs:SetFont(file, size or stockSize, flags or "") end
    if fontObject.GetShadowOffset then
        fs:SetShadowOffset(fontObject:GetShadowOffset())
        fs:SetShadowColor(fontObject:GetShadowColor())
    end
end

---------------------------------------------------------------------------
-- Quest actions (all Blizzard's own functions, checked against Forever's UI source)
---------------------------------------------------------------------------
local function OpenInLog(id) ns.OpenQuest(id) end

local function Focus(id)
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then C_SuperTrack.SetSuperTrackedQuestID(id) end
end

function ns.CanShare(id)
    return IsInGroup() and C_QuestLog.IsPushableQuest and C_QuestLog.IsPushableQuest(id) or false
end

local function Share(id)
    if not IsInGroup() then ns.Print("You need to be in a group to share a quest.") return end
    if not ns.CanShare(id) then ns.Print("This quest can't be shared.") return end
    if QuestMapQuestOptions_ShareQuest then QuestMapQuestOptions_ShareQuest(id) end
end

local function Abandon(id)
    if QuestMapQuestOptions_AbandonQuest then QuestMapQuestOptions_AbandonQuest(id) end
end

local function LinkToChat(id)
    local link = GetQuestLink and GetQuestLink(id)
    if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
end

---------------------------------------------------------------------------
-- Menus
---------------------------------------------------------------------------
local function QuestMenu(owner, q)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(q.tag .. q.title)
        root:CreateButton("Untrack", function() SetTracked(q.questID, false) end)
        root:CreateButton("Focus (waypoint)", function() Focus(q.questID) end)
        root:CreateButton("Open in quest log / map", function() OpenInLog(q.questID) end)
        root:CreateCheckbox("Show objective area on map",
            function() return ns.IsAreaShown(q.questID) end,
            function() ns.ToggleArea(q.questID) end)
        local share = root:CreateButton("Share quest  |cff999999(Shift-right-click)|r", function() Share(q.questID) end)
        if share.SetEnabled then share:SetEnabled(ns.CanShare(q.questID)) end
        root:CreateButton("|cffff6060Abandon|r", function() Abandon(q.questID) end)
    end)
end

local function Redraw() if tracker then tracker:Refresh() end end

-- Timed quests count down once a second while one is in the tracker.
local ticker = CreateFrame("Frame")
local tick = 0
ticker:SetScript("OnUpdate", function(_, elapsed)
    if not ns.timedQuests then return end
    tick = tick + elapsed
    if tick < 1 then return end
    tick = 0
    if not InCombatLockdown() or not (ns.db and ns.db.itemButtons) then Redraw() end
end)
ns.RedrawTracker = Redraw

-- Abandon every quest in a zone, after one confirmation. Spaced slightly so
-- the server takes each one.
local function QuestsInZone(zone)
    local ids = {}
    for _, q in ipairs(ns.quests) do
        if (q.header or OTHER or "Other") == zone then ids[#ids + 1] = q.questID end
    end
    return ids
end

local function AbandonAll(ids)
    for i, id in ipairs(ids) do
        C_Timer.After((i - 1) * 0.25, function()
            if not C_QuestLog.GetLogIndexForQuestID(id) then return end -- already gone
            C_QuestLog.SetSelectedQuest(id)
            C_QuestLog.SetAbandonQuest()
            C_QuestLog.AbandonQuest()
        end)
    end
end

StaticPopupDialogs["QUESTLITE_ABANDON_ZONE"] = {
    text = "Abandon all %d quests in %s?\n\nAny quest items for them will be destroyed.",
    button1 = YES or "Yes",
    button2 = NO or "No",
    OnAccept = function(self, data) AbandonAll(data or self.data) end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    showAlert = true,
}

local IsCollapsed, ToggleZone -- defined further down, next to the zone grouping

local function ZoneMenu(owner, zone)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local db = State()
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(zone)
        local st = ns.TrackerZoneState
        root:CreateButton(IsCollapsed(db, zone, st.here, st.isClass) and "Expand" or "Collapse", function()
            ToggleZone(db, zone)
            Redraw()
        end)
        root:CreateButton("Untrack all in zone", function()
            for _, id in ipairs(QuestsInZone(zone)) do db.untracked[id] = true end
            Redraw()
        end)
        root:CreateDivider()
        root:CreateButton("|cffff6060Abandon all quests in zone|r", function()
            local ids = QuestsInZone(zone)
            if #ids > 0 then StaticPopup_Show("QUESTLITE_ABANDON_ZONE", #ids, zone, ids) end
        end)
    end)
end

local function TrackerMenu(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local db = State()
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("QuestLite tracker")
        local sort = root:CreateButton("Sort quests in a zone by")
        for _, s in ipairs({ { "level", "Level" }, { "name", "Name" }, { "progress", "Progress" } }) do
            sort:CreateRadio(s[2], function() return db.trackerSort == s[1] end,
                function() db.trackerSort = s[1]; Redraw() end)
        end
        local zsort = root:CreateButton("Sort zones by")
        for _, z in ipairs({ { "nearest", "Nearest first" }, { "level", "Level (highest quest)" }, { "alpha", "Name" } }) do
            zsort:CreateRadio(z[2], function()
                local cur = db.zoneSort or "nearest"
                if cur == "game" then cur = "nearest" end
                return cur == z[1]
            end,
                function() db.zoneSort = z[1]; Redraw() end)
        end
        root:CreateCheckbox("Auto-collapse other zones", function() return db.autoCollapse end,
            function() wipe(db.openZones); ns.SetOption("autoCollapse", not db.autoCollapse) end)
        root:CreateCheckbox("Hide finished objectives", function() return db.hideDone end,
            function() ns.SetOption("hideDone", not db.hideDone) end)
        root:CreateCheckbox("Lock position", function() return db.trackerLock end,
            function() ns.SetOption("trackerLock", not db.trackerLock) end)
        root:CreateCheckbox("Hide Blizzard tracker", function() return db.hideBlizzTracker end,
            function() ns.SetOption("hideBlizzTracker", not db.hideBlizzTracker) end)
        root:CreateButton("Appearance (text size, opacity, size)...", function() ns.OpenSettings() end)
        root:CreateDivider()
        root:CreateButton("Where to level...", function() ns.ShowWindow("where") end)
        root:CreateButton("Dungeon prep...", function() ns.ShowWindow("dungeons") end)
        root:CreateButton("Reputation quests...", function() ns.ShowWindow("rep") end)
        root:CreateButton("Class quests...", function() ns.ShowWindow("class") end)
        root:CreateButton("Party...", function() ns.ShowWindow("party") end)
        root:CreateDivider()
        root:CreateButton("Collapse all zones", function()
            for _, q in ipairs(ns.quests) do if q.header then db.collapsedZones[q.header] = true end end
            Redraw()
        end)
        root:CreateButton("Expand all zones", function()
            wipe(db.collapsedZones)
            for _, q in ipairs(ns.quests) do if q.header then db.openZones[q.header] = true end end
            Redraw()
        end)

        local hidden = {}
        for _, q in ipairs(ns.quests) do
            if not IsTracked(q.questID) then hidden[#hidden + 1] = q end
        end
        if #hidden > 0 then
            local sub = root:CreateButton(("Untracked quests (%d)"):format(#hidden))
            for _, q in ipairs(hidden) do
                sub:CreateButton(q.tag .. q.title, function() SetTracked(q.questID, true) end)
            end
            sub:CreateButton("Track all", function() wipe(db.untracked); Redraw() end)
        end
    end)
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function RowOnClick(row, mouse)
    local db = State()
    local d = row.data
    if IsControlKeyDown() then return end
    if d.kind == "zone" then
        if mouse == "RightButton" then
            ZoneMenu(row, d.zone)
        else
            ToggleZone(db, d.zone)
            Redraw()
        end
    elseif d.kind == "quest" or d.kind == "objective" then
        local id = d.q.questID
        if IsControlKeyDown() then
            return -- Ctrl is for dragging the window
        elseif mouse == "RightButton" and IsShiftKeyDown() then
            Share(id)
        elseif mouse == "RightButton" then
            QuestMenu(row, d.q)
        elseif IsShiftKeyDown() then
            LinkToChat(id)
        elseif IsAltKeyDown() and d.kind == "quest" then
            db.collapsedQuests[id] = not db.collapsedQuests[id] or nil
            Redraw()
        else
            OpenInLog(id)
        end
    end
end

local function RowOnEnter(row)
    local d = row.data
    if d.kind ~= "quest" and d.kind ~= "objective" then return end
    GameTooltip:SetOwner(row, "ANCHOR_LEFT")
    local c = QuestColor(d.q)
    GameTooltip:SetText(d.q.tag .. d.q.title, c.r, c.g, c.b)
    ns.AddQuestDetails(GameTooltip, d.q)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Shift-right-click: share quest", 0.3, 0.9, 0.3)
    GameTooltip:Show()
end

-- Moving: drag the title bar (when unlocked), or Ctrl-drag anywhere (always).
local function DragStart()
    if IsControlKeyDown() or not State().trackerLock then
        tracker:StartMoving()
        tracker.moving = true
    end
end

-- Always pin the tracker by its TOP-LEFT corner, so height changes only
-- grow or shrink it downward and the top edge never moves.
local function AnchorTopLeft()
    local left, top = tracker:GetLeft(), tracker:GetTop()
    if not left or not top then return end
    tracker:ClearAllPoints()
    tracker:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    State().trackerPos = { "TOPLEFT", "BOTTOMLEFT", left, top }
end

local function SavePositionNow() AnchorTopLeft() end

local function DragStop()
    if not tracker.moving then return end
    tracker.moving = nil
    tracker:StopMovingOrSizing()
    SavePositionNow()
end

local function RowDragStart()
    if IsControlKeyDown() then DragStart() end
end

local function AcquireRow()
    local row = table.remove(rowPool)
    if not row then
        row = CreateFrame("Button", nil, tracker.content)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.back = row:CreateTexture(nil, "BACKGROUND", nil, -1) -- flat fallback backing
        row.back:SetAllPoints()
        -- Soft backing lives on the content frame, one level under the row.
        row.soft = SoftPanel(tracker.content, 0.5)
        if row.soft then
            row.soft:SetPoint("TOPLEFT", row, "TOPLEFT", -3, 1)
            row.soft:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 3, -1)
            row.soft:SetFrameLevel(tracker.content:GetFrameLevel())
            row:SetFrameLevel(tracker.content:GetFrameLevel() + 2)
            row.soft:Hide()
        end
        row.bar = row:CreateTexture(nil, "BACKGROUND")   -- zone header art
        row.bar:SetAllPoints()
        row.toggle = row:CreateTexture(nil, "ARTWORK")   -- zone collapse/expand icon
        row.toggle:SetSize(16, 16)
        row.toggle:SetPoint("RIGHT", -2, 0)
        row.text = row:CreateFontString(nil, "OVERLAY")
        row.text:SetPoint("LEFT", 0, 0)
        row.text:SetPoint("RIGHT", row.toggle, "LEFT", -4, 0)
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        row:RegisterForDrag("LeftButton")
        row:SetScript("OnDragStart", RowDragStart)
        row:SetScript("OnDragStop", DragStop)
        row:SetScript("OnClick", RowOnClick)
        row:SetScript("OnEnter", function(self)
            local h = self.colorHL
            if h then self.text:SetTextColor(h.r, h.g, h.b) end
            RowOnEnter(self)
        end)
        row:SetScript("OnLeave", function(self)
            local c = self.color
            if c then self.text:SetTextColor(c.r, c.g, c.b) end
            GameTooltip:Hide()
        end)
    end
    row:Show()
    rows[#rows + 1] = row
    return row
end

local function ReleaseRows()
    for _, row in ipairs(rows) do
        row:Hide()
        if row.soft then row.soft:Hide() end
        rowPool[#rowPool + 1] = row
    end
    wipe(rows)
end

---------------------------------------------------------------------------
-- Building the list
---------------------------------------------------------------------------
local function Progress(q)
    local done, total = 0, 0
    for _, o in ipairs(q.objectives) do
        total = total + 1
        if o.finished then done = done + 1 end
    end
    return total > 0 and done / total or (q.complete and 1 or 0)
end

local SORTERS = {
    level = function(a, b)
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
        return a.title < b.title
    end,
    name = function(a, b) return a.title < b.title end,
    progress = function(a, b)
        local pa, pb = Progress(a), Progress(b)
        if pa ~= pb then return pa > pb end
        return a.title < b.title
    end,
}

-- "Too high": the game's red (Impossible) difficulty, or 5+ levels above you.
local function IsTooHigh(q)
    local RCD = Enum and Enum.RelativeContentDifficulty
    if RCD and C_PlayerInfo and C_PlayerInfo.GetContentDifficultyQuestForPlayer then
        return C_PlayerInfo.GetContentDifficultyQuestForPlayer(q.questID) == RCD.Impossible
    end
    return q.level and UnitLevel and (q.level - UnitLevel("player")) >= 5 or false
end

local function GroupByZone()
    local zones, order = {}, {}
    for _, q in ipairs(ns.quests) do
        if IsTracked(q.questID) then
            local zone = q.header or OTHER or "Other"
            if not zones[zone] then
                zones[zone] = {}
                order[#order + 1] = zone
            end
            table.insert(zones[zone], q)
        end
    end
    -- Zone order. "game" keeps the order the game's own quest log uses (the
    -- client sorts the log; ns.quests is read in that order). Your current
    -- zone always goes first, like the stock log puts the viewed map first.
    local here = GetRealZoneText and GetRealZoneText()
    local mode = State().zoneSort or "nearest"
    if mode == "game" then mode = "nearest" end -- old setting name
    local rank, topLevel = {}, {}
    for i, zone in ipairs(order) do
        rank[zone] = i
        local lvl = 0
        for _, q in ipairs(zones[zone]) do lvl = math.max(lvl, q.level or 0) end
        topLevel[zone] = lvl
    end

    -- Nearest first: distance (world yards) from you to the zone's closest
    -- quest location. Zones on another continent, or with no known location,
    -- come after, in the quest log's order.
    local dist = {}
    local HBD = LibStub and LibStub("HereBeDragons-2.0", true)
    if mode == "nearest" and HBD and ns.questLoc then
        local px, py, pInst = HBD:GetPlayerWorldPosition()
        if px and not ns.IsSecret(px) then
            for _, zone in ipairs(order) do
                local best
                for _, q in ipairs(zones[zone]) do
                    local l = ns.questLoc[q.questID]
                    if l then
                        local x, y, inst = HBD:GetWorldCoordinatesFromZone(l.x, l.y, l.mapID)
                        if x and inst == pInst then
                            local d = (x - px) ^ 2 + (y - py) ^ 2
                            if not best or d < best then best = d end
                        end
                    end
                end
                dist[zone] = best
            end
        end
    end
    -- Class quests (heading = a class name, e.g. "Paladin") always go first,
    -- then the zone you're in.
    local function IsClassZone(zone)
        for _, t in ipairs({ LOCALIZED_CLASS_NAMES_MALE, LOCALIZED_CLASS_NAMES_FEMALE }) do
            if type(t) == "table" then
                for _, name in pairs(t) do if name == zone then return true end end
            end
        end
        return zone == (UnitClass and UnitClass("player"))
    end
    -- Profession quests (heading = one of your professions) always go last.
    local professions = {}
    if GetProfessions and GetProfessionInfo then
        for _, index in pairs({ GetProfessions() }) do
            local ok, name = pcall(GetProfessionInfo, index)
            if ok and name then professions[name] = true end
        end
    end
    local isClass, isProf, allHigh = {}, {}, {}
    local pushHigh = State().tooHighLast
    for _, zone in ipairs(order) do
        isClass[zone] = IsClassZone(zone)
        isProf[zone] = professions[zone] or false
        local all = pushHigh and #zones[zone] > 0
        if all then
            for _, q in ipairs(zones[zone]) do
                if q.complete or not IsTooHigh(q) then all = false break end
            end
        end
        allHigh[zone] = all or false
    end
    table.sort(order, function(a, b)
        if isClass[a] ~= isClass[b] then return isClass[a] end
        if isProf[a] ~= isProf[b] then return isProf[b] end
        if allHigh[a] ~= allHigh[b] then return allHigh[b] end -- zones with only too-high quests
        if a == here then return b ~= here end
        if b == here then return false end
        if mode == "alpha" then return a < b end
        if mode == "level" and topLevel[a] ~= topLevel[b] then return topLevel[a] < topLevel[b] end
        if mode == "nearest" then
            local da, db_ = dist[a], dist[b]
            if da and db_ and da ~= db_ then return da < db_ end
            if (da ~= nil) ~= (db_ ~= nil) then return da ~= nil end -- known distance first
        end
        return rank[a] < rank[b]
    end)
    -- Ready-to-turn-in quests first in each zone, then the chosen sort.
    local base = SORTERS[State().trackerSort] or SORTERS.level
    local tooHighLast = State().tooHighLast
    local high = {}
    for _, list in pairs(zones) do
        for _, q in ipairs(list) do high[q.questID] = tooHighLast and IsTooHigh(q) or false end
    end
    local function sorter(a, b)
        if a.complete ~= b.complete then return a.complete end
        if high[a.questID] ~= high[b.questID] then return high[b.questID] end -- too high last
        return base(a, b)
    end
    for _, list in pairs(zones) do table.sort(list, sorter) end
    return zones, order, here, isClass
end

-- Collapsed by hand, or (with "auto-collapse other zones" on) any zone that
-- isn't where you are or your class quests, unless you opened it.
local lastHere, lastHereSet
IsCollapsed = function(db, zone, here, isClass)
    if db.collapsedZones[zone] then return true end
    if db.autoCollapse and not db.openZones[zone] and zone ~= here and not (isClass and isClass[zone]) then return true end
    return false
end
ns.TrackerZoneState = { here = nil, isClass = {} }

ToggleZone = function(db, zone)
    local st = ns.TrackerZoneState
    if IsCollapsed(db, zone, st.here, st.isClass) then
        db.collapsedZones[zone] = nil
        db.openZones[zone] = true
    else
        db.collapsedZones[zone] = true
        db.openZones[zone] = nil
    end
end

-- Build every row first, then draw only the slice that fits the window.
local function BuildSpecs(db)
    local specs = {}
    ns.timedQuests = false
    local zones, order, here, isClass = GroupByZone()
    -- Moving to a new zone re-applies auto-collapse.
    if lastHereSet and here ~= lastHere then wipe(db.openZones) end
    lastHere, lastHereSet = here, true
    ns.TrackerZoneState.here, ns.TrackerZoneState.isClass = here, isClass or {}
    local count = 0
    for zi, zone in ipairs(order) do
        local list = zones[zone]
        count = count + #list
        local collapsed = IsCollapsed(db, zone, here, isClass)
        -- Collapsed zones show a check when something inside is ready to turn in.
        local ready = false
        if collapsed then
            for _, q in ipairs(list) do if q.complete then ready = true break end end
        end
        -- Header takes the difficulty color of the zone's highest-level quest.
        local top
        for _, q in ipairs(list) do
            if not top or (q.level or 0) > (top.level or 0) then top = q end
        end
        local zc = top and DifficultyColor(top) or Color("HeaderHighlight")
        specs[#specs + 1] = { kind = "zone", collapsed = collapsed, indent = 0,
            color = zc, colorHL = Brighter(zc),
            text = zone .. " |cff999999(" .. #list .. ")|r" .. (ready and (" " .. CHECK) or ""),
            data = { kind = "zone", zone = zone } }
        if not collapsed then
            for qi, q in ipairs(list) do
                local c, ch = QuestColor(q)
                -- Party prefix exactly like Blizzard's log: "[2] [5] Title"
                local party = #ns.PartyOnQuest(q.questID)
                local prefix = party > 0 and ("[" .. party .. "] ") or ""
                local check = q.complete and (CHECK .. " ") or ""
                specs[#specs + 1] = { kind = "quest", indent = 4, color = c, colorHL = ch,
                    gapBefore = qi > 1 and 3 or 1,
                    text = check .. prefix .. q.tag .. q.title, data = { kind = "quest", q = q } }
                -- Failed quests say so (always shown, even collapsed).
                if C_QuestLog.IsFailed and C_QuestLog.IsFailed(q.questID) then
                    local red = RED_FONT_COLOR or { r = 1, g = 0.1, b = 0.1 }
                    specs[#specs + 1] = { kind = "objective", indent = 14, color = red, colorHL = red,
                        text = DASH .. (FAILED or "Failed"), data = { kind = "objective", q = q } }
                end
                -- Timed quests: time left, red in the last minute.
                local total, elapsed = nil, nil
                if C_QuestLog.GetTimeAllowed and not q.complete then
                    local ok, t, e = pcall(C_QuestLog.GetTimeAllowed, q.questID)
                    if ok and type(t) == "number" and type(e) == "number" and t > 0 then total, elapsed = t, e end
                end
                if total then
                    local left = math.floor(math.max(0, total - elapsed))
                    ns.timedQuests = true
                    local col = left <= 60 and (RED_FONT_COLOR or { r = 1, g = 0.1, b = 0.1 }) or Color("Normal")
                    local clock = left >= 3600 and ("%d:%02d:%02d"):format(math.floor(left / 3600), math.floor((left % 3600) / 60), left % 60)
                        or ("%d:%02d"):format(math.floor(left / 60), left % 60)
                    specs[#specs + 1] = { kind = "objective", indent = 14, color = col, colorHL = col,
                        text = DASH .. "Time left: " .. clock, data = { kind = "objective", q = q } }
                end
                -- Quests that cost gold: what you have toward what's needed.
                local need = C_QuestLog.GetRequiredMoney and C_QuestLog.GetRequiredMoney(q.questID) or 0
                if need > 0 and not q.complete and not db.collapsedQuests[q.questID] and GetMoneyString then
                    local have = math.min(GetMoney(), need)
                    local col = have >= need and Color("Complete") or Color("Normal")
                    specs[#specs + 1] = { kind = "objective", indent = 14, color = col, colorHL = Color("NormalHighlight"),
                        text = DASH .. GetMoneyString(have) .. " / " .. GetMoneyString(need),
                        data = { kind = "objective", q = q } }
                end
                -- Finished quests always show their turn-in line, even collapsed.
                if q.complete or not db.collapsedQuests[q.questID] then
                    if q.complete then
                        -- Stock tracker shows the turn-in text instead of objectives.
                        local index = C_QuestLog.GetLogIndexForQuestID(q.questID)
                        local done = index and GetQuestLogCompletionText and GetQuestLogCompletionText(index)
                        if done == "" then done = nil end
                        local green = GREEN_FONT_COLOR or { r = 0.1, g = 1, b = 0.1 }
                        local greenHL = { r = math.min(1, green.r + 0.3), g = 1, b = math.min(1, green.b + 0.3) }
                        specs[#specs + 1] = { kind = "objective", indent = 14,
                            color = green, colorHL = greenHL,
                            text = DASH .. (done or QUEST_WATCH_QUEST_READY or "Ready for turn-in"),
                            data = { kind = "objective", q = q } }
                    else
                        for _, o in ipairs(q.objectives) do
                            if o.text and not (db.hideDone and o.finished) then
                                local col = o.finished and Color("Complete") or Color("Normal")
                                specs[#specs + 1] = { kind = "objective", indent = 14,
                                    color = col, colorHL = Color("NormalHighlight"),
                                    text = DASH .. o.text, data = { kind = "objective", q = q } }
                            end
                        end
                    end
                end
            end
        end
    end
    return specs, count
end

local function ItemButtons(self, list)
    if ns.LayoutItemButtons then ns.Safe("item buttons", ns.LayoutItemButtons, list, self) end
end

local function Refresh(self)
    -- Secure item buttons can't move in combat, so while they're showing the
    -- list keeps its layout until combat ends (then catches up).
    if InCombatLockdown() and ns.ItemButtonsActive and ns.ItemButtonsActive() then
        self.deferred = true
        return
    end
    self.deferred = nil
    ReleaseRows()
    local db = State()
    if not db.tracker then self:Hide(); ItemButtons(self, {}); return end
    self:Show()

    local zoneSize, textSize = db.trackerZoneSize or 14, db.trackerFontSize or 12
    self:SetWidth(db.trackerWidth or 250)
    local bgAlpha = (db.trackerBgAlpha or 25) / 100
    if self.soft then
        self.soft:SetAlpha(bgAlpha)
        self.soft:SetShown(bgAlpha > 0)
    else
        self.bg:SetColorTexture(0, 0, 0, bgAlpha)
    end
    self.grip:SetShown(not db.trackerLock and not db.trackerMinimized)

    local specs, count = BuildSpecs(db)
    -- Quest log capacity, e.g. (27/40): orange near the cap, red when full.
    local _, inLog = C_QuestLog.GetNumQuestLogEntries()
    local cap = C_QuestLog.GetMaxNumQuestsCanAccept and C_QuestLog.GetMaxNumQuestsCanAccept()
    local capText
    if inLog and cap and cap > 0 then
        local color = "999999"
        if inLog >= cap then color = "ff4040" elseif inLog >= cap - 3 then color = "ff9933" end
        capText = (" |cff%s(%d/%d)|r"):format(color, inLog, cap)
    else
        capText = (" |cff999999(%d)|r"):format(count)
    end
    self.title:SetText((QUESTS_LABEL or "Quests") .. capText)
    SetAtlasSafe(self.minimize:GetNormalTexture(), db.trackerMinimized and ATLAS.expandAll or ATLAS.collapseAll)
    SetAtlasSafe(self.minimize:GetPushedTexture(), (db.trackerMinimized and ATLAS.expandAll or ATLAS.collapseAll) .. "-pressed")

    if db.trackerMinimized then
        self:SetHeight(HEADER)
        ItemButtons(self, {})
        return
    end

    local maxY = (db.trackerMaxHeight or 725) - HEADER - PAD

    -- Row heights, total height, and the furthest we can scroll while the
    -- last row still sits at the bottom (so the window never shrinks).
    local heights, total = {}, 0
    for i, spec in ipairs(specs) do
        local zone = spec.kind == "zone"
        heights[i] = (zone and zoneSize + 7 or textSize + 3) + (spec.gapBefore or 0)
        total = total + heights[i]
    end
    local overflow = total > maxY
    local maxScroll = 0
    if overflow then
        local tail = 0
        maxScroll = #specs
        for i = #specs, 1, -1 do
            if tail + heights[i] > maxY then break end
            tail = tail + heights[i]
            maxScroll = i - 1
        end
    end
    scroll = math.max(0, math.min(scroll, maxScroll))

    local y, shown = 0, 0
    for i = scroll + 1, #specs do
        local spec = specs[i]
        local zone = spec.kind == "zone"
        local h = heights[i]
        if y + h > maxY then break end
        local gap = (i == scroll + 1) and 0 or (spec.gapBefore or 0)
        local row = AcquireRow()
        row:SetHeight(h - (spec.gapBefore or 0))
        row:SetPoint("TOPLEFT", self.content, "TOPLEFT", spec.indent, -(y + gap))
        row:SetPoint("RIGHT", self.content, "RIGHT", 0, 0)
        if zone then
            ApplyFont(row.text, ObjectiveTrackerHeaderFont, zoneSize)
            row.text:SetPoint("LEFT", 7, 0)
            SetAtlasSafe(row.bar, ATLAS.zoneBar); row.bar:Show()
            local backing = (db.trackerZoneBack or 25) / 100
            if row.soft then
                row.soft:SetAlpha(backing)
                row.soft:SetShown(backing > 0)
                row.back:Hide()
            else
                row.back:SetColorTexture(0, 0, 0, backing)
                row.back:SetShown(backing > 0)
            end
            SetAtlasSafe(row.toggle, spec.collapsed and ATLAS.zoneExpand or ATLAS.zoneCollapse); row.toggle:Show()
        else
            ApplyFont(row.text, ObjectiveTrackerLineFont, textSize)
            row.text:SetPoint("LEFT", 0, 0)
            row.bar:Hide(); row.toggle:Hide(); row.back:Hide()
            if row.soft then row.soft:Hide() end
        end
        row.text:SetText(spec.text)
        row.color, row.colorHL = spec.color, spec.colorHL
        row.text:SetTextColor(spec.color.r, spec.color.g, spec.color.b)
        row.data = spec.data
        h = h - (spec.gapBefore or 0) + gap
        y = y + h
        shown = shown + 1
    end
    self.more = overflow
    -- Overflowing lists keep the full window height while scrolling.
    local bodyHeight = overflow and maxY or y
    self.content:SetHeight(math.max(bodyHeight, 1))
    self:SetHeight(HEADER + bodyHeight + PAD)

    -- Quest item buttons next to the quest rows now on screen.
    local list = {}
    for _, row in ipairs(rows) do
        if row.data and row.data.kind == "quest" then list[#list + 1] = { q = row.data.q, row = row } end
    end
    ItemButtons(self, list)
end

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------
local function SavePosition() AnchorTopLeft() end

local function Create()
    tracker = CreateFrame("Frame", "QuestLiteTracker", UIParent)
    tracker:SetWidth(State().trackerWidth or 250)
    tracker:SetClampedToScreen(true)
    tracker:SetMovable(true)
    tracker:SetResizable(true)
    if tracker.SetResizeBounds then tracker:SetResizeBounds(180, 60, 600, 1200) end
    tracker:SetFrameStrata("LOW")

    local pos = State().trackerPos
    if pos then
        tracker:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        tracker:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -80, -240)
    end
    tracker:SetHeight(100)
    -- Convert any older saved anchor (or the default) to a top-left one.
    -- Done next frame, once the frame has real coordinates.
    C_Timer.After(0, AnchorTopLeft)

    tracker.bg = tracker:CreateTexture(nil, "BACKGROUND")   -- flat fallback
    tracker.bg:SetAllPoints()
    tracker.bg:SetColorTexture(0, 0, 0, 0)
    tracker.soft = SoftPanel(tracker)                      -- stock soft panel
    if tracker.soft then
        tracker.soft:SetPoint("TOPLEFT", -4, 3)
        tracker.soft:SetPoint("BOTTOMRIGHT", 4, -4)
    end

    -- Mouse wheel scrolls when the list is taller than the window.
    tracker:EnableMouseWheel(true)
    tracker:SetScript("OnMouseWheel", function(_, delta)
        scroll = scroll - delta * 2
        Redraw()
    end)

    -- Bottom-right corner: drag to set width and max height.
    local grip = CreateFrame("Button", nil, tracker)
    grip:SetSize(14, 14)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() tracker:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        tracker:StopMovingOrSizing()
        local db = State()
        db.trackerWidth = math.floor(tracker:GetWidth() + 0.5)
        db.trackerMaxHeight = math.floor(tracker:GetHeight() + 0.5)
        SavePosition(tracker)
        Redraw()
    end)
    tracker.grip = grip

    -- Header: drag to move, right-click for tracker options.
    local header = CreateFrame("Button", nil, tracker)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:RegisterForClicks("RightButtonUp")
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", DragStart)
    header:SetScript("OnDragStop", DragStop)

    -- Ctrl-drag on the background too.
    tracker:EnableMouse(true)
    tracker:RegisterForDrag("LeftButton")
    tracker:SetScript("OnDragStart", function() if IsControlKeyDown() then DragStart() end end)
    tracker:SetScript("OnDragStop", DragStop)
    header:SetScript("OnClick", function(self) TrackerMenu(self) end)

    -- Stock top bar: header art, header font, collapse-all + filter buttons.
    header:SetHeight(HEADER)
    local bar = header:CreateTexture(nil, "BACKGROUND")
    bar:SetPoint("TOPLEFT", -2, 0)
    bar:SetPoint("BOTTOMRIGHT", 2, 0)
    SetAtlasSafe(bar, ATLAS.topBar)

    tracker.title = header:CreateFontString(nil, "OVERLAY")
    ApplyFont(tracker.title, ObjectiveTrackerHeaderFont or GameFontNormal)
    tracker.title:SetPoint("LEFT", 7, 0)
    local tc = NORMAL_FONT_COLOR or Color("HeaderHighlight")
    tracker.title:SetTextColor(tc.r, tc.g, tc.b)

    local minimize = CreateFrame("Button", nil, header)
    minimize:SetSize(16, 16)
    minimize:SetPoint("RIGHT", -1, 0)
    minimize:SetNormalTexture("Interface\\Buttons\\UI-MinusButton-Up")
    minimize:SetPushedTexture("Interface\\Buttons\\UI-MinusButton-Down")
    minimize:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
    SetAtlasSafe(minimize:GetHighlightTexture(), ATLAS.redHighlight)
    minimize:SetScript("OnClick", function()
        ns.db.trackerMinimized = not ns.db.trackerMinimized
        Redraw()
    end)
    tracker.minimize = minimize

    local filter = CreateFrame("Button", nil, header)
    filter:SetSize(16, 16)
    filter:SetPoint("RIGHT", minimize, "LEFT", -2, 0)
    filter:SetNormalTexture("Interface\\Buttons\\UI-GuildButton-OfficerNote-Up")
    SetAtlasSafe(filter:GetNormalTexture(), ATLAS.filter)
    filter:SetPushedTexture("Interface\\Buttons\\UI-GuildButton-OfficerNote-Up")
    SetAtlasSafe(filter:GetPushedTexture(), ATLAS.filter .. "-pressed")
    filter:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
    SetAtlasSafe(filter:GetHighlightTexture(), ATLAS.redHighlight)
    filter:SetScript("OnClick", function(self) TrackerMenu(self) end)

    tracker.content = CreateFrame("Frame", nil, tracker)
    tracker.content:SetPoint("TOPLEFT", PAD, -(HEADER + 2))
    -- Layering: soft panel at the bottom, then the title bar and the rows.
    local base = tracker:GetFrameLevel() or 1
    if tracker.soft then tracker.soft:SetFrameLevel(base) end
    header:SetFrameLevel(base + 3)
    tracker.content:SetFrameLevel(base + 3)
    tracker.content:SetPoint("RIGHT", -PAD, 0)

    tracker.Refresh = Refresh
end

---------------------------------------------------------------------------
-- Blizzard tracker hiding (never touched in combat: it holds secure item buttons)
---------------------------------------------------------------------------
-- Hiding Blizzard's tracker: Hide() alone isn't enough, because Blizzard's
-- own code calls Show() on it during combat, when we're not allowed to hide
-- it again. Instead it's moved (out of combat) into a hidden holder frame:
-- whatever Blizzard shows inside it stays invisible, in or out of combat.
local pendingBlizz = false
local holder = CreateFrame("Frame", nil, UIParent)
holder:Hide()
local originalParent

local hooked = false
local function WantHidden() return ns.db and ns.db.tracker and ns.db.hideBlizzTracker end

local function ApplyBlizzard()
    local frame = ObjectiveTrackerFrame
    if not frame then return end
    local hide = WantHidden()
    -- See-through right away, even in combat (allowed there), so it never flashes up.
    frame:SetAlpha(hide and 0 or 1)
    if InCombatLockdown() then pendingBlizz = true; return end
    pendingBlizz = false
    if hide then
        if frame:GetParent() ~= holder then
            local p = frame:GetParent()
            if p and p ~= holder then originalParent = p end
            originalParent = originalParent or UIParent
            frame:SetParent(holder)
        end
    elseif originalParent and frame:GetParent() == holder then
        frame:SetParent(originalParent)
        frame:Show()
    end
end

-- Blizzard's tracker is a "managed" frame: the game's layout code moves it
-- back onto the screen (SetParent/Show) on zoning, loading screens and layout
-- changes, which used to bring it back. Catch that and put it away again.
local function HookBlizzard()
    local frame = ObjectiveTrackerFrame
    if hooked or not frame then return end
    hooked = true
    local queued, fixes = false, 0
    local function Recheck()
        if not WantHidden() then return end
        frame:SetAlpha(0)
        if frame:GetParent() ~= holder then
            if InCombatLockdown() then pendingBlizz = true
            elseif not queued and fixes < 5 then -- one fix-up at a time, at most 5 in a row
                queued = true
                fixes = fixes + 1
                if fixes == 1 then C_Timer.After(10, function() fixes = 0 end) end
                C_Timer.After(0.1, function()
                    queued = false
                    ns.Safe("hide Blizzard tracker", ApplyBlizzard)
                end)
            end
        end
    end
    hooksecurefunc(frame, "SetParent", Recheck)
    hooksecurefunc(frame, "Show", Recheck)
    hooksecurefunc(frame, "SetAlpha", function(_, a)
        if a and a > 0 and WantHidden() then frame:SetAlpha(0) end
    end)
end

local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:RegisterEvent("PLAYER_ENTERING_WORLD")    -- loading screens re-show Blizzard's tracker
combat:RegisterEvent("ZONE_CHANGED_NEW_AREA")
combat:RegisterEvent("GROUP_ROSTER_UPDATE")      -- someone joined/left
combat:RegisterEvent("UNIT_QUEST_LOG_CHANGED")   -- a party member picked up/dropped a quest
local redrawQueued = false
local function QueueRedraw()
    if redrawQueued then return end
    redrawQueued = true
    C_Timer.After(0.3, function() redrawQueued = false; Redraw() end)
end
combat:SetScript("OnEvent", function(_, event)
    if (event == "PLAYER_REGEN_ENABLED" and pendingBlizz) or event == "PLAYER_ENTERING_WORLD" then ApplyBlizzard() end
    if event == "PLAYER_REGEN_ENABLED" and tracker and tracker.deferred then Redraw() end
    if event ~= "PLAYER_REGEN_ENABLED" then QueueRedraw() end
end)

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------
ns.onRebuild[#ns.onRebuild + 1] = function()
    if not ns.db then return end
    if ns.db.tracker and not tracker then Create() end
    Redraw()
    HookBlizzard()
    ApplyBlizzard()
end
