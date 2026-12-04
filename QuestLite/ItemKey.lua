-- Quest item keybind: one key (Key Bindings > AddOns > QuestLite) that uses
-- the item of your focused quest, or else the nearest quest that has one.
-- Using items needs a secure button, and secure buttons can't be changed in
-- combat, so the item is picked out of combat (every second) and stays put
-- while you fight.

local ADDON, ns = ...

BINDING_HEADER_QUESTLITE = "QuestLite"
_G["BINDING_NAME_CLICK QuestLiteQuestItemKey:LeftButton"] = "Use nearest quest item"

local button = CreateFrame("Button", "QuestLiteQuestItemKey", UIParent, "SecureActionButtonTemplate")
button:SetSize(1, 1)
button:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", -10, -10) -- off screen; only the keybind clicks it
button:RegisterForClicks("AnyUp", "AnyDown")
button:SetAttribute("type", "item")

local function IsSecret(v) return ns.IsSecret and ns.IsSecret(v) end

local function ItemFor(questID)
    local index = C_QuestLog.GetLogIndexForQuestID(questID)
    if not (index and GetQuestLogSpecialItemInfo) then return end
    local link = GetQuestLogSpecialItemInfo(index)
    if type(link) ~= "string" or IsSecret(link) then return end
    local id = link:match("item:(%d+)")
    return id and ("item:" .. id), link
end

local function Distance(questID)
    if C_QuestLog.GetDistanceSqToQuest then
        local ok, d = pcall(C_QuestLog.GetDistanceSqToQuest, questID)
        if ok and type(d) == "number" and not IsSecret(d) then return d end
    end
    return math.huge
end

local current
local function Pick()
    if InCombatLockdown() then return end
    local item, link, best
    -- Your focused (super-tracked) quest wins if it has an item.
    local focus = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID()
    if focus and focus ~= 0 and not IsSecret(focus) then item, link = ItemFor(focus) end
    if not item then
        for _, q in ipairs(ns.quests or {}) do
            if not q.complete then
                local i, l = ItemFor(q.questID)
                if i then
                    local d = Distance(q.questID)
                    if not best or d < best then best, item, link = d, i, l end
                end
            end
        end
    end
    if item ~= current then
        current = item
        button:SetAttribute("item", item)
        ns.questItemKeyLink = link
    end
end

local elapsedSince = 0
button:SetScript("OnUpdate", function(_, elapsed)
    elapsedSince = elapsedSince + elapsed
    if elapsedSince < 1 then return end
    elapsedSince = 0
    ns.Safe("quest item key", Pick)
end)
