-- Class Quests tab, built around milestones:
--   "Up next"   the class quest you can pick up now (or the next one you'll
--               reach), one click to its details or the map
--   milestones  your class quests grouped by level (10, 20, 30...), chains
--               labelled with what they unlock where known (Defensive Stance,
--               totems, Bear Form, the paladin and warlock mounts...)
-- Also tells you in chat when you level into a new class quest, and once at
-- login if any are waiting. Same quest list and detail pages as Dungeon Prep.

local ADDON, ns = ...
local frame, questList
local recordKey, records
local showDone = false

local function Has(list, v) for _, x in ipairs(list) do if x == v then return true end end return false end

-- What a chain unlocks, by the name of one of its quests. Only the ones that
-- matter most; everything else shows its final reward instead.
local UNLOCKS = {
    ["Path of Defense"] = "Defensive Stance",
    ["Bartleby's Mug"] = "Defensive Stance",
    ["Call of Earth"] = "Earth Totem",
    ["Call of Fire"] = "Fire Totem",
    ["Call of Water"] = "Water Totem",
    ["Call of Air"] = "Air Totem",
    ["Body and Heart"] = "Bear Form",
    ["Aquatic Form"] = "Aquatic Form",
    ["Power over Poison"] = "Cure Poison",
    ["Training the Beast"] = "Pet taming",
    ["The Tome of Divinity"] = "Redemption",
    ["A Paladin's Steed"] = "Warhorse (mount)",
    ["Judgment and Redemption"] = "Charger (epic mount)",
    ["Justice and Retribution"] = "Charger (epic mount)",
    ["Summon Felsteed"] = "Felsteed (mount)",
    ["Dreadsteed of Xoroth"] = "Dreadsteed (epic mount)",
}

local function UnlockOfIds(ids, names)
    for k = #ids, 1, -1 do
        local u = UNLOCKS[names[k]]
        if u then return u end
    end
end

-- A class quest is one only a few classes can take; lists that just leave one
-- class out ("everyone but warlocks") and profession quests don't count.
local function IsMine(q, player)
    local races, classes, faction = q[4], q[5], q[11]
    return classes and #classes <= 4 and not q[9] and player.class and Has(classes, player.class)
        and not (races and player.race and not Has(races, player.race))
        and not (faction and player.faction and faction ~= player.faction)
end

