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
    { key = "dropPins", label = "Quests that start from a mob drop (! with a bag)", default = true, section = "Map" },
    { key = "giverMinimap", label = "Quest givers (!) on minimap (not with OneForAll, which draws its own)", default = true, section = "Map" },
    { key = "blizzMarkers", label = "Blizzard quest markers on world map", default = false, section = "Map" },
    { key = "button",     label = "Minimap button",          default = true,  section = "Map" },
    { key = "dungeon",    label = "Quests on dungeon map",   default = true,  section = "Map" },
    { key = "turnInPins",  label = "Turn-in markers (?)", default = true, section = "Map", ofa = true },
    { key = "questGivers", label = "Quest givers on map", default = true, section = "Map", ofa = true },
    { key = "questMobs",   label = "Quest mob icons (nameplates)", default = true, section = "Map", ofa = true },
    { key = "tooltip",    label = "Quest progress on tooltips",  default = true,  section = "Questing" },
    { key = "killXP",     label = "Kill XP on mob tooltips (and kills to level)", default = true, section = "Questing" },
    { key = "shareQuests", label = "Learn and share quests QuestLite doesn't know yet", default = true, section = "Questing" },
    { key = "sound",      label = "Quest complete alert",    default = true,  section = "Questing" },
    { key = "townsfolk",        label = "Trainers, bankers and other townsfolk on OpenMap (needs /reload)", default = true, section = "Map" },
    { key = "chainInfo",        label = "Quest chain info in tooltips (part 2 of 4, next quest)", default = true, section = "Questing" },
    { key = "rewardInfo",       label = "Rewards (XP and money) in quest tooltips", default = true, section = "Questing" },
    { key = "autoCollapse",     label = "Auto-collapse zones you're not in (class quests stay open)", default = false, section = "Tracker" },
    { key = "partyLootHint",    label = "Item tooltips show party members who need the item", default = true, section = "Party" },
    { key = "autoShare",        label = "Share quests with your party when you accept them", default = false, section = "Party" },
    { key = "chatLinks",        label = "Readable quest links from Questie users in chat", default = true, section = "Questing" },
    { key = "partyQuests",      label = "Party members' quests on map (progress if they run QuestLite)", default = true, section = "Party" },
    { key = "announceProgress", label = "Announce every step", default = false, section = "Party" },
    { key = "announceObjDone",  label = "Announce finished objectives",             default = true, section = "Party" },
    { key = "announceComplete", label = "Announce completed quests",                default = false, section = "Party" },
    { key = "announceStarter",  label = "Announce quest starter items you loot",   default = true,  section = "Party" },
    { key = "classAlert", label = "Tell me in chat when a class quest opens up", default = true, section = "Questing" },
    { key = "loginMessage", label = "Short status line in chat when you log in", default = true, section = "Questing" },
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

-- Scroll bars only when there's something to scroll: UIPanelScrollFrameTemplate
-- keeps its bar up even when everything fits.
function ns.FitScrollBar(scroll, contentHeight)
    if not scroll then return end
    scroll.scrollBarHideable = true
    local bar = scroll.ScrollBar or (scroll.GetName and scroll:GetName() and _G[scroll:GetName() .. "ScrollBar"])
    if type(bar) ~= "table" or not bar.SetShown then return end
    local need = (contentHeight or 0) > (scroll:GetHeight() or 0) + 1
    bar:SetShown(need)
    if not need and scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
end

-- Is a quest already listed on the tooltip (by QuestLite or another addon,
-- whatever its icon, level tag or color)?
function ns.TooltipHasQuest(tt, title)
    local name = tt and tt.GetName and tt:GetName()
    if not name or not title then return false end
    for i = 1, tt:NumLines() do
        local fs = _G[name .. "TextLeft" .. i]
        local t = fs and fs:GetText()
        if t and not ns.IsSecret(t) then
            t = t:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            t = t:gsub("^%s+", ""):gsub("%s+$", ""):gsub("^%[%d+[%+D]?%]%s*", "")
            if t == title then return true end
        end
    end
    return false
end

