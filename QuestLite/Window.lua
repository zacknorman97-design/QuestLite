-- The QuestLite window: one home for everything, styled like Blizzard's own
-- tabbed windows (portrait frame, inset, tabs along the bottom).
--   Where to Level | Dungeon Prep | Party | Settings
-- Opens from the minimap button, /ql, and the tracker's right-click menu, and
-- remembers the last tab.

local ADDON, ns = ...
local WIDTH, HEIGHT = 720, 540
local TAB_ORDER = { "where", "dungeons", "rep", "class", "party", "settings" }
local window

local function DB() return QuestLiteDB end

---------------------------------------------------------------------------
-- Small widgets in Blizzard's look
---------------------------------------------------------------------------
local checkboxes, sliders = {}, {}

local function OptionByKey(key)
    for _, o in ipairs(ns.OPTIONS) do if o.key == key then return o end end
end
local function SliderByKey(key)
    for _, o in ipairs(ns.SLIDERS) do if o.key == key then return o end end
end

-- A checkbox row: box, label (full width) and an optional note under it.
-- Rows are placed by Layout() once their text is known, so a label or note
-- that wraps to two lines pushes the next row down instead of overlapping it.
local function Checkbox(parent, key, width)
    local opt = OptionByKey(key)
    if not opt then return end
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    cb.label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    cb.label:SetPoint("TOPLEFT", cb, "TOPRIGHT", 2, -6)
    cb.label:SetWidth(width - 34)
    cb.label:SetJustifyH("LEFT")
    cb.note = cb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    cb.note:SetPoint("TOPLEFT", cb.label, "BOTTOMLEFT", 0, -3)
    cb.note:SetWidth(width - 34)
    cb.note:SetJustifyH("LEFT")
    cb.note:SetTextColor(1, 0.6, 0.2)
    cb.opt = opt
    cb:SetScript("OnClick", function(self)
        ns.SetOption(self.opt.key, self:GetChecked() and true or false)
        if PlaySound and SOUNDKIT then PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF) end
    end)
    checkboxes[#checkboxes + 1] = cb
    return cb
end

local function RowHeight(cb)
    local h = 6 + (cb.label:GetStringHeight() or 14)
    local note = cb.note:GetText()
    if note and note ~= "" then h = h + 3 + (cb.note:GetStringHeight() or 12) end
    return math.max(28, h + 8)
end

local function Slider(parent, key, width)
    local opt = SliderByKey(key)
    if not opt then return end
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 44)
    holder.label = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    holder.label:SetPoint("TOPLEFT", 6, 0)
    holder.label:SetText(opt.label)
    holder.value = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    holder.value:SetPoint("TOPRIGHT", -10, 0)
    local s = CreateFrame("Slider", nil, holder, "UISliderTemplate")
    s:SetPoint("TOPLEFT", 6, -18)
    s:SetPoint("TOPRIGHT", -10, -18)
    s:SetHeight(17)
    s:SetMinMaxValues(opt.min, opt.max)
    s:SetValueStep(opt.step)
    s:SetObeyStepOnDrag(true)
    s.opt, s.holder = opt, holder
    s:SetScript("OnValueChanged", function(self, v, user)
        v = math.floor(v / self.opt.step + 0.5) * self.opt.step
        self.holder.value:SetText(v .. (self.opt.percent and "%" or ""))
        if user and DB() and DB()[self.opt.key] ~= v then ns.SetOption(self.opt.key, v) end
    end)
    sliders[#sliders + 1] = s
    return holder
end

-- Places headers, two columns of checkboxes, slider pairs and buttons top-down.
-- spec items: { header = fs, line = tex } | { left = {cb...}, right = {cb...} } |
--             { sliders = {holder...} } | { widget = frame, height = n }
local function Layout(content, spec, colW)
    local y = -6
    for _, item in ipairs(spec) do
        if item.header then
            item.header:ClearAllPoints()
            item.header:SetPoint("TOPLEFT", 12, y)
            item.line:ClearAllPoints()
            item.line:SetPoint("TOPLEFT", 8, y - 22)
            item.line:SetPoint("RIGHT", content, "RIGHT", -8, 0)
            y = y - 32
        elseif item.left or item.right then
            local ly, ry = y, y
            for _, cb in ipairs(item.left or {}) do
                cb:ClearAllPoints(); cb:SetPoint("TOPLEFT", 12, ly); ly = ly - RowHeight(cb)
            end
            for _, cb in ipairs(item.right or {}) do
                cb:ClearAllPoints(); cb:SetPoint("TOPLEFT", 24 + colW, ry); ry = ry - RowHeight(cb)
            end
            y = math.min(ly, ry) - 4
        elseif item.sliders then
            for i, h in ipairs(item.sliders) do
                local col = (i - 1) % 2
                h:ClearAllPoints()
                h:SetPoint("TOPLEFT", 12 + col * (colW + 12), y)
                if col == 1 or i == #item.sliders then y = y - 50 end
            end
        elseif item.widget then
            item.widget:ClearAllPoints()
            item.widget:SetPoint("TOPLEFT", 12, y - 4)
            y = y - (item.height or 30)
        end
        if item.gap then y = y - item.gap end
    end
    return y
end

local layouts = {} -- { content, spec, colW, after = fn(y) }

local function Header(parent, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    fs:SetText(text)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetAtlas("Options_HorizontalDivider", true)
    return { header = fs, line = line }
end

local function Column(parent, keys, width)
    local out = {}
    for _, key in ipairs(keys or {}) do
        local cb = Checkbox(parent, key, width)
        if cb then out[#out + 1] = cb end
    end
    return out
end

local function SyncControls()
    local db = DB()
    if not db then return end
    for _, cb in ipairs(checkboxes) do
        cb:SetChecked(db[cb.opt.key] and true or false)
        cb.label:SetText(cb.opt.label)
        local affected = cb.opt.ofa and ns.OneForAllLoaded and ns.OneForAllLoaded()
        cb.note:SetText(affected and "OneForAll is running: turned off once so markers don't double up." or "")
    end
    for _, s in ipairs(sliders) do
        local v = db[s.opt.key] or s.opt.default
        s:SetValue(v)
        s.holder.value:SetText(v .. (s.opt.percent and "%" or ""))
    end
    for _, l in ipairs(layouts) do
        local y = Layout(l.content, l.spec, l.colW)
        if l.after then l.after(y) end
    end
end

---------------------------------------------------------------------------
-- Settings tab: grouped by where things show up
---------------------------------------------------------------------------
local GROUPS = {
    { title = "Quest Tracker", left = { "tracker", "hideBlizzTracker", "autoCollapse", "hideDone" },
      right = { "tooHighLast", "itemButtons", "trackerLock" } },
    { title = "Tracker Appearance", sliders = { "trackerFontSize", "trackerZoneSize", "trackerWidth", "trackerMaxHeight", "trackerBgAlpha", "trackerZoneBack" } },
    { title = "World Map", left = { "pins", "areas", "questGivers", "dropPins", "turnInPins" },
      right = { "dungeon", "blizzMarkers", "townsfolk" }, sliders = { "pinSize" } },
    { title = "Minimap", left = { "minimap", "minimapArea", "giverMinimap" }, right = { "autoFocus", "button" } },
    { title = "Tooltips, Nameplates & Chat", left = { "tooltip", "chainInfo", "rewardInfo", "killXP" },
      right = { "questMobs", "chatLinks", "shareQuests" } },
    { title = "Automation & Sounds", left = { "autoAccept", "autoTurnIn" }, right = { "sound", "classAlert", "loginMessage" } },
}

local function BuildSettings(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints()
    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 4, -6)
    scroll:SetPoint("BOTTOMRIGHT", -28, 6)
    local content = CreateFrame("Frame", nil, scroll)
    local cw = WIDTH - 60
    content:SetWidth(cw)
    content:SetHeight(1200)
    scroll:SetScrollChild(content)

    local colW = math.floor((cw - 36) / 2)
    local spec = {}
    for _, g in ipairs(GROUPS) do
        spec[#spec + 1] = Header(content, g.title)
        if g.left or g.right then
            spec[#spec + 1] = { left = Column(content, g.left, colW), right = Column(content, g.right, colW) }
        end
        if g.sliders then
            local list = {}
            for _, key in ipairs(g.sliders) do
                local h = Slider(content, key, colW)
                if h then list[#list + 1] = h end
            end
            spec[#spec + 1] = { sliders = list }
        end
        spec[#spec].gap = 10
    end
    local reset = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    reset:SetSize(160, 24)
    reset:SetText("Reset to defaults")
    reset:SetScript("OnClick", function()
        StaticPopupDialogs.QUESTLITE_RESET = StaticPopupDialogs.QUESTLITE_RESET or {
            text = "Reset all QuestLite settings to their defaults?",
            button1 = YES or "Yes", button2 = NO or "No",
            OnAccept = function() SlashCmdList.QUESTLITE("defaults"); SyncControls() end,
            timeout = 0, whileDead = true, hideOnEscape = true,
        }
        StaticPopup_Show("QUESTLITE_RESET")
    end)
    spec[#spec + 1] = { widget = reset, height = 40 }
    layouts[#layouts + 1] = { content = content, spec = spec, colW = colW,
        after = function(y) content:SetHeight(-y + 20); ns.FitScrollBar(scroll, -y + 20) end }
    panel:SetScript("OnShow", SyncControls)
    return panel
end

---------------------------------------------------------------------------
-- Party tab: sync status, party options, tools
---------------------------------------------------------------------------
local function BuildParty(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints()
    local colW = math.floor((WIDTH - 60) / 2)

    -- status card
    local status = CreateFrame("Frame", nil, panel, "InsetFrameTemplate")
    status:SetPoint("TOPLEFT", 10, -10)
    status:SetPoint("TOPRIGHT", -10, -10)
    status:SetHeight(150)
    status.title = status:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    status.title:SetPoint("TOPLEFT", 12, -10)
    status.title:SetText("Party Sync")
    status.state = status:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    status.state:SetPoint("TOPLEFT", status.title, "BOTTOMLEFT", 0, -6)
    status.state:SetPoint("RIGHT", -12, 0)
    status.state:SetJustifyH("LEFT")
    status.members = status:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    status.members:SetPoint("TOPLEFT", status.state, "BOTTOMLEFT", 0, -8)
    status.members:SetPoint("RIGHT", -12, 0)
    status.members:SetJustifyH("LEFT")
    status.members:SetSpacing(3)
    status.hint = status:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    status.hint:SetPoint("BOTTOMLEFT", 12, 8)
    status.hint:SetPoint("RIGHT", -12, 0)
    status.hint:SetJustifyH("LEFT")
    status.hint:SetText("Party members' quests show on your map with their class icon, QuestLite or not. If they run QuestLite too, their pins show their progress.")
    panel.status = status

    local content = CreateFrame("Frame", nil, panel)
    content:SetPoint("TOPLEFT", status, "BOTTOMLEFT", -10, -8)
    content:SetPoint("BOTTOMRIGHT")
    local cw = WIDTH - 40
    local colW2 = math.floor((cw - 36) / 2)
    local spec = {}
    spec[#spec + 1] = Header(content, "Party Options")
    spec[#spec + 1] = { left = Column(content, { "partyQuests", "partyLootHint", "autoShare" }, colW2),
        right = Column(content, { "announceObjDone", "announceComplete", "announceProgress", "announceStarter" }, colW2), gap = 8 }
    spec[#spec + 1] = Header(content, "Tools")
    local tools = CreateFrame("Frame", nil, content)
    tools:SetSize(cw, 60)
    local function Tool(text, desc, x, fn)
        local b = CreateFrame("Button", nil, tools, "UIPanelButtonTemplate")
        b:SetSize(190, 24)
        b:SetPoint("TOPLEFT", x, 0)
        b:SetText(text)
        b:SetScript("OnClick", fn)
        local d = tools:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        d:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 2, -4)
        d:SetWidth(colW2 - 10)
        d:SetJustifyH("LEFT")
        d:SetTextColor(0.75, 0.75, 0.75)
        d:SetText(desc)
    end
    Tool("Copy bug report", "Debug info and any errors, ready to paste into a CurseForge comment.", 0,
        function() SlashCmdList.QUESTLITE("report") end)
    Tool("Missing quests", "Quests you've accepted that QuestLite doesn't know yet, with where you got them.", colW2 + 12,
        function() SlashCmdList.QUESTLITE("missing") end)
    spec[#spec + 1] = { widget = tools, height = 64 }
    layouts[#layouts + 1] = { content = content, spec = spec, colW = colW2 }

    local elapsed = 0
    panel:SetScript("OnUpdate", function(self, e)
        elapsed = elapsed - e
        if elapsed > 0 then return end
        elapsed = 2
        ns.Safe("party tab", function()
            local st = ns.PartyStatus and ns.PartyStatus()
            if not st then
                status.state:SetText("Party sync isn't available.")
                status.members:SetText("")
                return
            end
            local lines = {}
            if not st.enabled then
                status.state:SetText("|cffff6060Off.|r Turn on \"Party members' quests on map\" below.")
            elseif not st.inParty then
                status.state:SetText("Not in a party.")
            else
                status.state:SetText(("In a party. You're sharing |cffffd100%d|r quests%s."):format(st.sent,
                    st.sentAgo and (", last sent " .. st.sentAgo .. "s ago") or "")
                    .. (st.throttled > 0 and ("  |cffffcc00Slowed by the game " .. st.throttled .. "x, all retried.|r") or "")
                    .. (st.failed and ("  |cffff4444%d message%s didn't send|r"):format(st.failed, st.failed == 1 and "" or "s") or ""))
                for _, m in ipairs(st.members) do
                    if m.unsynced then
                        lines[#lines + 1] = ("%s  |cffffffff%d quests|r  |cff999999no QuestLite: locations only%s|r"):format(m.colored, m.count,
                            m.seenAgo and (", seen " .. m.seenAgo .. " (same zone needed to update)") or ", no progress")
                    else
                        lines[#lines + 1] = ("%s  |cffffffff%d quests|r  |cff999999QuestLite, updated %ds ago|r"):format(m.colored, m.count, m.ago)
                    end
                end
                if #lines == 0 then lines[1] = "|cff999999No party members' quests found yet.|r" end
            end
            status.members:SetText(table.concat(lines, "\n"))
            -- grow the card to fit its text, so nothing runs into the hint
            local h = 10 + (status.title:GetStringHeight() or 20) + 6 + (status.state:GetStringHeight() or 14)
                + 8 + (status.members:GetStringHeight() or 0) + 10 + (status.hint:GetStringHeight() or 12) + 10
            status:SetHeight(math.max(120, math.floor(h + 0.5)))
        end)
    end)
    panel:SetScript("OnShow", function() elapsed = 0; SyncControls() end)
    return panel
end

ns.TabPanels = ns.TabPanels or {}
ns.TabPanels.party = { title = "Party", Build = BuildParty }
ns.TabPanels.settings = { title = "Settings", Build = BuildSettings }

---------------------------------------------------------------------------
-- Window and tabs
---------------------------------------------------------------------------
local function SelectTab(key)
    if not window then return end
    if ns.HideWhatsNew then ns.HideWhatsNew() end
    if ns.HideSearch then ns.HideSearch(true) end
    for i, k in ipairs(TAB_ORDER) do
        local tab = window.Tabs[i]
        local info = ns.TabPanels[k]
        if k == key then
            if not window.panels[k] then window.panels[k] = info.Build(window.Inset) end
            window.panels[k]:Show()
            if info.Refresh then info.Refresh() end
            if PanelTemplates_SetTab then PanelTemplates_SetTab(window, i) end
        elseif window.panels[k] then
            window.panels[k]:Hide()
        end
        if not PanelTemplates_SetTab and tab then
            -- fallback: show the active look by hand
            for _, t in ipairs({ "LeftActive", "RightActive", "MiddleActive" }) do if type(tab[t]) == "table" then tab[t]:SetShown(k == key) end end
            for _, t in ipairs({ "Left", "Right", "Middle" }) do if type(tab[t]) == "table" then tab[t]:SetShown(k ~= key) end end
        end
    end
    window.current = key
    if DB() then DB().lastTab = key end
end

local function Build()
    window = CreateFrame("Frame", "QuestLiteWindow", UIParent, "PortraitFrameTemplate")
    ns.window = window
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER")
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:SetClampedToScreen(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:Hide()
    tinsert(UISpecialFrames, "QuestLiteWindow") -- Escape closes it

    if window.SetTitle then window:SetTitle("QuestLite") end
    if window.SetPortraitToAsset then
        window:SetPortraitToAsset("Interface\\Icons\\INV_Misc_Book_09")
    elseif window.PortraitContainer and window.PortraitContainer.portrait then
        window.PortraitContainer.portrait:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
    end

    -- Resizable: drag the grip in the bottom-right corner; the size is remembered.
    window:SetResizable(true)
    if window.SetResizeBounds then window:SetResizeBounds(WIDTH, HEIGHT, 1400, 1000)
    elseif window.SetMinResize then window:SetMinResize(WIDTH, HEIGHT); window:SetMaxResize(1400, 1000) end
    local saved = DB() and DB().windowSize
    if saved and saved[1] and saved[2] then window:SetSize(math.max(WIDTH, saved[1]), math.max(HEIGHT, saved[2])) end
    local grip = CreateFrame("Button", nil, window)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -4, 4)
    grip:SetFrameLevel(window:GetFrameLevel() + 20)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() window:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        window:StopMovingOrSizing()
        if DB() then DB().windowSize = { math.floor(window:GetWidth() + 0.5), math.floor(window:GetHeight() + 0.5) } end
    end)
    -- Re-lay out the open tab while resizing (a few times a second, not every frame).
    local pending = false
    window:SetScript("OnSizeChanged", function()
        if pending then return end
        pending = true
        C_Timer.After(0.1, function()
            pending = false
            local info = window.current and ns.TabPanels[window.current]
            if info and info.Refresh then info.Refresh() end
        end)
    end)

    window.Inset = CreateFrame("Frame", nil, window, "InsetFrameTemplate")
    window.Inset:SetPoint("TOPLEFT", 8, -60)
    window.Inset:SetPoint("BOTTOMRIGHT", -6, 8)

    window.version = window:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    window.version:SetPoint("TOPRIGHT", -12, -36)
    local version = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(ADDON, "Version")
    window.version:SetText(version and ("v" .. version) or "")
    local news = CreateFrame("Button", nil, window)
    news:SetSize(80, 14)
    news:SetPoint("RIGHT", window.version, "LEFT", -10, 0)
    news.text = news:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    news.text:SetPoint("RIGHT")
    news.text:SetText("What's new")
    news:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
    news:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 0.82, 0) end)
    news:SetScript("OnClick", function() if ns.ShowWhatsNew then ns.ShowWhatsNew() end end)
    if ns.BuildSearchBox then ns.BuildSearchBox(window, news.text) end

    window.Tabs = {}
    window.panels = {}
    for i, key in ipairs(TAB_ORDER) do
        local tab = CreateFrame("Button", "QuestLiteWindowTab" .. i, window, "PanelTabButtonTemplate")
        tab:SetID(i)
        tab:SetText(ns.TabPanels[key].title)
        if PanelTemplates_TabResize then PanelTemplates_TabResize(tab, 0) end
        if i == 1 then tab:SetPoint("TOPLEFT", window, "BOTTOMLEFT", 12, 2)
        else tab:SetPoint("TOPLEFT", window.Tabs[i - 1], "TOPRIGHT", 3, 0) end
        tab:SetScript("OnClick", function()
            if PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB) end
            SelectTab(key)
        end)
        window.Tabs[i] = tab
    end
    if PanelTemplates_SetNumTabs then PanelTemplates_SetNumTabs(window, #TAB_ORDER) end

    window:SetScript("OnShow", function() if PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.IG_SPELLBOOK_OPEN) end end)
    window:SetScript("OnHide", function() if PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.IG_SPELLBOOK_CLOSE) end end)
end

-- key: "where", "dungeons", "rep", "class", "party", "settings"; nil = last tab used
function ns.ShowWindow(key)
    if not window then Build() end
    key = key or (DB() and DB().lastTab) or "where"
    if not ns.TabPanels[key] then key = "where" end
    if window:IsShown() and window.current == key then window:Hide(); return end
    window:Show()
    SelectTab(key)
    if ns.MaybeShowWhatsNew then ns.Safe("whats new", ns.MaybeShowWhatsNew) end
end

function ns.OpenSettings() ns.ShowWindow("settings") end

-- Build the window and every tab quietly a few seconds after login, so the
-- first open is instant instead of building 40+ controls on the spot.
local pre = CreateFrame("Frame")
pre:RegisterEvent("PLAYER_LOGIN")
pre:SetScript("OnEvent", function()
    C_Timer.After(4, function()
        if InCombatLockdown() then return end
        ns.Safe("prebuild window", function()
            if not window then Build() end
            for _, key in ipairs(TAB_ORDER) do
                if not window.panels[key] then
                    window.panels[key] = ns.TabPanels[key].Build(window.Inset)
                    window.panels[key]:Hide()
                end
            end
            SyncControls()
        end)
    end)
end)

-- Keep the open tab current.
local ev = CreateFrame("Frame")
for _, e in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "PLAYER_LEVEL_UP", "ZONE_CHANGED_NEW_AREA" }) do ev:RegisterEvent(e) end
ev:SetScript("OnEvent", function()
    if not (window and window:IsShown()) then return end
    C_Timer.After(0.5, function()
        local info = window.current and ns.TabPanels[window.current]
        if info and info.Refresh then info.Refresh() end
    end)
end)
