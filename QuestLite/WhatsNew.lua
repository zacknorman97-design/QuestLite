-- What's New: a page over the QuestLite window listing what changed, newest
-- first. Opens by itself the first time you open the window after an update,
-- from the "What's new" button by the version number, or with /ql new.
-- Keep each entry short: what it is and where to find it.

local ADDON, ns = ...

-- Newest first. version = nil means "this version" (from the .toc).
-- since: the last version players had. { heading = "..." } starts a group.
ns.CHANGES = {
    { version = nil, since = "1.6.5", items = {
        { heading = "The QuestLite window" },
        { "A window of its own", "Open it with /ql, the minimap button or the tracker's right-click menu. Six tabs, resizable, and it remembers the last tab you used." },
        { "Where to Level", "Zones ranked by how many quests you can pick up now, with their quest chains and which lead to dungeons or attunements. Click a zone for its quests, or its map icon to open it on the map." },
        { "Quests near me", "A button in Where to Level lists what you can pick up within 500 yards, nearest first." },
        { "Dungeon Prep", "The quests to grab before each dungeon, grouped by chain, with who gives them and a Show on map button that pins the giver." },
        { "Reputation", "Factions sorted by how much you can earn right now, your standing with a goal (\"enough for Honored\"), and repeatable turn-ins with what's in your bags." },
        { "Class Quests", "What to do next for your class, quests grouped by level with what they unlock, and a chat alert when you level into a new one." },
        { "Party and Settings", "Party sync status and options, and every setting grouped by where it shows up, with Reset to defaults." },
        { "Quest details", "Click any quest for its objectives, where to get it, its whole chain and its rewards. Hover a reward for the item, Shift-click to link, Ctrl-click to preview." },

        { heading = "Questing" },
        { "D and + tags", "[43D] means you go inside the dungeon; [40+] means group content: elite mobs, or right outside a dungeon." },
        { "Kill XP", "Mob tooltips show what a kill is worth and how many kills to your next level." },
        { "Quest chains and rewards in tooltips", "\"Part 2 of 7, next: ...\" and the XP and money a quest gives. Clicking a quest link in chat shows its item rewards as icons." },
        { "Fills its own gaps", "Quests QuestLite doesn't know are learned when you accept them and shared with other QuestLite users, so Forever's new quests show up as people play." },
        { "Tracker", "Timed quests count down, other zones can collapse by themselves, and a key binding uses your nearest quest item." },

        { heading = "Playing in a group" },
        { "Party pins for everyone", "Party members' quests show on your map even without QuestLite (seen while you're in the same zone, then remembered). QuestLite users also share their progress, shown right on the pin." },
        { "Party mobs", "Mobs your party needs get a blue skull or bag on their nameplate, and their tooltip says who needs them." },
        { "Sturdier sync", "Party sync sends only progress numbers, paced so the game doesn't cut it off. Item tooltips say which party member still needs an item." },

        { heading = "Odds and ends" },
        { "OpenMap", "In its stitched view, quest areas show for the zones around the one you're looking at too." },
        { "Commands", "/ql opens the window, /ql new shows this page, /ql missing and /ql report copy info for bug reports, /ql learned shows learned quests." },

        { heading = "New in 2.0.4" },
        { "170 quests back", "Test of Faith, The Defias Brotherhood, most escort quests and more were missing and now show." },
        { "New dungeons", "The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold and The Shaper's Terrace in Dungeon Prep." },
        { "Chains fixed", "Quest chains hold together again, and side quests a chain opens sit on that chain's card." },
        { "Clearer Dungeon Prep", "One row per dungeon quest, with how far along its chain you are and what to do next." },

        { heading = "New in 2.0.3" },
        { "Writs on the map", "Craftsman's Writs show a grey \"?\" where to hand them in, even before they're done." },
        { "Minimap quest giver tooltips", "Hover a quest giver on the minimap to see the quests it has for you." },
        { "Smoother in fights", "Less work and less memory churn while quest objectives update." },

        { heading = "New in 2.0.2" },
        { "Craftsman's Writ turn-ins", "Writs show where to hand them in, along with about 400 Forever quests that were missing." },
        { "Dungeon level ranges", "Each dungeon in Dungeon Prep shows its level range, like \"Level 24-32\"." },

        { heading = "New in 2.0.1" },
        { "Mobs that drop quest starters", "Their tooltip says what they drop and which quest it starts, while you can still take it." },
        { "Quest starters on the map", "A \"!\" with a small bag where a quest-starting item drops, with who drops it." },
        { "Quest starters announced", "Loot an item that starts a quest and your party hears about it." },
        { "Quest givers on the minimap", "\"!\" on the minimap for the zone you're in, with Shift for objectives. (OneForAll users keep OneForAll's.)" },
        { "No more doubled quest lines", "NPC tooltips list each quest once, even with OneForAll listing it too." },
        { "Quest search", "A search box at the top of the window: quest names, quest givers, and objective text if you tick it. Or /ql search <name>." },
        { "Easier Dungeon Prep", "Quests grouped into Before you go, Pick up inside, In your log and Not yet, with what to do on each line." },
        { "Where to go, on every quest", "Chain start, start and turn-in rows on the quest page, each with its own map button." },
    } },
}

