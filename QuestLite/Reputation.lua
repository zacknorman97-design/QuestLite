-- Reputation tab, built around goals:
--   left   factions sorted by how much reputation you can earn from quests
--          right now (home cities folded under their own heading), with a
--          marker when you're carrying turn-in items for them
--   right  your standing with a bar, how far the quests you can do now take
--          you ("+4,350: enough for Honored"), repeatable turn-ins with the
--          items in your bags, then the faction's quests as chain cards
-- Same quest list and detail pages as Dungeon Prep (QuestCards.lua).
-- Data: QuestLiteRep / QuestLiteRepItems in QuestLite_Text.

local ADDON, ns = ...
local frame, questList
local selected -- factionID
local showAll = false
local listOffset = 0
local LIST_ROWS = 34
local NEAR = 5 -- by default, quests up to this many levels above you

-- Home cities: you earn these just by leveling, so they're folded away.
local HOME = { [47] = true, [54] = true, [69] = true, [72] = true, [76] = true, [81] = true, [68] = true, [530] = true }
-- Factions only one side can earn standing with.
local SIDE = {
    [47] = "A", [54] = "A", [69] = "A", [72] = "A", [509] = "A", [730] = "A", [890] = "A", [471] = "A", [589] = "A",
    [76] = "H", [81] = "H", [68] = "H", [530] = "H", [510] = "H", [729] = "H", [889] = "H",
}
-- Where each standing starts, in total reputation.
local REACTION_MIN = { -42000, -6000, -3000, 0, 3000, 9000, 21000, 42000 }

local byFaction -- factionID -> { questID, ... }
local function Index()
    if byFaction then return true end
    if not QuestLiteRep then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if load then pcall(load, "QuestLite_Text") end
    end
    if not QuestLiteRep then return false end
    byFaction = {}
    for qid, r in pairs(QuestLiteRep) do
        for i = 1, #r, 2 do
            if r[i + 1] > 0 then
                byFaction[r[i]] = byFaction[r[i]] or {}
                table.insert(byFaction[r[i]], qid)
            end
        end
    end
    return true
end

local function Amount(qid, f)
    local r = QuestLiteRep and QuestLiteRep[qid]
    if not r then return 0 end
    for i = 1, #r, 2 do if r[i] == f then return r[i + 1] end end
    return 0
end

local function Repeatable(qid)
    local q = ns.StartsData and ns.StartsData.Quests[qid]
    return q and q[12] and true or false
end

local function Comma(n)
    local s = tostring(math.floor(n + 0.5))
    while true do
        local k
        s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        if k == 0 then break end
    end
    return s
end

-- Your standing: reaction (1-8), total value, label, r, g, b. nil if unknown.
local function Standing(f)
    local reaction, value
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local ok, d = pcall(C_Reputation.GetFactionDataByID, f)
        if ok and type(d) == "table" and d.reaction then reaction, value = d.reaction, d.currentStanding end
    end
    if not reaction and GetFactionInfoByID then
        local ok, _, _, standing, _, _, barValue = pcall(GetFactionInfoByID, f)
        if ok and standing then reaction, value = standing, barValue end
    end
    if not reaction or (ns.IsSecret and (ns.IsSecret(reaction) or ns.IsSecret(value))) then return end
    local c = FACTION_BAR_COLORS and FACTION_BAR_COLORS[reaction] or { r = 1, g = 1, b = 1 }
    return reaction, value, _G["FACTION_STANDING_LABEL" .. reaction] or "", c.r, c.g, c.b
end

local function ReactionAt(value)
    local reaction = 1
    for i, min in ipairs(REACTION_MIN) do if value >= min then reaction = i end end
    return reaction
end

