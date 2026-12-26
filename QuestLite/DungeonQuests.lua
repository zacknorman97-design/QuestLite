-- Dungeon Prep tab: dungeons for your level on the left; on the right, that
-- dungeon's quests as chain cards (shared with the zone pages, QuestCards.lua).
-- Click a quest for its full details and rewards; "Show on map" pins the giver.
-- The data (every quest whose objectives are inside a dungeon, from QuestieDB)
-- lives in the load-on-demand QuestLite_Text folder.

local ADDON, ns = ...
local frame, questList
local selected -- dungeon areaID
local showAll = false
local listOffset = 0

local marked = false
local function Data()
    if not QuestLiteDungeons then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if load then pcall(load, "QuestLite_Text") end
    end
    -- mark dungeon records (for the D tag), whoever loaded the data first
    if QuestLiteDungeons and not marked then
        marked = true
        for _, d in pairs(QuestLiteDungeons) do
            for _, e in ipairs(d[3]) do e.dungeon = true end
        end
    end
    return QuestLiteDungeons
end

local questDungeon, questRecord -- questID -> dungeon name / dungeon record
local function Index()
    if questDungeon then return true end
    local D = Data()
    if not D then return false end
    questDungeon, questRecord = {}, {}
    for _, d in pairs(D) do for _, e in ipairs(d[3]) do questDungeon[e[1]] = d[1]; questRecord[e[1]] = e end end
    return true
end
function ns.DungeonForQuest(questID) return Index() and questDungeon[questID] or nil end
function ns.DungeonRecord(questID) return Index() and questRecord[questID] or nil end

local Status = function(e) return ns.QuestStatusOf(e) end

