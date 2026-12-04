-- Copyable reports:
--   /ql report   debug info and any errors, ready to paste into a bug report
--   /ql missing  quests you've accepted that QuestLite has no data for, with
--                where you were and who gave them (fills the gaps in Forever's
--                new content)

local ADDON, ns = ...

---------------------------------------------------------------------------
-- Missing quests: remembered when you accept a quest QuestLite doesn't know
---------------------------------------------------------------------------
local function Known(questID)
    local D = ns.StartsData
    return D and ((D.Quests and D.Quests[questID]) or (D.Ends and D.Ends[questID])) and true or false
end

local function Plain(v)
    if v == nil or (ns.IsSecret and ns.IsSecret(v)) then return nil end
    return v
end

local f = CreateFrame("Frame")
f:RegisterEvent("QUEST_ACCEPTED")
f:SetScript("OnEvent", function(_, _, questID)
    ns.Safe("missing quests", function()
        if not (questID and QuestLiteDB) or Known(questID) then return end
        QuestLiteDB.missing = QuestLiteDB.missing or {}
        if QuestLiteDB.missing[questID] then return end
        local entry = { title = Plain(C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(questID)) }
        local index = C_QuestLog.GetLogIndexForQuestID(questID)
        local info = index and C_QuestLog.GetInfo and C_QuestLog.GetInfo(index)
        if info then entry.level = Plain(info.level) end
        entry.giver = Plain(UnitName("npc")) or Plain(UnitName("target"))
        local mapID = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        local pos = mapID and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, "player")
        if pos then
            local x, y = pos:GetXY()
            if Plain(x) then entry.mapID, entry.x, entry.y = mapID, x, y end
        end
        entry.date = date and date("%Y-%m-%d")
        QuestLiteDB.missing[questID] = entry
    end)
end)

---------------------------------------------------------------------------
-- Copy box
---------------------------------------------------------------------------
local box
local function CopyBox(title, text)
    if not box then
        box = CreateFrame("Frame", "QuestLiteCopyBox", UIParent, "BasicFrameTemplateWithInset")
        box:SetSize(560, 380)
        box:SetPoint("CENTER")
        box:SetFrameStrata("DIALOG")
        box:SetMovable(true)
        box:EnableMouse(true)
        box:RegisterForDrag("LeftButton")
        box:SetScript("OnDragStart", box.StartMoving)
        box:SetScript("OnDragStop", box.StopMovingOrSizing)
        tinsert(UISpecialFrames, "QuestLiteCopyBox")
        box.title = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        box.title:SetPoint("TOP", 0, -5)
        box.hint = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        box.hint:SetPoint("BOTTOM", 0, 10)
        box.hint:SetText("Ctrl+A then Ctrl+C to copy. Escape to close.")
        local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 12, -30)
        scroll:SetPoint("BOTTOMRIGHT", -32, 30)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject(ChatFontNormal)
        edit:SetWidth(500)
        edit:SetScript("OnEscapePressed", function() box:Hide() end)
        scroll:SetScrollChild(edit)
        box.edit = edit
    end
    box.title:SetText(title)
    box.edit:SetText(text)
    box:Show()
    box.edit:SetFocus()
    box.edit:HighlightText()
end

local function Strip(s)
    return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""))
end

function ns.ShowReport(debugFn)
    local lines = {}
    local orig = ns.Print
    ns.Print = function(t) lines[#lines + 1] = Strip(t) end
    pcall(debugFn)
    ns.Print = orig
    local n = 0
    for _ in pairs(QuestLiteDB and QuestLiteDB.missing or {}) do n = n + 1 end
    lines[#lines + 1] = "missing quests recorded: " .. n .. " (/ql missing)"
    if ns.errors and #ns.errors > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "errors:"
        for _, e in ipairs(ns.errors) do lines[#lines + 1] = Strip(e) end
    end
    CopyBox("QuestLite report", table.concat(lines, "\n"))
end

function ns.ShowMissing(arg)
    local missing = QuestLiteDB and QuestLiteDB.missing or {}
    if arg == "clear" then
        if QuestLiteDB then QuestLiteDB.missing = {} end
        ns.Print("missing quest list cleared.")
        return
    end
    local ids = {}
    for id in pairs(missing) do ids[#ids + 1] = id end
    table.sort(ids)
    local learned = ns.LearnedExport and ns.LearnedExport() or {}
    if #ids == 0 and #learned == 0 then
        ns.Print("no missing quests recorded. Every quest you've accepted is in QuestLite's data.")
        return
    end
    local lines = { "QuestLite missing quests (questID | title | level | giver | zone x, y | date)" }
    for _, id in ipairs(ids) do
        local e = missing[id]
        local zone = e.mapID and C_Map.GetMapInfo(e.mapID)
        lines[#lines + 1] = ("%d | %s | %s | %s | %s %s | %s"):format(id, e.title or "?", tostring(e.level or "?"),
            e.giver or "?", zone and zone.name or tostring(e.mapID or "?"),
            e.x and ("%.1f, %.1f"):format(e.x * 100, e.y * 100) or "?", e.date or "")
    end
    if #learned > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Learned and shared (questID^name^level^minLevel^npcID^giver^mapID^x^y^faction), for the data tools:"
        for _, l in ipairs(learned) do lines[#lines + 1] = l end
    end
    CopyBox(("Missing quests (%d)"):format(#ids), table.concat(lines, "\n"))
end