-- Is this text already on the tooltip? Unit tooltips can be processed twice
-- (the game refreshes them), so lines we add are checked first.
function ns.TooltipHas(tt, text)
    local name = tt and tt.GetName and tt:GetName()
    if not name or not text then return false end
    for i = 1, tt:NumLines() do
        local fs = _G[name .. "TextLeft" .. i]
        local t = fs and fs:GetText()
        if t and not ns.IsSecret(t) and t == text then return true end
    end
    return false
end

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
-- Difficulty color for a quest, or just a level (zones, dungeons) when there's
-- no questID. The per-quest call errors without a questID, so it's only used
-- with one, and guarded either way.
function ns.DifficultyColor(q)
    if q.questID and C_PlayerInfo and C_PlayerInfo.GetContentDifficultyQuestForPlayer and GetDifficultyColor then
        local ok, diff = pcall(C_PlayerInfo.GetContentDifficultyQuestForPlayer, q.questID)
        local c = ok and diff and not IsSecret(diff) and GetDifficultyColor(diff)
        if c then return c end
    end
    if GetQuestDifficultyColor and q.level and q.level > 0 then
        local ok, c = pcall(GetQuestDifficultyColor, q.level)
        if ok and c then return c end
    end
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
-- Returns colored names, plain names.
function ns.PartyOnQuest(id)
    local names, raw = {}, {}
    if not IsInGroup() or IsInRaid() then return names, raw end
    for i = 1, GetNumSubgroupMembers() do
        local unit = "party" .. i
        if UnitExists(unit) and C_QuestLog.IsUnitOnQuest(unit, id) then
            local name = UnitName(unit)
            if name and not IsSecret(name) then
                local _, class = UnitClass(unit)
                local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
                names[#names + 1] = c and ("|c" .. c.colorStr .. name .. "|r") or name
                raw[#raw + 1] = name
            end
        end
    end
    return names, raw
end

-- /ql probe: does the game tell us about party members' quests that aren't in
-- your log? Asks about every quest QuestLite knows, for each party member.
function ns.PartyProbe()
    if not IsInGroup() or IsInRaid() then ns.Print("Join a party first, then try /ql probe again.") return end
    local D = ns.StartsData
    for i = 1, GetNumSubgroupMembers() do
        local unit = "party" .. i
        local name = UnitName(unit)
        if name and not IsSecret(name) then
            local shared, other, examples = 0, 0, {}
            for qid, q in pairs(D and D.Quests or {}) do
                local ok, on = pcall(C_QuestLog.IsUnitOnQuest, unit, qid)
                if ok and on == true then
                    if C_QuestLog.IsOnQuest(qid) then shared = shared + 1
                    else
                        other = other + 1
                        if #examples < 3 then examples[#examples + 1] = q[1] end
                    end
                end
            end
            ns.Print(("%s: %d quest%s you share, %d you don't have%s"):format(name, shared, shared == 1 and "" or "s",
                other, #examples > 0 and (" (" .. table.concat(examples, ", ") .. ")") or ""))
        end
    end
    ns.Print("If that second number is 0 while they have quests you don't, the game only reports shared quests.")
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
    -- Rewards (XP and money), when the game knows them
    if ns.db and ns.db.rewardInfo then
        local parts = {}
        local xp = GetQuestLogRewardXP and select(2, pcall(GetQuestLogRewardXP, q.questID))
        if type(xp) == "number" and not IsSecret(xp) and xp > 0 then
            parts[#parts + 1] = (BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or xp) .. " XP"
        end
        local money = GetQuestLogRewardMoney and select(2, pcall(GetQuestLogRewardMoney, q.questID))
        if type(money) == "number" and not IsSecret(money) and money > 0 then
            parts[#parts + 1] = GetCoinTextureString and GetCoinTextureString(money) or (math.floor(money / 10000) .. "g")
        end
        if #parts > 0 then
            tt:AddLine(" ")
            tt:AddLine("Rewards: " .. table.concat(parts, "   "), 1, 0.82, 0)
        end
    end
    if ns.AddChainLines then ns.AddChainLines(tt, q.questID) end
    -- Who else has it (the game tells us, for anyone), with their progress when
    -- they run QuestLite too.
    local party, raw = ns.PartyOnQuest(q.questID)
    if #party > 0 then
        tt:AddLine(" ")
        tt:AddLine("Party members on this quest:", 1, 0.82, 0)
        for i, colored in ipairs(party) do
            local progress = ns.PartyMemberProgress and ns.PartyMemberProgress(raw[i], q.questID)
            tt:AddLine(colored .. (progress and ("  |cffffffff" .. progress .. "|r") or ""), 1, 1, 1, true)
        end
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
-- Blizzard's Settings > AddOns gets a small QuestLite page with one button;
-- the real settings live in QuestLite's own window (Settings tab).
local function BuildSettings()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    ns.Safe("settings", function()
        local canvas = CreateFrame("Frame")
        canvas:Hide()
        local title = canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlightHuge")
        title:SetPoint("TOPLEFT", 16, -16)
        title:SetText("QuestLite")
        local text = canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
        text:SetWidth(520)
        text:SetJustifyH("LEFT")
        text:SetText("QuestLite's settings, where-to-level list, dungeon prep and party tools all live in its own window. Open it here, with the minimap button, or by typing /ql.")
        local open = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
        open:SetSize(180, 26)
        open:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -16)
        open:SetText("Open QuestLite")
        open:SetScript("OnClick", function()
            if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
            ns.ShowWindow("settings")
        end)
        local category = Settings.RegisterCanvasLayoutCategory(canvas, "QuestLite")
        Settings.RegisterAddOnCategory(category)
        ns.settingsCategory = category
    end)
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
            if o.type == "monster" and o.text and o.text:find(name, 1, true) and not ns.TooltipHas(tooltip, q.tag .. q.title) then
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
    if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
        -- Measured twice: as it stands (includes garbage Lua hasn't collected
        -- yet) and after a collection, which is what QuestLite really holds.
        UpdateAddOnMemoryUsage()
        local before = 0
        for _, name in ipairs({ ADDON, "QuestLite_Text", "QuestLite_Townsfolk" }) do
            local ok, kb = pcall(GetAddOnMemoryUsage, name)
            if ok and type(kb) == "number" then before = before + kb end
        end
        collectgarbage("collect")
        UpdateAddOnMemoryUsage()
        local parts, total = {}, 0
        for _, name in ipairs({ ADDON, "QuestLite_Text", "QuestLite_Townsfolk" }) do
            local ok, kb = pcall(GetAddOnMemoryUsage, name)
            if ok and type(kb) == "number" and kb > 0 then
                total = total + kb
                parts[#parts + 1] = ("%s %.1f MB"):format(name == ADDON and "core" or name:gsub("QuestLite_", ""):lower(), kb / 1024)
            end
        end
        P(("memory: %.1f MB in use (%s), %.1f MB before cleanup"):format(total / 1024, table.concat(parts, ", "), before / 1024))
    end
    P(("pins: world %d, minimap %d | areas %s | HereBeDragons %s | OpenMap %s"):format(
        ns.pinCount or 0, ns.minimapPinCount or 0,
        ns.areasActive and ("on (" .. (ns.areaCount or 0) .. " drawn)") or "|cffff4444not hooked|r",
        (LibStub and LibStub("HereBeDragons-Pins-2.0", true)) and "yes" or "no",
        ns.openMapActive and "yes" or "no"))
    P(("OneForAll: %s (quest givers %s, quest mob icons %s, turn-in markers %s) | quest givers drawn: %d | turn-ins drawn: %d"):format(
        ns.OneForAllLoaded() and ("loaded" .. (ns.oneForAllName and (" as " .. ns.oneForAllName) or "")) or "not loaded",
        db.questGivers and "on" or "off",
        db.questMobs and "on" or "off",
        db.turnInPins and "on" or "off (writs still shown)",
        ns.giverCount or 0, ns.turnInCount or 0))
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
    for _, b in ipairs(QuestLiteDB and QuestLiteDB.blocked or {}) do
        P(("|cffff4444game %s|r %s (%s, %s, v%s)"):format(b.kind or "blocked", b.fn or "?",
            date("%b %d %H:%M", b.at or 0), b.combat and "in combat" or "out of combat", tostring(b.version)))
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
        ns.dbExisted = QuestLiteDB ~= nil -- not a fresh install
        if ns.ApplyFactionFix then ns.Safe("faction data", ns.ApplyFactionFix) end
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

-- What's new, shown once after an update. Keep it to one short line.
ns.WHATS_NEW = "zone pages, quest details with rewards, Reputation and Class Quests tabs, quests near me, kill XP, and party pins for friends without QuestLite"

-- One line at login: version, your quests, how to open the window. The first
-- login after an update (or install) says what's new instead.
function ns.LoginMessage()
    local version = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(ADDON, "Version") or "?"
    local name = "|cff33ff99QuestLite|r |cff999999" .. version .. "|r"
    local key = "|cffffd100/ql|r"
    local last = db.lastVersion
    db.lastVersion = version
    if not last and not ns.dbExisted then
        db.seenWhatsNew = version -- nothing is "new" on a fresh install
        DEFAULT_CHAT_FRAME:AddMessage(name .. "  Thanks for installing! Type " .. key .. " to open the window: where to level, dungeon prep, reputation, class quests and settings.")
        return
    end
    if last ~= version then
        DEFAULT_CHAT_FRAME:AddMessage(name .. "  |cff40ff40Updated!|r New: " .. ns.WHATS_NEW .. ". Type |cffffd100/ql new|r to see everything.")
        return
    end
    if not db.loginMessage then return end
    local count, ready = 0, 0
    for _, q in ipairs(ns.quests or {}) do
        count = count + 1
        if q.complete then ready = ready + 1 end
    end
    local quests = ("%d quest%s"):format(count, count == 1 and "" or "s")
        .. (ready > 0 and (", |cff40ff40%d ready to turn in|r"):format(ready) or "")
    DEFAULT_CHAT_FRAME:AddMessage(name .. "  " .. quests .. "  |cff999999·|r  " .. key .. " opens the window")
end

function handlers.PLAYER_LOGIN()
    if ns.ApplyFactionFix then ns.Safe("faction data", ns.ApplyFactionFix) end
    ApplyOneForAll(db)
    BuildSettings()
    -- Late pass for anything that wanted a Blizzard frame that loads after us.
    for i, fn in ipairs(ns.onLoaded) do ns.Safe("load " .. i, fn, "PLAYER_LOGIN") end
    RebuildCache()
    -- a moment later, once the quest log has filled in
    C_Timer.After(3, function() ns.Safe("login message", ns.LoginMessage) end)
    if ns.ofaJustDisabled then
        ns.ofaJustDisabled = nil
        ns.Print("OneForAll is running, so QuestLite's quest givers, turn-in markers and mob icons are off to avoid doubles. Turn them back on in |cffffd100/ql|r > Settings.")
    end
end

-- QUEST_LOG_UPDATE can fire several times a second in a fight; one rebuild a
-- tenth of a second later covers the whole burst (and makes far less garbage).
local rebuildQueued = false
function handlers.QUEST_LOG_UPDATE()
    if rebuildQueued then return end
    rebuildQueued = true
    C_Timer.After(0.1, function()
        rebuildQueued = false
        ns.Safe("quest cache", RebuildCache)
    end)
end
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
-- The game blocked something and blamed QuestLite ("blocked from an action
-- only available to the Blizzard UI"): keep what it was, so /ql debug can say.
local function Blocked(event, addon, fn)
    if addon ~= ADDON then return end
    QuestLiteDB = QuestLiteDB or {}
    local list = QuestLiteDB.blocked or {}
    QuestLiteDB.blocked = list
    table.insert(list, 1, { fn = tostring(fn), at = time(), combat = InCombatLockdown() and true or false,
        kind = event == "ADDON_ACTION_FORBIDDEN" and "forbidden" or "blocked",
        version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version") })
    for i = #list, 6, -1 do list[i] = nil end
end
handlers.ADDON_ACTION_BLOCKED = function(...) Blocked("ADDON_ACTION_BLOCKED", ...) end
handlers.ADDON_ACTION_FORBIDDEN = function(...) Blocked("ADDON_ACTION_FORBIDDEN", ...) end

for event in pairs(handlers) do f:RegisterEvent(event) end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local SLASH_KEYS = {
    tracker = "tracker", givers = "questGivers", turnins = "turnInPins", blizzmarkers = "blizzMarkers", mobs = "questMobs", focus = "autoFocus", minimaparea = "minimapArea", pins = "pins", areas = "areas", minimap = "minimap", button = "button",
    dungeon = "dungeon", tooltip = "tooltip", sound = "sound", xp = "killXP", share = "shareQuests",
    announce = "announceProgress", announcedone = "announceObjDone", announcequest = "announceComplete", announcestarter = "announceStarter", party = "partyQuests", links = "chatLinks",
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
    ns.Print("Also: /ql new (what's new), /ql learned (quests learned and shared), /ql dungeons (dungeon quests to grab), /ql rep (reputation quests), /ql class (class quests), /ql next (where to quest next), /ql search <name> (find a quest), /ql why <quest>, /ql report (copyable debug), /ql missing (quests QuestLite doesn't know yet).")
end

SLASH_QUESTLITE1 = "/questlite"
SLASH_QUESTLITE2 = "/ql"
SlashCmdList.QUESTLITE = function(msg)
    local word = (msg or ""):lower():match("^%s*(%S*)")
    if word == "debug" then return Debug() end
    if word == "new" or word == "whatsnew" or word == "changes" then return ns.Safe("whats new", ns.ShowWhatsNew) end
    if word == "learned" and ns.LearnedSummary then
        local mine, theirs, senders = ns.LearnedSummary()
        local st = ns.questShareStats or {}
        ns.Print(("quests QuestLite didn't know: %d learned by you, %d shared by other players (%d this session). Sharing is %s. /ql missing to copy them."):format(
            mine, theirs, senders, (db.shareQuests and "|cff00ff00on|r" or "|cffff4444off|r")))
        return
    end
    if word == "tipdebug" and ns.StartTipDebug then return ns.StartTipDebug() end
    if (word == "search" or word == "find") and ns.SearchFor then
        local text = (msg or ""):match("^%s*%S+%s*(.-)%s*$")
        return ns.Safe("quest search", ns.SearchFor, text)
    end
    if word == "probe" then return ns.Safe("party probe", ns.PartyProbe) end
    if word == "scan" and ns.PartyScanReport then
        return ns.Safe("party scan", function()
            for _, l in ipairs(ns.PartyScanReport()) do ns.Print(l) end
            C_Timer.After(1, function() ns.Print(("party pins drawn after redraw: %d"):format(ns.partyPinCount or 0)) end)
        end)
    end
    if word == "report" and ns.ShowReport then return ns.ShowReport(Debug) end
    if word == "missing" and ns.ShowMissing then return ns.ShowMissing((msg or ""):lower():match("^%s*%S+%s+(%S+)")) end
    if word == "next" and ns.ShowNextZone then return ns.ShowNextZone() end
    if (word == "dungeons" or word == "dungeon") and ns.ShowDungeonQuests then return ns.ShowDungeonQuests() end
    if (word == "rep" or word == "reputation") and ns.ShowWindow then return ns.ShowWindow("rep") end
    if (word == "class" or word == "classquests") and ns.ShowWindow then return ns.ShowWindow("class") end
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
    if word == "config" or word == "options" or word == "settings" then return ns.ShowWindow("settings") end
    if word == "defaults" then
        for _, o in ipairs(ns.OPTIONS) do db[o.key] = o.default end
        for _, o in ipairs(ns.SLIDERS) do db[o.key] = o.default end
        ns.SetOption("tracker", db.tracker) -- applies everything
        ns.Print("settings reset to defaults.")
        return
    end
    if word == "" and ns.ShowWindow then return ns.ShowWindow() end
    if word == "help" then return Status() end
    local key = SLASH_KEYS[word]
    if key then ns.SetOption(key, not db[key]) end
    Status()
end