-- Recommended levels for the Classic dungeons and raids (the usual guide
-- ranges). Others (Forever's own, Deeprun Tram) go by their quests' levels.
local LEVELS = {
    [2437] = { 13, 18 }, [1581] = { 17, 26 }, [718] = { 17, 24 }, [209] = { 22, 30 },
    [719] = { 24, 32 }, [717] = { 24, 32 }, [721] = { 29, 38 }, [491] = { 29, 38 },
    [796] = { 26, 45 }, [722] = { 37, 46 }, [1337] = { 41, 51 }, [1176] = { 44, 54 },
    [2100] = { 46, 55 }, [1477] = { 50, 60 }, [1584] = { 52, 60 }, [1583] = { 55, 60 },
    [2557] = { 55, 60 }, [2057] = { 58, 60 }, [2017] = { 58, 60 },
    [1977] = { 60, 60, true }, [2159] = { 60, 60, true }, [2717] = { 60, 60, true }, [2677] = { 60, 60, true },
    [3429] = { 60, 60, true }, [3428] = { 60, 60, true }, [3456] = { 60, 60, true },
}

-- "Level 24-32", "Raid, level 60", or "Quests 25-30" from the quest levels.
local function LevelText(areaID, levels)
    local L = LEVELS[areaID]
    if L then
        if L[3] then return "Raid, level " .. L[1] end
        return ("Level %d-%d"):format(L[1], L[2])
    end
    if levels and #levels > 0 then
        local lo, hi = levels[1], levels[#levels]
        return lo == hi and ("Quests level %d"):format(lo) or ("Quests %d-%d"):format(lo, hi)
    end
    return ""
end

-- Dungeons sorted by their typical quest level; "for you" = quests near your level.
local function Dungeons()
    local D = Data()
    local player = ns.PlayerQuestState()
    local out = {}
    for areaID, d in pairs(D or {}) do
        local levels, open, inLog = {}, 0, 0
        for _, e in ipairs(d[3]) do
            local st = Status(e)
            if st ~= "other" then
                levels[#levels + 1] = e[3]
                if st == "available" or st == "maybe" then open = open + 1 end
                if st == "log" then inLog = inLog + 1 end
            end
        end
        if #levels > 0 then
            table.sort(levels)
            local mid = levels[math.ceil(#levels / 2)]
            local near = mid >= player.level - 4 and mid <= player.level + 8
            if showAll or (near and (open > 0 or inLog > 0)) then
                out[#out + 1] = { areaID = areaID, name = d[1], level = mid, open = open, inLog = inLog,
                    range = LevelText(areaID, levels) }
            end
        end
    end
    table.sort(out, function(a, b) if a.level ~= b.level then return a.level < b.level end return a.name < b.name end)
    return out
end

---------------------------------------------------------------------------
-- Sections: sorted by what you do with each quest
---------------------------------------------------------------------------
local NOW, INSIDE, INLOG, LATER, DONE = "Pick up now", "Pick up inside", "In your quest log", "Not yet", "Done"
local UNKNOWN = "Start not known"
local function NextStep(card)
    for _, st in ipairs(card.steps) do if st.next then return st end end
end
local function SectionOf(card)
    local st = NextStep(card)
    if not st or st.state == "done" then return 6, DONE end
    if st.state == "log" then return 2, INLOG end
    if st.state == "later" or st.state == "locked" then return 4, LATER end
    -- by where you pick it up: outside now, or once you're in the dungeon
    local _, _, kind = ns.QuestStartText(st.rec)
    if kind == "inside" or kind == "item" then return 3, INSIDE end
    if kind == "unknown" then return 5, UNKNOWN end -- no start in the data: not "pick up now"
    return 1, NOW
end

-- "Pick up now: 2 (Dustwallow Marsh, inside)  ·  In your log: 1  ·  Not yet: 6"
local function Summary(L)
    local counts, cards = L.sectionCounts or {}, L.sectionCards or {}
    local parts = {}
    if counts[NOW] then
        local zones, seen = {}, {}
        for _, card in ipairs(cards[NOW]) do
            local st = NextStep(card)
            local kind
            if st and st.rec then kind = select(3, ns.QuestStartText(st.rec)) end
            local z
            if kind == "inside" or kind == "item" then z = "inside"
            else
                local info = st and st.rec and st.rec[6] and C_Map.GetMapInfo(st.rec[6])
                z = info and info.name ~= "" and info.name
            end
            if z and not seen[z] then seen[z] = true; zones[#zones + 1] = z end
        end
        parts[#parts + 1] = ("|cffffd100Pick up now:|r %d%s"):format(counts[NOW], #zones > 0 and (" (" .. table.concat(zones, ", ") .. ")") or "")
    end
    if counts[INLOG] then parts[#parts + 1] = ("|cff40ff40In your log:|r %d"):format(counts[INLOG]) end
    if counts[INSIDE] then parts[#parts + 1] = ("|cffffd100Pick up inside:|r %d"):format(counts[INSIDE]) end
    if counts[LATER] then parts[#parts + 1] = ("|cff999999Not yet:|r %d"):format(counts[LATER]) end
    local first = #parts > 0 and table.concat(parts, "   ") or "Nothing to pick up here."
    frame.headerSub:SetText(first .. "\n|cff999999Click a quest for where to go. D = inside the dungeon, + = group content.|r")
end

-- Each line's note: its place in its chain (set by the list), then the usual note.
local function ChainNote(id, st)
    local note = ns.DefaultQuestNote(id)
    local extra = st and st.extraNote
    if extra and note then return extra .. " · " .. note end
    return extra or note
end

local LIST_OPTS = {
    paths = true, -- one row per dungeon quest, with how far along its path you are
    note = ChainNote,
    sectionOf = SectionOf,
    sectionCounts = true,
    foldable = { [LATER] = true, [INLOG] = true },
    -- "Not yet" starts open: most of a dungeon's quests are often there
    closedByDefault = {},
    onRender = Summary,
}

---------------------------------------------------------------------------
-- Tab
---------------------------------------------------------------------------
local LIST_ROWS = 34
local ROW_H = 36 -- two lines: name, then the level range
local Fill

local function Build(parent)
    frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints()

    local left = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    left:SetPoint("TOPLEFT", 8, -40)
    left:SetPoint("BOTTOMLEFT", 8, 8)
    left:SetWidth(262)
    left:EnableMouseWheel(true)
    left:SetScript("OnMouseWheel", function(_, delta)
        if delta < 0 and left.atEnd then return end
        listOffset = math.max(0, listOffset - delta)
        Fill()
    end)
    frame.left = left
    frame.listMore = left:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    frame.listMore:SetPoint("BOTTOM", 0, 6)

    frame.heading = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.heading:SetPoint("TOPLEFT", 16, -14)
    frame.heading:SetText("Dungeons")

    frame.all = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    frame.all:SetSize(22, 22)
    frame.all:SetPoint("LEFT", frame.heading, "RIGHT", 40, 0)
    frame.all.label = frame.all:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.all.label:SetPoint("LEFT", frame.all, "RIGHT", 0, 1)
    frame.all.label:SetText("Show all")
    frame.all:SetScript("OnClick", function(self) showAll = self:GetChecked() and true or false; listOffset = 0; Fill() end)

    frame.list = {}
    for i = 1, LIST_ROWS do
        local r = CreateFrame("Button", nil, left)
        r:SetHeight(ROW_H - 1)
        r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_H)
        r:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * ROW_H)
        r:SetHighlightAtlas("Options_List_Active", "ADD")
        r.sel = r:CreateTexture(nil, "BACKGROUND")
        r.sel:SetAllPoints()
        r.sel:SetAtlas("Options_List_Active")
        r.sel:SetAlpha(0.6)
        r.sel:Hide()
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        r.name:SetPoint("TOPLEFT", 8, -4)
        r.name:SetWidth(160)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.range = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.range:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
        r.range:SetTextColor(0.62, 0.62, 0.62)
        r.count = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.count:SetPoint("RIGHT", -6, 0)
        r:SetScript("OnClick", function(self) selected = self.areaID; Fill(true) end)
        frame.list[i] = r
    end

    -- right side: header + the shared quest list
    local right = CreateFrame("Frame", nil, frame)
    right:SetPoint("TOPLEFT", 280, -8)
    right:SetPoint("BOTTOMRIGHT", -12, 4)
    frame.header = right:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.header:SetPoint("TOPLEFT", 6, -6)
    frame.headerSub = right:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.headerSub:SetPoint("TOPLEFT", frame.header, "BOTTOMLEFT", 0, -4)
    frame.headerSub:SetTextColor(0.75, 0.75, 0.75)
    frame.headerSub:SetPoint("RIGHT", right, "RIGHT", -6, 0)
    frame.headerSub:SetJustifyH("LEFT")
    local line = right:CreateTexture(nil, "ARTWORK")
    line:SetAtlas("Options_HorizontalDivider", true)
    line:SetPoint("TOPLEFT", 0, -54)
    line:SetPoint("TOPRIGHT", 0, -54)
    local holder = CreateFrame("Frame", nil, right)
    holder:SetPoint("TOPLEFT", 0, -60)
    holder:SetPoint("BOTTOMRIGHT")
    questList = ns.NewQuestList(holder, 0)
    return frame
end

Fill = function(newDungeon)
    local D = Data()
    if not D then
        frame.header:SetText("")
        frame.headerSub:SetText("")
        questList:SetRecords({}, "|cffff4444Dungeon data didn't load. Make sure the QuestLite_Text folder is installed and enabled.|r")
        return
    end
    local list = Dungeons()
    if not selected or not D[selected] then
        local instance = GetInstanceInfo and GetInstanceInfo()
        for areaID, d in pairs(D) do if instance and d[1] == instance then selected = areaID end end
        if not selected and list[1] then selected = list[1].areaID end
        newDungeon = true
    end
    local fitList = math.max(1, math.floor(((frame.left:GetHeight() or 470) - 8) / ROW_H))
    if #list > fitList then fitList = fitList - 1 end -- room for the scroll hint
    listOffset = math.max(0, math.min(listOffset, #list - fitList))
    frame.left.atEnd = listOffset + fitList >= #list
    frame.listMore:SetText(frame.left.atEnd and (listOffset > 0 and "Scroll up for more" or "") or "Scroll for more")
    for i, r in ipairs(frame.list) do
        local d = i <= fitList and list[i + listOffset]
        if d then
            r.areaID = d.areaID
            local c = ns.DifficultyColor({ level = d.level })
            -- long names drop to the small font instead of wrapping out of the row
            r.name:SetFontObject(GameFontNormal)
            r.name:SetText(d.name)
            if (r.name:GetStringWidth() or 0) > 160 then r.name:SetFontObject(GameFontNormalSmall) end
            r.name:SetTextColor(c.r, c.g, c.b)
            r.range:SetText(d.range or "")
            r.count:SetText((d.open > 0 and ("|cffffd100" .. d.open .. " to get|r") or "")
                .. (d.inLog > 0 and (" |cff40ff40" .. d.inLog .. " in log|r") or ""))
            r.sel:SetShown(d.areaID == selected)
            r:Show()
        else
            r.areaID = nil
            r:Hide()
        end
    end
    local d = selected and D[selected]
    local range = d and LevelText(selected, (function()
        local lv = {}
        for _, e in ipairs(d[3]) do lv[#lv + 1] = e[3] end
        table.sort(lv)
        return lv
    end)())
    frame.header:SetText(d and (d[1] .. (range ~= "" and ("  |cff999999" .. range .. "|r") or "")) or "")
    local empty = d and "Nothing left to pick up for this dungeon: you've done them all, or none are for your character."
        or "No dungeons for your level. Tick \"Show all\"."
    if newDungeon or questList.records ~= (d and d[3]) then
        questList:SetRecords(d and d[3] or {}, empty, LIST_OPTS)
    else
        questList:Render() -- keep scroll, expanded chains and an open detail page
    end
end

ns.TabPanels = ns.TabPanels or {}
ns.TabPanels.dungeons = { title = "Dungeon Prep", Build = Build, Refresh = function() ns.Safe("dungeon quests", Fill) end }

function ns.ShowDungeonQuests() ns.ShowWindow("dungeons") end
