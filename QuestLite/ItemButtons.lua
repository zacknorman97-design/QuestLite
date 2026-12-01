-- Quest item buttons beside the tracker (click to use the quest's item).
--
-- Addons can't call UseQuestLogSpecialItem (it's protected), so these are
-- secure action buttons (type "item"). The game forbids moving, showing,
-- hiding or changing secure buttons in combat, so:
--   * they are parented to UIParent, never to the tracker (a tracker that
--     owns secure children would itself become locked in combat), and
--   * they are only laid out out of combat. While any are shown, the tracker
--     holds its layout during combat and catches up when combat ends.
-- Modelled on Blizzard's QuestObjectiveItemButtonMixin (Forever UI source).

local ADDON, ns = ...
local SIZE, GAP = 24, 4
local buttons, active = {}, 0
local pending -- layout asked for during combat

local function InsertLink(link)
    if ChatFrameUtil and ChatFrameUtil.InsertLink then return ChatFrameUtil.InsertLink(link) end
    if ChatEdit_InsertLink then return ChatEdit_InsertLink(link) end
end

local function UpdateCooldown(b)
    if not (b.questLogIndex and GetQuestLogSpecialItemCooldown) then return end
    local start, duration, enable = GetQuestLogSpecialItemCooldown(b.questLogIndex)
    if start and CooldownFrame_Set then
        CooldownFrame_Set(b.cooldown, start, duration, enable)
        local dim = duration and duration > 0 and enable == 0
        b.icon:SetVertexColor(dim and 0.4 or 1, dim and 0.4 or 1, dim and 0.4 or 1)
    end
end

local function OnUpdate(b, elapsed)
    b.rangeTimer = (b.rangeTimer or 0) - elapsed
    if b.rangeTimer > 0 then return end
    b.rangeTimer = 0.2
    local valid = IsQuestLogSpecialItemInRange and b.questLogIndex
        and IsQuestLogSpecialItemInRange(b.questLogIndex)
    if valid == 0 then
        b.range:Show(); b.range:SetVertexColor(1, 0.1, 0.1)
    elseif valid == 1 then
        b.range:Show(); b.range:SetVertexColor(0.6, 0.6, 0.6)
    else
        b.range:Hide()
    end
end

local function Create(i)
    local b = CreateFrame("Button", "QuestLiteItemButton" .. i, UIParent, "SecureActionButtonTemplate")
    b:SetSize(SIZE, SIZE)
    b:SetFrameStrata("MEDIUM")
    -- Both up and down: the game only fires a secure button on the press
    -- direction set by "ActionButtonUseKeyDown" (on by default), so a button
    -- registered for "up" alone never does anything.
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "item")
    b:SetAttribute("shift-type1", "") -- Shift-click links the item instead of using it

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints()

    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -1, 1)
    b.range = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
    b.range:SetPoint("TOPRIGHT", -1, -1)
    b.range:SetText(RANGE_INDICATOR or "*")
    b.range:Hide()

    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        if self.questLogIndex and GameTooltip.SetQuestLogSpecialItem then
            GameTooltip:SetQuestLogSpecialItem(self.questLogIndex)
        elseif self.link then
            GameTooltip:SetHyperlink(self.link)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:HookScript("OnClick", function(self, _, down)
        if not down and IsShiftKeyDown() and self.link then InsertLink(self.link) end
    end)
    b:SetScript("OnUpdate", OnUpdate)
    b:Hide()
    return b
end

-- list: { { q = quest, row = trackerRow }, ... } for the quest rows on screen
function ns.LayoutItemButtons(list, tracker)
    if InCombatLockdown() then pending = { list, tracker }; return end
    pending = nil
    local n = 0
    if ns.db and ns.db.itemButtons and tracker and tracker:IsShown() and GetQuestLogSpecialItemInfo then
        -- Left of the tracker, or right if the tracker hugs the left screen edge.
        local left, right = tracker:GetLeft(), tracker:GetRight()
        local onLeft = left and left > SIZE + GAP * 2
        for _, e in ipairs(list) do
            local index = C_QuestLog.GetLogIndexForQuestID(e.q.questID)
            local link, item, charges, showWhenComplete
            if index then link, item, charges, showWhenComplete = GetQuestLogSpecialItemInfo(index) end
            local top = e.row:GetTop()
            if link and top and (not e.q.complete or showWhenComplete) then
                n = n + 1
                local b = buttons[n] or Create(n)
                buttons[n] = b
                b.questLogIndex, b.link = index, link
                -- "item:12345" is the form the secure "use item" action reliably understands
                local itemID = link:match("item:(%d+)")
                b:SetAttribute("item", itemID and ("item:" .. itemID) or link)
                b.icon:SetTexture(item)
                b.count:SetText((charges and charges > 1) and charges or "")
                b:ClearAllPoints()
                if onLeft then
                    b:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", left - GAP, top + 2)
                else
                    b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (right or 0) + GAP, top + 2)
                end
                b:Show()
                UpdateCooldown(b)
            end
        end
    end
    for i = n + 1, #buttons do buttons[i]:Hide() end
    active = n
end

function ns.ItemButtonsActive() return active > 0 end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("BAG_UPDATE_COOLDOWN")
f:SetScript("OnEvent", function(_, event)
    if event == "BAG_UPDATE_COOLDOWN" then
        for i = 1, active do UpdateCooldown(buttons[i]) end
    elseif pending then
        ns.Safe("item buttons", ns.LayoutItemButtons, pending[1], pending[2])
    end
end)