local function ClassRecords()
    local player = ns.PlayerQuestState()
    local key = tostring(player.class) .. ":" .. tostring(player.race) .. ":" .. tostring(player.faction)
    if records and recordKey == key then return records end
    local out = {}
    local D = ns.StartsData
    for qid, q in pairs(D and D.Quests or {}) do
        if IsMine(q, player) then out[#out + 1] = ns.QuestRecord(qid) end
    end
    table.sort(out, function(a, b) if a[3] ~= b[3] then return a[3] < b[3] end return a[1] < b[1] end)
    records, recordKey = out, key
    return out
end

local function Link(rec)
    return ("|cffffff00|Hquest:%d:%d|h[%s]|h|r"):format(rec[1], rec[3] or 0, rec[2] or "?")
end

local function Where(rec)
    local info = rec[6] and C_Map.GetMapInfo(rec[6])
    local zone = info and info.name ~= "" and info.name
    if rec[5] and zone then return rec[5] .. ", " .. zone end
    return rec[5] or zone
end

-- The quest to do next: the lowest-level one you can pick up now, else the
-- next one you'll reach by leveling. Returns record, status, text.
local function UpNext()
    local soon
    for _, rec in ipairs(ClassRecords()) do
        local st, text = ns.QuestStatusOf(rec)
        if st == "available" then return rec, st, text end
        if st == "later" and not soon and (rec[4] or 0) > ns.PlayerQuestState().level then soon = { rec, st, text } end
    end
    if soon then return soon[1], soon[2], soon[3] end
end

---------------------------------------------------------------------------
-- Chat alerts: new class quests when you level, and a reminder at login.
---------------------------------------------------------------------------
local alerted = {}
local function Ready()
    local out = {}
    for _, rec in ipairs(ClassRecords()) do
        if ns.QuestStatusOf(rec) == "available" then out[#out + 1] = rec end
    end
    return out
end

local function Alert(login)
    if not (ns.db and ns.db.classAlert) then return end
    local ready = Ready()
    if login then
        for _, rec in ipairs(ready) do alerted[rec[1]] = true end
        if #ready == 1 then
            ns.Print(("A class quest is waiting: %s (%s). |cff999999/ql class|r"):format(Link(ready[1]), Where(ready[1]) or "?"))
        elseif #ready > 1 then
            ns.Print(("%d class quests are waiting, starting with %s. |cff999999/ql class|r"):format(#ready, Link(ready[1])))
        end
        return
    end
    for _, rec in ipairs(ready) do
        if not alerted[rec[1]] then
            alerted[rec[1]] = true
            ns.Print(("New class quest: %s from %s. |cff999999/ql class|r"):format(Link(rec), Where(rec) or "?"))
            if ns.db.sound and PlaySound and SOUNDKIT and SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01 then
                pcall(PlaySound, SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01)
            end
        end
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_LEVEL_UP")
ev:SetScript("OnEvent", function(_, event)
    -- give the game a moment: level and completed quests update a little later
    C_Timer.After(event == "PLAYER_LOGIN" and 8 or 2, function()
        ns.Safe("class quest alert", Alert, event == "PLAYER_LOGIN")
    end)
end)

---------------------------------------------------------------------------
-- Tab
---------------------------------------------------------------------------
local function Build(parent)
    frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints()
    frame.header = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.header:SetPoint("TOPLEFT", 16, -14)

    frame.done = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    frame.done:SetSize(22, 22)
    frame.done:SetPoint("TOPRIGHT", -120, -10)
    frame.done.label = frame.done:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.done.label:SetPoint("LEFT", frame.done, "RIGHT", 0, 1)
    frame.done.label:SetText("Show completed")
    frame.done:SetScript("OnClick", function(self)
        showDone = self:GetChecked() and true or false
        questList.records = nil -- rebuild with the new setting
        ns.TabPanels.class.Refresh()
    end)

    -- "Up next" card
    local next = CreateFrame("Button", nil, frame, "InsetFrameTemplate")
    next:SetPoint("TOPLEFT", 12, -40)
    next:SetPoint("TOPRIGHT", -12, -40)
    next:SetHeight(56)
    next.hl = next:CreateTexture(nil, "HIGHLIGHT")
    next.hl:SetAllPoints()
    next.hl:SetAtlas("Options_List_Active")
    next.hl:SetBlendMode("ADD")
    next.label = next:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    next.label:SetPoint("TOPLEFT", 12, -8)
    next.title = next:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    next.title:SetPoint("TOPLEFT", next.label, "BOTTOMLEFT", 0, -3)
    next.title:SetPoint("RIGHT", -130, 0)
    next.title:SetJustifyH("LEFT")
    next.title:SetWordWrap(false)
    next.where = next:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    next.where:SetPoint("TOPLEFT", next.title, "BOTTOMLEFT", 0, -2)
    next.where:SetPoint("RIGHT", -130, 0)
    next.where:SetJustifyH("LEFT")
    next.where:SetWordWrap(false)
    next.map = CreateFrame("Button", nil, next, "UIPanelButtonTemplate")
    next.map:SetSize(110, 22)
    next.map:SetPoint("RIGHT", -12, 0)
    next.map:SetText("Show on map")
    next.map:SetScript("OnClick", function(self) ns.ShowQuestOnMap(self.loc) end)
    next:SetScript("OnClick", function(self)
        if self.rec then questList:ShowDetail({ id = self.rec[1], name = self.rec[2], rec = self.rec, level = self.rec[3] }) end
    end)
    frame.next = next

    local holder = CreateFrame("Frame", nil, frame)
    holder:SetPoint("TOPLEFT", 12, -104)
    holder:SetPoint("BOTTOMRIGHT", -12, 4)
    questList = ns.NewQuestList(holder, 0)
    return frame
end

local function FillNext()
    local next = frame.next
    local rec, st, text = UpNext()
    next.rec = rec
    if not rec then
        next.label:SetText("UP NEXT")
        next.title:SetText("Nothing waiting. You're caught up on class quests.")
        next.title:SetTextColor(0.6, 0.6, 0.6)
        next.where:SetText("")
        next.map:Hide()
        return
    end
    local ci = ns.ChainIndex and ns.ChainIndex(rec[1])
    local ids, names = ns.MyChain(ci)
    local unlock = ids and UnlockOfIds(ids, names) or UNLOCKS[rec[2]]
    next.label:SetText(st == "available" and "|cff40ff40READY NOW|r" or ("UP NEXT AT LEVEL %d"):format(rec[4] or 0))
    next.title:SetText(("[%d] %s%s"):format(rec[3] or 0, rec[2] or "?", unlock and ("  |cff40ff40Unlocks " .. unlock .. "|r") or ""))
    local c = ns.DifficultyColor({ level = rec[3] or 0 })
    next.title:SetTextColor(c.r, c.g, c.b)
    next.where:SetText(st == "available" and (text or "") or ((text or "") .. (Where(rec) and ("  |cff999999" .. Where(rec) .. "|r") or "")))
    local loc
    if rec[6] and rec[7] then
        local info = C_Map.GetMapInfo(rec[6])
        if info and info.name and info.name ~= "" then loc = { mapID = rec[6], x = rec[7] / 1000, y = rec[8] / 1000 } end
    end
    next.map.loc = loc
    next.map:SetShown(loc ~= nil)
end

local function Fill()
    local className, classFile = UnitClass("player")
    local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    frame.header:SetText((className or "Class") .. " Quests")
    if c then frame.header:SetTextColor(c.r, c.g, c.b) end
    FillNext()
    local list = ClassRecords()
    if questList.records ~= list then
        questList:SetRecords(list, showDone and "No class quests found for you." or "No class quests left for you. Nice work. Tick \"Show completed\" to see them.", {
            showDone = showDone,
            -- milestones: group by the level the chain (or quest) starts at
            sectionOf = function(card)
                local lvl = card.level or 0
                local bracket = math.floor(lvl / 10) * 10
                if bracket < 10 then return 0, "Starting out" end
                return bracket, ("Level %d"):format(bracket)
            end,
            headerNote = function(card)
                local ids, names = {}, {}
                for k, st in ipairs(card.steps) do ids[k], names[k] = st.id, st.name end
                local u = UnlockOfIds(ids, names)
                return u and ("|cff40ff40Unlocks " .. u .. "|r") or nil
            end,
            note = function(id)
                local q = ns.StartsData and ns.StartsData.Quests[id]
                local u = q and UNLOCKS[q[1]]
                return u and ("|cff40ff40Unlocks " .. u .. "|r") or nil
            end,
        })
    else
        questList:Render()
    end
end

ns.TabPanels = ns.TabPanels or {}
ns.TabPanels.class = { title = "Class Quests", Build = Build, Refresh = function() ns.Safe("class quests", Fill) end }