-- Items in your bags for a repeatable turn-in: { {itemID, have, need}, ... }
local function TurnInItems(qid)
    local list = QuestLiteRepItems and QuestLiteRepItems[qid]
    if not list then return end
    local out = {}
    for i = 1, #list, 2 do
        local id, need = list[i], list[i + 1]
        local have = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id)) or (GetItemCount and GetItemCount(id)) or 0
        if ns.IsSecret and ns.IsSecret(have) then have = 0 end
        out[#out + 1] = { id, have or 0, need }
    end
    return out
end

local function ItemName(id)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if not name and GetItemInfo then name = GetItemInfo(id) end
    if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return name or "turn-in items"
end

-- "Have 23 Minion's Scourgestone" (green when you can hand some in)
local function TurnInNote(qid)
    local items = TurnInItems(qid)
    if not items then return end
    local parts, ready = {}, true
    for _, it in ipairs(items) do
        if it[2] > 0 then
            parts[#parts + 1] = ("%d %s"):format(it[2], ItemName(it[1]))
            if it[3] > 0 and it[2] < it[3] then ready = false end
        else
            ready = false
        end
    end
    if #parts == 0 then return nil, false end
    return "In your bags: " .. table.concat(parts, ", "), ready
end

---------------------------------------------------------------------------
-- quest records for a faction, filtered to your character (and level unless "All levels")
local recordCache, cacheKey = {}, nil
local function Records(f)
    local player = ns.PlayerQuestState()
    local key = player.level .. ":" .. tostring(showAll)
    if cacheKey ~= key then recordCache, cacheKey = {}, key end
    if recordCache[f] then return recordCache[f] end
    local out = {}
    for _, qid in ipairs(byFaction[f] or {}) do
        local rec = ns.QuestRecord(qid)
        if showAll or (rec[4] or 0) <= player.level + NEAR then out[#out + 1] = rec end
    end
    table.sort(out, function(a, b) if a[3] ~= b[3] then return a[3] < b[3] end return a[1] < b[1] end)
    recordCache[f] = out
    return out
end

-- What you can earn now: reputation from quests you can do (not repeatables),
-- open quest count, and whether you carry turn-in items.
local function Potential(f)
    local gain, open, inLog, carrying = 0, 0, 0, false
    for _, rec in ipairs(Records(f)) do
        local st = ns.QuestStatusOf(rec)
        if st ~= "other" and st ~= "done" then
            if Repeatable(rec[1]) then
                local note = TurnInNote(rec[1])
                if note then carrying = true end
            elseif st == "available" or st == "maybe" or st == "log" then
                gain = gain + Amount(rec[1], f)
                if st == "log" then inLog = inLog + 1 else open = open + 1 end
            end
        end
    end
    return gain, open, inLog, carrying
end

local function Factions()
    local main, cities = {}, {}
    local mine = ns.PlayerQuestState().faction
    for f in pairs(byFaction or {}) do
        if not (SIDE[f] and mine and SIDE[f] ~= mine) then
            local name, known = ns.FactionName(f)
            if known then
                local gain, open, inLog, carrying = Potential(f)
                if gain > 0 or open > 0 or inLog > 0 or carrying or showAll then
                    local d = { faction = f, name = name, gain = gain, open = open, inLog = inLog, carrying = carrying }
                    table.insert(HOME[f] and cities or main, d)
                end
            end
        end
    end
    local function byGain(a, b)
        if a.carrying ~= b.carrying then return a.carrying end
        if a.gain ~= b.gain then return a.gain > b.gain end
        return a.name < b.name
    end
    table.sort(main, byGain)
    table.sort(cities, byGain)
    local rows = {}
    if #main > 0 then rows[#rows + 1] = { heading = "Factions" } end
    for _, d in ipairs(main) do rows[#rows + 1] = d end
    if #cities > 0 then rows[#rows + 1] = { heading = "Home cities" } end
    for _, d in ipairs(cities) do rows[#rows + 1] = d end
    return rows
end

---------------------------------------------------------------------------
local Fill
local factionCache
local function Invalidate() factionCache = nil end
local ev = CreateFrame("Frame")
for _, e in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "PLAYER_LEVEL_UP", "UPDATE_FACTION", "BAG_UPDATE_DELAYED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", Invalidate)

local function Build(parent)
    frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints()

    local left = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    left:SetPoint("TOPLEFT", 8, -40)
    left:SetPoint("BOTTOMLEFT", 8, 8)
    left:SetWidth(232)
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
    frame.heading:SetText("Reputation")

    frame.all = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    frame.all:SetSize(22, 22)
    frame.all:SetPoint("TOPLEFT", 150, -10)
    frame.all.label = frame.all:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.all.label:SetPoint("LEFT", frame.all, "RIGHT", 0, 1)
    frame.all.label:SetText("All levels")
    frame.all:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("All levels", 1, 1, 1)
        GameTooltip:AddLine(("Off: quests up to %d levels above you. On: every quest, and every faction."):format(NEAR), 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    frame.all:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.all:SetScript("OnClick", function(self)
        showAll = self:GetChecked() and true or false
        listOffset = 0
        Invalidate()
        Fill(true)
    end)

    frame.list = {}
    for i = 1, LIST_ROWS do
        local r = CreateFrame("Button", nil, left)
        r:SetHeight(24)
        r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 25)
        r:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * 25)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT")
        r.hl:SetAllPoints()
        r.hl:SetAtlas("Options_List_Active")
        r.hl:SetBlendMode("ADD")
        r.sel = r:CreateTexture(nil, "BACKGROUND")
        r.sel:SetAllPoints()
        r.sel:SetAtlas("Options_List_Active")
        r.sel:SetAlpha(0.6)
        r.sel:Hide()
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        r.name:SetPoint("LEFT", 8, 0)
        r.name:SetWidth(140)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.count = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.count:SetPoint("RIGHT", -6, 0)
        r:SetScript("OnClick", function(self) if self.faction then selected = self.faction; Fill(true) end end)
        r:SetScript("OnEnter", function(self)
            if not self.faction then return end
            local d = self.data
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(d.name, 1, 1, 1)
            local reaction, value, label, sr, sg, sb = Standing(self.faction)
            if reaction then GameTooltip:AddLine(label, sr, sg, sb) end
            if d.gain > 0 then GameTooltip:AddLine(("+%s from %d quest%s you can do now"):format(Comma(d.gain), d.open + d.inLog, (d.open + d.inLog) == 1 and "" or "s"), 1, 0.82, 0) end
            if d.carrying then GameTooltip:AddLine("You're carrying turn-in items for them", 0.3, 1, 0.3) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        frame.list[i] = r
    end

    -- right side: header, standing bar, projection, turn-ins, then the quest list
    local right = CreateFrame("Frame", nil, frame)
    right:SetPoint("TOPLEFT", 250, -8)
    right:SetPoint("BOTTOMRIGHT", -12, 4)
    frame.header = right:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.header:SetPoint("TOPLEFT", 6, -6)

    local bar = CreateFrame("StatusBar", nil, right)
    bar:SetPoint("TOPLEFT", 6, -30)
    bar:SetPoint("TOPRIGHT", -30, -30)
    bar:SetHeight(14)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetMinMaxValues(0, 1)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetColorTexture(0, 0, 0, 0.5)
    bar.gain = bar:CreateTexture(nil, "ARTWORK", nil, -1) -- what the quests would add
    bar.gain:SetPoint("TOPLEFT")
    bar.gain:SetPoint("BOTTOMLEFT")
    bar.gain:SetColorTexture(1, 0.82, 0, 0.35)
    bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.text:SetPoint("CENTER", 0, 0)
    frame.bar = bar

    frame.goal = right:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.goal:SetPoint("TOPLEFT", 6, -50)
    frame.goal:SetPoint("RIGHT", -10, 0)
    frame.goal:SetJustifyH("LEFT")

    local line = right:CreateTexture(nil, "ARTWORK")
    line:SetAtlas("Options_HorizontalDivider", true)
    line:SetPoint("TOPLEFT", 0, -70)
    line:SetPoint("TOPRIGHT", 0, -70)
    local holder = CreateFrame("Frame", nil, right)
    holder:SetPoint("TOPLEFT", 0, -76)
    holder:SetPoint("BOTTOMRIGHT")
    questList = ns.NewQuestList(holder, 0)
    return frame
end

local function ShowStanding(f)
    local bar = frame.bar
    local gain = Potential(f)
    local reaction, value, label, sr, sg, sb = Standing(f)
    if not reaction then reaction, value, label, sr, sg, sb = 4, 0, FACTION_STANDING_LABEL4 or "Neutral", 1, 1, 0 end
    local min = REACTION_MIN[reaction]
    local max = REACTION_MIN[reaction + 1] or 42999
    local span = math.max(1, max - min)
    bar:SetStatusBarColor(sr, sg, sb)
    bar:SetValue(math.max(0, math.min(1, (value - min) / span)))
    local w = bar:GetWidth() or 300
    local gainW = math.max(0, math.min(1, (value + gain - min) / span)) * w
    bar.gain:SetWidth(math.max(1, gainW))
    bar.gain:SetShown(gain > 0)
    bar.text:SetText(("%s  %s / %s"):format(label, Comma(value - min), Comma(span)))

    if gain > 0 then
        local after = ReactionAt(value + gain)
        local goal
        if after > reaction then
            goal = ("enough for |cff40ff40%s|r"):format(_G["FACTION_STANDING_LABEL" .. after] or "the next standing")
        else
            goal = ("%s short of %s"):format(Comma(max - value - gain), _G["FACTION_STANDING_LABEL" .. (reaction + 1)] or "the next standing")
        end
        frame.goal:SetText(("Quests you can do now: |cffffd100+%s|r, %s"):format(Comma(gain), goal))
    else
        frame.goal:SetText("|cffaaaaaaNo one-time quests for them you can do right now.|r")
    end
end

Fill = function(newFaction)
    if not Index() then
        frame.header:SetText("")
        questList:SetRecords({}, "|cffff4444Reputation data didn't load. Make sure the QuestLite_Text folder is installed and enabled.|r")
        return
    end
    factionCache = factionCache or Factions()
    local rows = factionCache
    local found, firstFaction = false, nil
    for _, d in ipairs(rows) do
        if d.faction == selected then found = true end
        firstFaction = firstFaction or d.faction
    end
    if not found then
        selected = firstFaction
        newFaction = true
    end

    local fitList = math.max(1, math.floor(((frame.left:GetHeight() or 470) - 8) / 25))
    if #rows > fitList then fitList = fitList - 1 end
    listOffset = math.max(0, math.min(listOffset, #rows - fitList))
    frame.left.atEnd = listOffset + fitList >= #rows
    frame.listMore:SetText(frame.left.atEnd and (listOffset > 0 and "Scroll up for more" or "") or "Scroll for more")
    for i, r in ipairs(frame.list) do
        local d = i <= fitList and rows[i + listOffset]
        r.faction, r.data = nil, nil
        if d and d.heading then
            r.name:SetFontObject(GameFontNormalSmall)
            r.name:SetText(d.heading:upper())
            r.name:SetTextColor(0.6, 0.6, 0.6)
            r.count:SetText("")
            r.sel:Hide()
            r.hl:Hide()
            r:Show()
        elseif d then
            r.faction, r.data = d.faction, d
            r.hl:Show()
            r.name:SetFontObject(GameFontNormal)
            r.name:SetText(d.name)
            if (r.name:GetStringWidth() or 0) > 140 then r.name:SetFontObject(GameFontNormalSmall) end
            local reaction, _, _, sr, sg, sb = Standing(d.faction)
            if reaction then r.name:SetTextColor(sr, sg, sb) else r.name:SetTextColor(1, 0.82, 0) end
            r.count:SetText((d.carrying and "|TInterface\\GossipFrame\\ActiveQuestIcon:12|t " or "")
                .. (d.gain > 0 and ("|cffffd100+" .. Comma(d.gain) .. "|r") or ""))
            r.sel:SetShown(d.faction == selected)
            r:Show()
        else
            r:Hide()
        end
    end

    frame.header:SetText(selected and ns.FactionName(selected) or "")
    frame.bar:SetShown(selected ~= nil)
    if selected then ShowStanding(selected) else frame.goal:SetText("") end
    local records = selected and Records(selected) or {}
    local empty = selected and "Nothing left to pick up for this faction at your level. Tick \"All levels\" to see the rest."
        or "No reputation quests for you right now. Tick \"All levels\"."
    if newFaction or questList.records ~= records then
        local f = selected
        questList:SetRecords(records, empty, {
            note = function(id)
                local rep = ("+%d %s"):format(Amount(id, f), (ns.FactionName(f)))
                if Repeatable(id) then
                    local carry, ready = TurnInNote(id)
                    rep = rep .. " each" .. (carry and ("  " .. (ready and "|cff40ff40" or "|cffffffff") .. carry .. "|r") or "")
                end
                return rep
            end,
            sectionOf = function(card)
                local first = card.steps[1]
                if card.single and first and Repeatable(first.id) then return 0, "Repeatable turn-ins" end
                return 1, "Quests"
            end,
        })
    else
        questList:Render()
    end
end

ns.TabPanels = ns.TabPanels or {}
ns.TabPanels.rep = { title = "Reputation", Build = Build, Refresh = function() ns.Safe("reputation quests", Fill) end }
