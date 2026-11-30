-- QuestLite: lightweight quest helpers for WoW: Forever (Mainline 12.x API).
-- No quest database. Data comes from C_QuestLog only.
-- Features live in Pins.lua, Areas.lua, MinimapButton.lua and OpenMap.lua
-- and hook in through `ns`.
--
-- Note: Forever already prefixes quest titles with [level] in the quest log
-- and tracker (QuestUtilsOverrides.GetQuestTitlePrefix), so QuestLite does
-- not touch those frames.

local ADDON, ns = ...
local f = CreateFrame("Frame")
local db

-- Option list is shared with the settings panel and the OpenMap menu.
ns.OPTIONS = {
    { key = "tracker",          label = "Quest tracker (by zone)",  default = true,  section = "Tracker" },
    { key = "hideBlizzTracker", label = "Hide Blizzard tracker",    default = true,  section = "Tracker" },
    { key = "hideDone",         label = "Hide finished objectives", default = false, section = "Tracker" },
    { key = "trackerLock",      label = "Lock tracker position",    default = true, section = "Tracker" },
    { key = "tooHighLast",      label = "Too-high quests last",     default = true,  section = "Tracker" },
    { key = "itemButtons",      label = "Quest item buttons",       default = true,  section = "Tracker" },
    { key = "pins",       label = "Quest pins on world map", default = true,  section = "Map" },
    { key = "areas",      label = "Objective areas on map",  default = true,  section = "Map" },
    { key = "minimap",    label = "Quest pins on minimap",   default = true,  section = "Map" },
    { key = "autoFocus",  label = "Auto-focus nearest quest", default = true, section = "Map" },
    { key = "minimapArea", label = "Objective area on minimap", default = true, section = "Map" },
    { key = "blizzMarkers", label = "Blizzard quest markers on world map", default = false, section = "Map" },
    { key = "button",     label = "Minimap button",          default = true,  section = "Map" },
    { key = "dungeon",    label = "Quests on dungeon map",   default = true,  section = "Map" },
    { key = "turnInPins",  label = "Turn-in markers (?)", default = true, section = "Map", ofa = true },
    { key = "questGivers", label = "Quest givers on map", default = true, section = "Map", ofa = true },
    { key = "questMobs",   label = "Quest mob icons (nameplates)", default = true, section = "Map", ofa = true },
    { key = "tooltip",    label = "Quest progress on tooltips",  default = true,  section = "Questing" },
    { key = "sound",      label = "Quest complete alert",    default = true,  section = "Questing" },
    { key = "townsfolk",        label = "Trainers, bankers and other townsfolk on OpenMap (needs /reload)", default = true, section = "Map" },
    { key = "chatLinks",        label = "Readable quest links from Questie users in chat", default = true, section = "Questing" },
    { key = "partyQuests",      label = "Party members' quests on map (they need QuestLite too)", default = true, section = "Party" },
    { key = "announceProgress", label = "Announce every step", default = false, section = "Party" },
    { key = "announceObjDone",  label = "Announce finished objectives",             default = true, section = "Party" },
    { key = "announceComplete", label = "Announce completed quests",                default = false, section = "Party" },
    { key = "autoAccept", label = "Auto accept quests",      default = false, section = "Questing" },
    { key = "autoTurnIn", label = "Auto turn in quests",     default = false, section = "Questing" },
}

-- Number settings (sliders in the options panel).
ns.SLIDERS = {
    { key = "trackerZoneSize",  label = "Zone header text size",      min = 8,   max = 24,   step = 1,  default = 14,  section = "Tracker" },
    { key = "trackerZoneBack",  label = "Zone header backing opacity", min = 0,  max = 100,  step = 5,  default = 25,  section = "Tracker", percent = true },
    { key = "trackerFontSize",  label = "Quest text size",          min = 8,   max = 20,   step = 1,  default = 12,  section = "Tracker" },
    { key = "trackerBgAlpha",   label = "Tracker background opacity", min = 0,   max = 100,  step = 5,  default = 25,   section = "Tracker", percent = true },
    { key = "trackerWidth",     label = "Tracker width",              min = 180, max = 600,  step = 10, default = 250, section = "Tracker" },
    { key = "trackerMaxHeight", label = "Tracker max height",         min = 150, max = 1200, step = 25, default = 725, section = "Tracker" },
    { key = "pinSize",          label = "Map pin size",               min = 12,  max = 36,   step = 1,  default = 22,  section = "Map" },
}
ns.SECTIONS = { "Tracker", "Map", "Questing", "Party" }

