-- Quest search: a box in the window's top bar, usable from any tab. Matches quest
-- names, then quest giver names, and (ticked) objective text. Results use the
-- shared quest list (QuestCards.lua), so they get the same lines, chains and
-- quest page as the other tabs. Everything searched is already loaded.

local ADDON, ns = ...
local page, box, questList, hiddenPanel, timer
local MAX_RESULTS = 50
local opts = { objectives = false, showDone = false }

local function LoadText()
    if not QuestLiteObjectiveText then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if load then pcall(load, "QuestLite_Text") end
    end
end

---------------------------------------------------------------------------
-- Index: built once, on the first search
---------------------------------------------------------------------------
local index -- { {id, name (lower), giver (lower)}, ... }
local function Index()
    if index then return index end
    local D = ns.StartsData
    if not D then return {} end
    local giverOf = {}
    for npc, list in pairs(D.Givers or {}) do
        local name = D.Names and D.Names[npc]
        if name then for _, q in ipairs(list) do giverOf[q] = giverOf[q] or name:lower() end end
    end
    index = {}
    local at = {}
    local function Add(id, name, giver)
        if type(id) ~= "number" or type(name) ~= "string" then return end
        local e = at[id]
        if not e then
            e = { id, name:lower(), "" }
            at[id] = e
            index[#index + 1] = e
        end
        if giver and giver ~= "" and giver ~= "item" and not e[3]:find(giver:lower(), 1, true) then
            e[3] = e[3] == "" and giver:lower() or (e[3] .. "|" .. giver:lower())
        end
    end
    for id, q in pairs(D.Quests or {}) do Add(id, q[1], giverOf[id]) end
    -- quests only the load-on-demand data knows: dungeon quests (givers
    -- inside), quests that start from a drop (with the mob), chain parts
    LoadText()
    for _, d in pairs(QuestLiteDungeons or {}) do
        for _, e in ipairs(d[3]) do Add(e[1], e[2], e[5]) end
    end
    for id, q in pairs(QuestLiteDropQuests or {}) do Add(id, q[1], q[10]) end
    for _, line in ipairs(QuestLiteChains and QuestLiteChains.chains or {}) do
        for id, name in line:gmatch("(%d+):([^|]+)") do Add(tonumber(id), name) end
    end
    table.sort(index, function(a, b) return a[2] < b[2] end)
    return index
end
-- learned quests join StartsData later: rebuild next time
function ns.SearchIndexChanged() index = nil end


-- Lower rank = better match.
local function Rank(e, text)
    local name = e[2]
    if name == text then return 1 end
    if name:sub(1, #text) == text then return 2 end
    local at = name:find(text, 1, true)
    if at then return (name:sub(at - 1, at - 1) == " ") and 3 or 4 end
    if e[3] ~= "" and e[3]:find(text, 1, true) then return 5 end
    if opts.objectives then
        local obj = QuestLiteObjectiveText and QuestLiteObjectiveText[e[1]]
        if type(obj) == "string" and obj:lower():find(text, 1, true) then return 6 end
    end
end

---------------------------------------------------------------------------
-- Results
---------------------------------------------------------------------------
local rankOf = {}
local function SectionOf(card)
    local best = 99
    for _, st in ipairs(card.steps) do
        local r = rankOf[st.id]
        if r and r < best then best = r end
    end
    return best, nil
end

local LIST_OPTS = { sectionOf = SectionOf }

local lastText = ""
local function Run(text)
    if not page then return end
    text = text or lastText
    lastText = text
    text = text:lower():gsub("^%s+", ""):gsub("%s+$", "")
    if #text < 2 then
        page.sub:SetText("Type at least 2 letters.")
        questList:SetRecords({}, " ", LIST_OPTS)
        return
    end
    if opts.objectives then LoadText() end
    local hits = {}
    for _, e in ipairs(Index()) do
        local r = Rank(e, text)
        if r then hits[#hits + 1] = { e[1], r } end
    end
    table.sort(hits, function(a, b) if a[2] ~= b[2] then return a[2] < b[2] end return a[1] < b[1] end)
    wipe(rankOf)
    local records = {}
    for _, h in ipairs(hits) do
        local rec = (ns.DungeonRecord and ns.DungeonRecord(h[1])) or ns.QuestRecord(h[1])
        if rec then
            local st = ns.QuestStatusOf(rec)
            if st ~= "other" and (st ~= "done" or opts.showDone) then
                rankOf[h[1]] = h[2]
                records[#records + 1] = rec
                if #records >= MAX_RESULTS then break end
            end
        end
    end
    LIST_OPTS.showDone = opts.showDone
    local more = #records >= MAX_RESULTS and (" (showing the best %d)"):format(MAX_RESULTS) or ""
    page.sub:SetText(#records > 0 and ("Quests matching \"%s\"%s"):format(text, more) or "")
    questList:SetRecords(records, ("No quests for your character match \"%s\"."):format(text)
        .. (opts.objectives and "" or " Tick \"Search objectives\" to look in quest text too."), LIST_OPTS)
end

---------------------------------------------------------------------------
-- The page (over the open tab, like What's new)
---------------------------------------------------------------------------
local function Tick(label, key, anchor, x)
    local cb = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    cb:SetPoint("LEFT", anchor, "RIGHT", x, 0)
    cb.label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cb.label:SetPoint("LEFT", cb, "RIGHT", 0, 1)
    cb.label:SetText(label)
    cb:SetScript("OnClick", function(self) opts[key] = self:GetChecked() and true or false; Run() end)
    return cb
end

local function BuildPage(window)
    page = CreateFrame("Frame", nil, window.Inset)
    page:SetAllPoints()
    page:SetFrameLevel(window.Inset:GetFrameLevel() + 15)
    page:EnableMouse(true)
    page.bg = page:CreateTexture(nil, "BACKGROUND")
    page.bg:SetAllPoints()
    page.bg:SetColorTexture(0.06, 0.06, 0.06, 0.97)
    page.title = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    page.title:SetPoint("TOPLEFT", 14, -12)
    page.title:SetText("Search")
    page.obj = Tick("Search objectives", "objectives", page.title, 24)
    page.done = Tick("Show completed", "showDone", page.obj.label, 16)
    local close = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    close:SetSize(80, 22)
    close:SetPoint("TOPRIGHT", -10, -8)
    close:SetText("Close")
    close:SetScript("OnClick", function() ns.HideSearch(true) end)
    page.sub = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    page.sub:SetPoint("TOPLEFT", page.title, "BOTTOMLEFT", 0, -6)
    page.sub:SetTextColor(0.75, 0.75, 0.75)
    local line = page:CreateTexture(nil, "ARTWORK")
    line:SetAtlas("Options_HorizontalDivider", true)
    line:SetPoint("TOPLEFT", 6, -54)
    line:SetPoint("TOPRIGHT", -6, -54)
    local holder = CreateFrame("Frame", nil, page)
    holder:SetPoint("TOPLEFT", 6, -60)
    holder:SetPoint("BOTTOMRIGHT", -4, 4)
    questList = ns.NewQuestList(holder, 0)
    page:Hide()
end

function ns.ShowSearch()
    local window = ns.window
    if not window then return end
    if ns.HideWhatsNew then ns.HideWhatsNew() end
    if not page then BuildPage(window) end
    local current = window.current and window.panels and window.panels[window.current]
    if current and current ~= hiddenPanel then
        if hiddenPanel then hiddenPanel:Show() end
        hiddenPanel = current
        current:Hide()
    end
    page:Show()
end

-- clear: also empty the box (Close, Escape, switching tabs)
function ns.HideSearch(clear)
    if clear and box and box:GetText() ~= "" then box.quiet = true; box:SetText(""); box.quiet = false end
    if page and page:IsShown() then
        page:Hide()
        if hiddenPanel then hiddenPanel:Show() end
    end
    hiddenPanel = nil
    if box then box:ClearFocus() end
end

-- The box in the window's top bar (called from Window.lua).
function ns.BuildSearchBox(window, anchor)
    box = CreateFrame("EditBox", "QuestLiteSearchBox", window, "SearchBoxTemplate")
    box:SetSize(170, 20)
    box:SetPoint("RIGHT", anchor, "LEFT", -16, 0)
    box:SetAutoFocus(false)
    if type(box.Instructions) == "table" then box.Instructions:SetText("Search quests") end
    box:HookScript("OnTextChanged", function(self)
        if self.quiet then return end
        local text = self:GetText() or ""
        if text == "" then ns.HideSearch(); return end
        ns.ShowSearch()
        if timer then timer:Cancel() end
        timer = C_Timer.NewTimer(0.2, function() timer = nil; ns.Safe("quest search", Run, text) end)
    end)
    box:HookScript("OnEscapePressed", function() ns.HideSearch(true) end)
    box:HookScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return box
end

-- /ql search <text>: open the window and search right away
function ns.SearchFor(text)
    if not (ns.window and ns.window:IsShown()) then ns.ShowWindow() end
    if not box then return end
    box.quiet = true; box:SetText(text or ""); box.quiet = false
    if (text or "") == "" then ns.HideSearch(); box:SetFocus(); return end
    ns.ShowSearch()
    ns.Safe("quest search", Run, text)
end