local page, hiddenPanel

local function Build(window)
    page = CreateFrame("Frame", nil, window.Inset)
    page:SetAllPoints()
    page:SetFrameLevel(window.Inset:GetFrameLevel() + 20)
    page:EnableMouse(true) -- covers the tab underneath
    page.bg = page:CreateTexture(nil, "BACKGROUND")
    page.bg:SetAllPoints()
    page.bg:SetColorTexture(0.06, 0.06, 0.06, 0.97)

    page.title = page:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    page.title:SetPoint("TOPLEFT", 20, -16)
    page.sub = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    page.sub:SetPoint("TOPLEFT", page.title, "BOTTOMLEFT", 0, -4)
    page.sub:SetTextColor(0.7, 0.7, 0.7)
    page.sub:SetText("")
    local line = page:CreateTexture(nil, "ARTWORK")
    line:SetAtlas("Options_HorizontalDivider", true)
    line:SetPoint("TOPLEFT", 12, -62)
    line:SetPoint("TOPRIGHT", -12, -62)

    local close = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    close:SetSize(110, 24)
    close:SetPoint("BOTTOMRIGHT", -14, 12)
    close:SetText("Got it")
    close:SetScript("OnClick", function()
        page:Hide()
        if hiddenPanel then hiddenPanel:Show(); hiddenPanel = nil end
    end)

    local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -70)
    scroll:SetPoint("BOTTOMRIGHT", -36, 44)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(400, 400)
    scroll:SetScrollChild(body)
    page.scroll, page.body = scroll, body
    page.lines = {}
    page:Hide()
end

local function Fill()
    local version = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(ADDON, "Version") or ""
    page.title:SetText("What's new in QuestLite " .. version)
    local width = (page.scroll:GetWidth() or 0)
    if width < 100 then width = 600 end
    page.body:SetWidth(width)
    for _, fs in ipairs(page.lines) do fs:Hide() end
    local y, n = -4, 0
    local function Line(font, text, r, g, b, indent, gap)
        n = n + 1
        local fs = page.lines[n]
        if not fs then fs = page.body:CreateFontString(nil, "OVERLAY"); page.lines[n] = fs end
        fs:SetFontObject(font)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", indent, y)
        fs:SetWidth(width - indent - 8)
        fs:SetJustifyH("LEFT")
        fs:SetText(text)
        fs:SetTextColor(r, g, b)
        fs:Show()
        y = y - (fs:GetStringHeight() or 14) - (gap or 4)
    end
    local first = ns.CHANGES[1]
    page.sub:SetText(first and first.since and ("Everything new since " .. first.since .. ".") or "")
    for i, entry in ipairs(ns.CHANGES) do
        if i > 1 then Line(GameFontNormalLarge, "Version " .. (entry.version or version), 1, 0.82, 0, 0, 8) end
        for k, item in ipairs(entry.items) do
            if item.heading then
                if k > 1 then y = y - 8 end
                Line(GameFontNormalLarge, item.heading, 0.55, 0.78, 1, 0, 8)
            else
                Line(GameFontNormal, "|TInterface\\GossipFrame\\AvailableQuestIcon:14|t " .. item[1], 1, 0.82, 0, 0, 2)
                Line(GameFontHighlight, item[2], 0.9, 0.9, 0.9, 20, 12)
            end
        end
    end
    page.body:SetHeight(-y + 10)
    if ns.FitScrollBar then ns.FitScrollBar(page.scroll, -y + 10) end
end

-- Show the page (opening the window first if needed).
function ns.ShowWhatsNew()
    if not (ns.window and ns.window:IsShown()) then ns.ShowWindow() end
    local window = ns.window
    if not window then return end
    if ns.HideSearch then ns.HideSearch(true) end
    if not page then Build(window) end
    Fill()
    -- the tab underneath would show through: hide it while the page is up
    local current = window.current and window.panels and window.panels[window.current]
    if current and current ~= hiddenPanel then
        if hiddenPanel then hiddenPanel:Show() end
        hiddenPanel = current
        current:Hide()
    end
    page:Show()
    if ns.db then ns.db.seenWhatsNew = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(ADDON, "Version") end
end

-- The first time the window opens after an update, show it once.
function ns.MaybeShowWhatsNew()
    local version = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(ADDON, "Version")
    if not (ns.db and version) then return end
    if ns.db.seenWhatsNew ~= version then ns.ShowWhatsNew() end
end

-- Switching tabs closes it.
function ns.HideWhatsNew()
    if page then page:Hide(); hiddenPanel = nil end
end