ns.ICON = "Interface\\Icons\\INV_Misc_Book_09" -- minimap button + addon list icon
ns.quests = {}     -- array of cached quests
ns.questByID = {}  -- questID -> cached quest
ns.onRebuild = {}  -- functions called after the cache rebuilds or an option changes
ns.onLoaded = {}   -- functions called on every ADDON_LOADED once our SavedVariables exist

function ns.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99QuestLite|r: " .. msg)
end

-- OneForAll (WoW Forever companion) already draws quest givers and quest
-- mob markers, so QuestLite's own versions switch off while it's loaded.
-- Matched by title "OneForAll": a different addon, "One For All (Midnight
-- Updated)", is a minimap button collector and must not count.
function ns.OneForAllLoaded()
    if ns.oneForAll ~= nil then return ns.oneForAll end
    local found = false
    if C_AddOns and C_AddOns.GetNumAddOns and C_AddOns.GetAddOnInfo and C_AddOns.IsAddOnLoaded then
        for i = 1, C_AddOns.GetNumAddOns() do
            local name, title = C_AddOns.GetAddOnInfo(i)
            local plain = (title or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if plain:find("OneForAll", 1, true) and C_AddOns.IsAddOnLoaded(i) then
                found = true
                ns.oneForAllName = name
                break
            end
        end
    end
    if IsLoggedIn and IsLoggedIn() then ns.oneForAll = found end -- cache once all addons loaded
    return found
end

-- Options that overlap OneForAll get a marker and a note while it's loaded.
local OFA_NOTE = "Automatically disabled: may interfere with OneForAll's quest markers. You can turn it back on here."
function ns.OptionLabel(opt)
    if opt.ofa and ns.OneForAllLoaded() then return opt.label .. " |cffff9933(OneForAll)|r" end
    return opt.label
end
function ns.OptionNote(opt)
    if opt.ofa and ns.OneForAllLoaded() then return OFA_NOTE end
end

-- First time OneForAll is seen, switch the overlapping features off once
-- (and say so). Turning them back on by hand is respected after that. If
-- OneForAll goes away, features we switched off come back on.
local function ApplyOneForAll(db)
    if ns.OneForAllLoaded() then
        if not db.ofaSeen then
            db.ofaSeen, db.ofaAutoOff = true, true
            db.questGivers, db.questMobs, db.turnInPins = false, false, false
            ns.ofaJustDisabled = true
        end
    elseif db.ofaSeen then
        if db.ofaAutoOff then db.questGivers, db.questMobs, db.turnInPins = true, true, true end
        db.ofaSeen, db.ofaAutoOff = nil, nil
    end
end
ns.ApplyOneForAll = ApplyOneForAll

function ns.IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end
local IsSecret = ns.IsSecret

-- Same format Forever uses in its quest log: [12] or [12+] for elite.
-- Difficulty color for a quest vs your level (grey/green/yellow/orange/red),
-- the same calculation Forever's tracker uses. Shared by tracker and pins.
function ns.DifficultyColor(q)
    if C_PlayerInfo and C_PlayerInfo.GetContentDifficultyQuestForPlayer and GetDifficultyColor then
        local c = GetDifficultyColor(C_PlayerInfo.GetContentDifficultyQuestForPlayer(q.questID))
        if c then return c end
    end
    if GetQuestDifficultyColor and q.level then return GetQuestDifficultyColor(q.level) end
    return { r = 1, g = 0.82, b = 0 }
end

local function BuildTag(info)
    local level = info.difficultyLevel or info.level
    if not level or level <= 0 then return "" end
    local elite = C_QuestLog.IsEliteQuest and C_QuestLog.IsEliteQuest(info.questID)
    return "[" .. level .. (elite and "+" or "") .. "] "
end

---------------------------------------------------------------------------
-- Quest cache
---------------------------------------------------------------------------
local completeState = {}
local primed = false

-- Run fn safely: an error in one QuestLite feature must never stop the
-- others, or Blizzard's map from drawing. The first error per feature is
-- printed once (and kept for /ql debug) so it can be reported.
local reported = {}
ns.errors = {}
function ns.Safe(label, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and not reported[label] then
        reported[label] = true
        ns.errors[#ns.errors + 1] = label .. ": " .. tostring(err)
        DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99QuestLite|r |cffff4444error in " .. label .. ":|r " .. tostring(err))
    end
    return ok
end

local function Notify()
    for i, fn in ipairs(ns.onRebuild) do ns.Safe("update " .. i, fn) end
end

local function RebuildCache()
    wipe(ns.quests)
    wipe(ns.questByID)
    local newState = {}
    local header

    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info and info.isHeader then
            header = info.title
        elseif info and not info.isHidden and info.questID then
            local id = info.questID
            local done = C_QuestLog.IsComplete(id) and true or false
            local q = {
                questID = id,
                title = info.title or "",
                level = info.difficultyLevel or info.level,
                header = header,
                complete = done,
                tag = BuildTag(info),
                elite = (C_QuestLog.IsEliteQuest and C_QuestLog.IsEliteQuest(id)) or false,
                objectives = C_QuestLog.GetQuestObjectives(id) or {},
            }
            ns.quests[#ns.quests + 1] = q
            ns.questByID[id] = q

            newState[id] = done
            if primed and db.sound and done and completeState[id] == false then
                PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE)
                ns.Print("|cff00ff00Complete:|r " .. q.title)
            end
        end
    end
    completeState = newState
    primed = true
    Notify()
end

function ns.SetOption(key, value)
    db[key] = value
    if key == "questGivers" or key == "questMobs" or key == "turnInPins" then db.ofaAutoOff = nil end
    Notify()
end

---------------------------------------------------------------------------
-- Shared quest actions (tracker, map pins)
---------------------------------------------------------------------------
-- Open the quest log at this quest AND move the map to where the quest is.
function ns.OpenQuest(id)
    local loc = ns.questLoc and ns.questLoc[id]
    local mapID = (loc and loc.mapID) or (GetQuestUiMapID and GetQuestUiMapID(id))
    if mapID == 0 then mapID = nil end
    if QuestMapFrame_OpenToQuestDetails then
        QuestMapFrame_OpenToQuestDetails(id)
    elseif OpenQuestLog then
        OpenQuestLog(mapID)
    end
    -- Next frame, once the map is open: jump to the quest's zone, and on
    -- OpenMap's stitched view glide to the exact spot.
    C_Timer.After(0, function()
        if mapID and WorldMapFrame and WorldMapFrame:IsShown() then
            WorldMapFrame:SetMapID(mapID)
        end
        local OM = OpenMapAPI
        if loc and OM and OM.IsStitched and OM.IsStitched() then
            local u, v = OM.WorldFromMap(loc.mapID, loc.x, loc.y)
            if u then OM.ShowWorld(u, v) end
        end
    end)
end


-- Party members (party1-4) who are on this quest, as class-colored names.
-- Same check Blizzard's quest log uses (C_QuestLog.IsUnitOnQuest).
function ns.PartyOnQuest(id)
    local names = {}
    if not IsInGroup() or IsInRaid() then return names end
    for i = 1, GetNumSubgroupMembers() do
        local unit = "party" .. i
        if UnitExists(unit) and C_QuestLog.IsUnitOnQuest(unit, id) then
            local name = UnitName(unit)
            if name and not IsSecret(name) then
                local _, class = UnitClass(unit)
                local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
                names[#names + 1] = c and ("|c" .. c.colorStr .. name .. "|r") or name
            end
        end
    end
    return names
end

-- Full quest details for any tooltip: zone, the quest log's objective text,
-- each objective with progress, and party members on the quest.
function ns.AddQuestDetails(tt, q)
    local index = C_QuestLog.GetLogIndexForQuestID(q.questID)
    if q.header then tt:AddLine(q.header, 0.6, 0.6, 0.6) end
    tt:AddLine(" ")
    if q.complete then
        local text = index and GetQuestLogCompletionText and GetQuestLogCompletionText(index)
        tt:AddLine(text or QUEST_WATCH_QUEST_READY or "Ready to turn in", 0.4, 1, 0.4, true)
    else
        local objectiveText
        if index and GetQuestLogQuestText then
            local _, text = GetQuestLogQuestText(index)
            objectiveText = text
        end
        if objectiveText and objectiveText ~= "" and not IsSecret(objectiveText) then
            tt:AddLine(objectiveText, 1, 1, 1, true)
            tt:AddLine(" ")
        end
        for _, o in ipairs(q.objectives) do
            if o.text then
                local c = o.finished and 0.5 or 1
                tt:AddLine("- " .. o.text, c, c, c, true)
            end
        end
    end
    local party = ns.PartyOnQuest(q.questID)
    if #party > 0 then
        tt:AddLine(" ")
        tt:AddLine("Party members on this quest:", 1, 0.82, 0)
        tt:AddLine(table.concat(party, ", "), 1, 1, 1, true)
    end
end

-- Per-quest objective area on/off (tracker menu, right-click a map pin).
function ns.IsAreaShown(id)
    return not (db.hiddenAreas and db.hiddenAreas[id])
end

function ns.ToggleArea(id)
    db.hiddenAreas = db.hiddenAreas or {}
    db.hiddenAreas[id] = (not db.hiddenAreas[id]) or nil
    Notify()
end

---------------------------------------------------------------------------
-- Settings panel (Esc > Options > AddOns > QuestLite)
---------------------------------------------------------------------------
local function BuildSettings()
    if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterAddOnSetting) then
        ns.settingsError = "Settings API missing"
        return
    end
    local ok, err = pcall(function()
        local category, layout = Settings.RegisterVerticalLayoutCategory("QuestLite")
        local function Register(opt, varType)
            local setting = Settings.RegisterAddOnSetting(category, "QuestLite_" .. opt.key, opt.key,
                db, varType, ns.OptionLabel(opt), opt.default)
            if setting.SetValueChangedCallback then
                setting:SetValueChangedCallback(function(_, value) ns.SetOption(opt.key, value) end)
            end
            return setting
        end
        for _, section in ipairs(ns.SECTIONS) do
            if layout and CreateSettingsListSectionHeaderInitializer then
                layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(section))
            end
            for _, opt in ipairs(ns.SLIDERS) do
                if opt.section == section then
                    local setting = Register(opt, Settings.VarType.Number)
                    local options = Settings.CreateSliderOptions(opt.min, opt.max, opt.step)
                    options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right,
                        opt.percent and function(v) return v .. "%" end or nil)
                    Settings.CreateSlider(category, setting, options)
                end
            end
            for _, opt in ipairs(ns.OPTIONS) do
                if opt.section == section then
                    Settings.CreateCheckbox(category, Register(opt, Settings.VarType.Boolean), ns.OptionNote(opt))
                end
            end
        end
        Settings.RegisterAddOnCategory(category)
        ns.settingsCategory = category
    end)
    if not ok then ns.settingsError = err end
end

function ns.OpenSettings()
    if ns.settingsCategory and Settings.OpenToCategory then
        Settings.OpenToCategory(ns.settingsCategory:GetID())
    else
        SlashCmdList.QUESTLITE("")
    end
end

---------------------------------------------------------------------------
-- Tooltip: kill objectives on mobs
---------------------------------------------------------------------------
local function HasNativeQuestLines(data)
    local types = Enum.TooltipDataLineType
    if not data or not data.lines or not types then return false end
    for _, line in ipairs(data.lines) do
        if line.type == types.QuestObjective or line.type == types.QuestTitle then
            return true
        end
    end
    return false
end

local function OnUnitTooltip(tooltip, data)
    if not db.tooltip or tooltip ~= GameTooltip then return end
    if HasNativeQuestLines(data) then return end
    local _, unit = tooltip:GetUnit()
    if not unit or IsSecret(unit) or UnitIsPlayer(unit) then return end
    local name = UnitName(unit)
    if not name or IsSecret(name) then return end

    local added = false
    for _, q in ipairs(ns.quests) do
        for _, o in ipairs(q.objectives) do
            if o.type == "monster" and o.text and o.text:find(name, 1, true) then
                if not added then tooltip:AddLine(" "); added = true end
                local progress = (o.numRequired and o.numRequired > 0)
                    and (o.numFulfilled .. "/" .. o.numRequired) or ""
                local r, g, b = 1, 0.82, 0
                if o.finished then r, g, b = 0.4, 1, 0.4 end
                tooltip:AddDoubleLine(q.tag .. q.title, progress, 1, 1, 1, r, g, b)
            end
        end
    end
end

-- Items: which of your quests need this item, with progress.
-- Quest item objectives carry the item's name ("4/8 Shadowmaw Claw").
local function ItemName(tooltip, data)
    local id = data and data.id
    if id and C_Item and C_Item.GetItemNameByID then
        local name = C_Item.GetItemNameByID(id)
        if name then return name end
    end
    if tooltip.GetItem then return (tooltip:GetItem()) end
end

local function OnItemTooltip(tooltip, data)
    if not db.tooltip then return end
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    if HasNativeQuestLines(data) then return end
    local name = ItemName(tooltip, data)
    if not name or IsSecret(name) or #name < 3 then return end

    local added = false
    for _, q in ipairs(ns.quests) do
        for _, o in ipairs(q.objectives) do
            if o.type == "item" and o.text and o.text:find(name, 1, true) then
                if not added then tooltip:AddLine(" "); added = true end
                local progress = (o.numRequired and o.numRequired > 0)
                    and (o.numFulfilled .. "/" .. o.numRequired) or ""
                local r, g, b = 1, 0.82, 0
                if o.finished then r, g, b = 0.4, 1, 0.4 end
                tooltip:AddDoubleLine(q.tag .. q.title, progress, 1, 1, 1, r, g, b)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Auto accept / turn in (hold Shift to skip)
---------------------------------------------------------------------------
local function Skip() return IsShiftKeyDown() end

local function OnGossipShow()
    if Skip() then return end
    if db.autoTurnIn then
        for _, q in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
            if q.isComplete then C_GossipInfo.SelectActiveQuest(q.questID) return end
        end
    end
    if db.autoAccept then
        local available = C_GossipInfo.GetAvailableQuests() or {}
        if available[1] then C_GossipInfo.SelectAvailableQuest(available[1].questID) end
    end
end

local function OnQuestGreeting()
    if Skip() then return end
    if db.autoTurnIn then
        for i = 1, GetNumActiveQuests() do
            local _, isComplete = GetActiveTitle(i)
            if isComplete then SelectActiveQuest(i) return end
        end
    end
    if db.autoAccept and GetNumAvailableQuests() > 0 then SelectAvailableQuest(1) end
end

---------------------------------------------------------------------------
-- /ql debug
---------------------------------------------------------------------------
local function Debug()
    local P = ns.Print
    P(("QuestLite %s | build %s, project %s, quests cached %d"):format(
        tostring((C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(ADDON, "Version")),
        tostring(select(4, GetBuildInfo())), tostring(WOW_PROJECT_ID), #ns.quests))
    if ns.PartyDebug then for _, line in ipairs(ns.PartyDebug()) do P(line) end end
    if ns.townsfolk then P("OpenMap townsfolk: " .. ns.townsfolk) end
    P(("pins: world %d, minimap %d | areas %s | HereBeDragons %s | OpenMap %s"):format(
        ns.pinCount or 0, ns.minimapPinCount or 0,
        ns.areasActive and ("on (" .. (ns.areaCount or 0) .. " drawn)") or "|cffff4444not hooked|r",
        (LibStub and LibStub("HereBeDragons-Pins-2.0", true)) and "yes" or "no",
        ns.openMapActive and "yes" or "no"))
    P(("OneForAll: %s (quest givers %s, quest mob icons %s) | quest givers drawn: %d"):format(
        ns.OneForAllLoaded() and ("loaded" .. (ns.oneForAllName and (" as " .. ns.oneForAllName) or "")) or "not loaded",
        db.questGivers and "on" or "off",
        db.questMobs and "on" or "off",
        ns.giverCount or 0))
    local bundled = 0
    for _ in pairs(ns.StartsData and ns.StartsData.Quests or {}) do bundled = bundled + 1 end
    P(("quest giver data: %d quests bundled"):format(bundled))
    P("settings panel: " .. (ns.settingsCategory and "yes"
        or ("|cffff4444" .. tostring(ns.settingsError or "not available") .. "|r")))
    P(("Blizzard quest POI setting (questPOI): %s | focused quest: %s"):format(
        tostring(GetCVarBool and GetCVarBool("questPOI")),
        tostring(C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID())))
    if #ns.errors > 0 then
        for _, e in ipairs(ns.errors) do P("|cffff4444error|r " .. e) end
    else
        P("no errors caught")
    end
    local mapID = C_Map.GetBestMapForUnit("player")
    local onMap = mapID and C_QuestLog.GetQuestsOnMap(mapID) or {}
    P(("current map %s: %d quest locations from Blizzard"):format(tostring(mapID), #onMap))
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local handlers = {}

function handlers.ADDON_LOADED(name)
    if name == ADDON then
        QuestLiteDB = QuestLiteDB or {}
        db = QuestLiteDB
        ns.db = db
        db.levels, db.tooltipHelp, db.trackerZoneGap = nil, nil, nil -- removed options
        db.stockStyle = nil -- old one-time migration flag, no longer used
        for _, list in ipairs({ ns.OPTIONS, ns.SLIDERS }) do
            for _, opt in ipairs(list) do
                if db[opt.key] == nil then db[opt.key] = opt.default end
            end
        end
        -- (OneForAll check and the options panel wait for PLAYER_LOGIN, when
        -- every addon has loaded.)
        if TooltipDataProcessor then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnUnitTooltip)
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
        end
    end
    if db then
        for i, fn in ipairs(ns.onLoaded) do ns.Safe("load " .. i, fn, name) end
    end
end

function handlers.PLAYER_LOGIN()
    ApplyOneForAll(db)
    BuildSettings()
    -- Late pass for anything that wanted a Blizzard frame that loads after us.
    for i, fn in ipairs(ns.onLoaded) do ns.Safe("load " .. i, fn, "PLAYER_LOGIN") end
    RebuildCache()
    ns.Print("loaded. /ql for options, /ql debug if something is missing.")
    if ns.ofaJustDisabled then
        ns.ofaJustDisabled = nil
        ns.Print("OneForAll detected: quest givers, turn-in markers and quest mob icons were automatically disabled, as they may interfere with OneForAll. Turn them back on in /ql config.")
    end
end

function handlers.QUEST_LOG_UPDATE() RebuildCache() end
handlers.GOSSIP_SHOW = OnGossipShow
handlers.QUEST_GREETING = OnQuestGreeting

function handlers.QUEST_DETAIL()
    if db.autoAccept and not Skip() then AcceptQuest() end
end

function handlers.QUEST_PROGRESS()
    if db.autoTurnIn and not Skip() and IsQuestCompletable() then CompleteQuest() end
end

function handlers.QUEST_COMPLETE()
    if not db.autoTurnIn or Skip() then return end
    local choices = GetNumQuestChoices()
    if choices <= 1 then GetQuestReward(choices) end -- 2+ rewards: you pick
end

f:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
for event in pairs(handlers) do f:RegisterEvent(event) end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local SLASH_KEYS = {
    tracker = "tracker", givers = "questGivers", turnins = "turnInPins", blizzmarkers = "blizzMarkers", mobs = "questMobs", focus = "autoFocus", minimaparea = "minimapArea", pins = "pins", areas = "areas", minimap = "minimap", button = "button",
    dungeon = "dungeon", tooltip = "tooltip", sound = "sound",
    announce = "announceProgress", announcedone = "announceObjDone", announcequest = "announceComplete", party = "partyQuests", links = "chatLinks",
    accept = "autoAccept", turnin = "autoTurnIn",
}

local function Status()
    local parts = {}
    for word, key in pairs(SLASH_KEYS) do
        parts[#parts + 1] = word .. " " .. (db[key] and "|cff00ff00on|r" or "|cffff4444off|r")
    end
    table.sort(parts)
    ns.Print(table.concat(parts, ", "))
    ns.Print("Toggle with /ql <option>, /ql config for the panel. Hold Shift to skip auto accept/turn-in.")
end

SLASH_QUESTLITE1 = "/questlite"
SLASH_QUESTLITE2 = "/ql"
SlashCmdList.QUESTLITE = function(msg)
    local word = (msg or ""):lower():match("^%s*(%S*)")
    if word == "debug" then return Debug() end
    if word == "why" then
        if not ns.GiverWhy then return ns.Print("quest giver data not loaded") end
        for _, line in ipairs(ns.GiverWhy(msg:match("^%s*%S+%s+(.+)$"))) do ns.Print(line) end
        return
    end
    if word == "reset" then
        db.trackerPos, db.untracked, db.collapsedZones, db.collapsedQuests = nil, nil, nil, nil
        ns.Print("tracker position and collapse/untrack state reset. /reload to re-anchor.")
        return
    end
    if word == "config" or word == "options" then return ns.OpenSettings() end
    local key = SLASH_KEYS[word]
    if key then ns.SetOption(key, not db[key]) end
    Status()
end
