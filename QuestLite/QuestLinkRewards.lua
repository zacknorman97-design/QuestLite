-- Rewards under clicked quest links: when you click a quest link in chat, the
-- quest tooltip that stays on screen gets a small strip of reward icons under
-- it. Hover one for the full item, Shift-click to link it, Ctrl-click to
-- preview. (Hover tooltips elsewhere are left alone.)

local ADDON, ns = ...
local MAX = 6
local strip

local function Build()
    strip = CreateFrame("Frame", nil, ItemRefTooltip, "BackdropTemplate")
    strip:SetHeight(46)
    strip:SetPoint("TOPLEFT", ItemRefTooltip, "BOTTOMLEFT", 0, 2)
    strip:SetPoint("TOPRIGHT", ItemRefTooltip, "BOTTOMRIGHT", 0, 2)
    if strip.SetBackdrop then
        strip:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        strip:SetBackdropColor(0.05, 0.05, 0.05, 0.92)
        strip:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
    end
    strip.label = strip:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    strip.label:SetPoint("TOPLEFT", 9, -7)
    strip.label:SetText("Rewards")
    strip.buttons = {}
    for i = 1, MAX do
        local b = ns.RewardButton(strip, 22)
        b.tipBeside = ItemRefTooltip
        b:SetPoint("TOPLEFT", 9 + (i - 1) * 26, -19)
        b:Hide()
        strip.buttons[i] = b
    end
    strip:Hide()
end

local function Update(link)
    if not (ns.db and ns.db.tooltip) or type(link) ~= "string" or (ns.IsSecret and ns.IsSecret(link)) then
        if strip then strip:Hide() end
        return
    end
    local id = tonumber(link:match("quest:(%d+)"))
    local rewards = id and ns.QuestRewards and ns.QuestRewards(id)
    if not (rewards and #rewards > 0) then
        if strip then strip:Hide() end
        return
    end
    if not strip then Build() end
    for i, b in ipairs(strip.buttons) do
        local item = rewards[i]
        if item then b:SetItem(item.id, item.name) else b:Hide() end
    end
    strip.label:SetText(#rewards > MAX and ("Rewards (+%d more)"):format(#rewards - MAX) or "Rewards")
    strip:Show()
end

if ItemRefTooltip then
    for _, method in ipairs({ "SetHyperlink", "ItemRefSetHyperlink" }) do
        if ItemRefTooltip[method] then
            hooksecurefunc(ItemRefTooltip, method, function(_, link) ns.Safe("quest link rewards", Update, link) end)
        end
    end
    ItemRefTooltip:HookScript("OnHide", function() if strip then strip:Hide() end end)
end
