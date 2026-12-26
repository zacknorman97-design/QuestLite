-- Announce quest progress to party chat (all off by default).
--   announceProgress  every objective step   "QuestLite: Kobold Vermin slain: 4/10 (Kobold Camp)"
--   announceObjDone   finished objectives    "QuestLite: Kobold Vermin slain: 10/10 (Kobold Camp) - done"
--   announceComplete  whole quest finished   "QuestLite: [Kobold Camp] - complete!"
--   announceStarter   looted a quest starter "QuestLite: looted [Sharptalon's Claw], it starts [Sharptalon's Claw]"
-- Quest names in these lines are clickable quest links.
-- Party only (never raid/instance chat), and messages are spaced out so a
-- burst of kills can't trip the chat throttle.

local ADDON, ns = ...
local PREFIX = "QuestLite: "
local GAP = 0.4 -- seconds between chat lines

local last = {}     -- questID -> { complete = bool, [objIndex] = numFulfilled }
local primed = false
local queue, sending = {}, false

local function Send()
    local msg = table.remove(queue, 1)
    if not msg then sending = false; return end
    if IsInGroup(LE_PARTY_CATEGORY_HOME) and not IsInRaid(LE_PARTY_CATEGORY_HOME) then
        local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
        pcall(send, msg, "PARTY")
    end
    C_Timer.After(GAP, Send)
end

local function Say(msg)
    if #queue >= 10 then return end -- never flood
    queue[#queue + 1] = PREFIX .. msg
    if not sending then
        sending = true
        Send()
    end
end

-- A clickable quest link for chat: the game's own link (quests in your log,
-- or ones whose data the game has loaded). A link built by hand gets stripped
-- by the server (it came through as plain text), so without the game's link
-- the name goes in brackets as plain text.
local function GameLink(questID)
    if not GetQuestLink then return end
    local ok, link = pcall(GetQuestLink, questID)
    if ok and type(link) == "string" and not (ns.IsSecret and ns.IsSecret(link)) and link:find("|Hquest:", 1, true) then
        return link
    end
end
local function QuestLink(questID, title)
    return GameLink(questID) or ("[" .. tostring(title or "?") .. "]")
end

-- For a quest not in your log: ask the game to load it, then send once the
-- link exists (or after 2 seconds with the plain name).
local function SayWithQuestLink(questID, title, build)
    if GameLink(questID) then Say(build(GameLink(questID))); return end
    if C_QuestLog.RequestLoadQuestByID then pcall(C_QuestLog.RequestLoadQuestByID, questID) end
    local tries = 0
    local function Try()
        tries = tries + 1
        local link = GameLink(questID)
        if link or tries >= 8 then
            Say(build(link or ("[" .. tostring(title or "?") .. "]")))
        else
            C_Timer.After(0.25, Try)
        end
    end
    C_Timer.After(0.25, Try)
end
ns.QuestChatLink = QuestLink

local function Snapshot()
    local snap = {}
    for _, q in ipairs(ns.quests) do
        local s = { complete = q.complete }
        for i, o in ipairs(q.objectives) do s[i] = o.numFulfilled or (o.finished and 1 or 0) end
        snap[q.questID] = s
    end
    return snap
end

local function Check()
    local db = ns.db
    if not db then return end
    local now = Snapshot()
    local wanted = db.announceProgress or db.announceObjDone or db.announceComplete
    if primed and wanted and IsInGroup(LE_PARTY_CATEGORY_HOME) then
        for _, q in ipairs(ns.quests) do
            local before = last[q.questID]
            if before then -- skip quests we just picked up
                -- Finishing the last objective finishes the quest: say only "complete!"
                -- (when that's on) instead of both lines.
                local allDone = #q.objectives > 0
                for _, o in ipairs(q.objectives) do if not o.finished then allDone = false break end end
                local quiet = db.announceComplete and (allDone or q.complete)
                for i, o in ipairs(q.objectives) do
                    local was, is = before[i] or 0, now[q.questID][i] or 0
                    if is > was and o.text and not quiet then
                        if o.finished and (db.announceObjDone or db.announceProgress) then
                            Say(o.text .. " (" .. QuestLink(q.questID, q.title) .. ") - done")
                        elseif db.announceProgress then
                            Say(o.text .. " (" .. QuestLink(q.questID, q.title) .. ")")
                        end
                    end
                end
                if q.complete and not before.complete and db.announceComplete then
                    Say(QuestLink(q.questID, q.title) .. " - complete!")
                end
            end
        end
    end
    last = now
    primed = true
end

ns.onRebuild[#ns.onRebuild + 1] = Check

-- Auto-share: share a quest with the party when you accept it (optional).
local share = CreateFrame("Frame")
share:RegisterEvent("QUEST_ACCEPTED")
share:SetScript("OnEvent", function(_, _, questID)
    local db = ns.db
    if not (db and db.autoShare and questID) then return end
    if not (IsInGroup(LE_PARTY_CATEGORY_HOME) and not IsInRaid(LE_PARTY_CATEGORY_HOME)) then return end
    C_Timer.After(0.5, function()
        ns.Safe("auto-share", function()
            if C_QuestLog.IsPushableQuest and not C_QuestLog.IsPushableQuest(questID) then return end
            if C_QuestLog.SetSelectedQuest then C_QuestLog.SetSelectedQuest(questID) end
            if QuestLogPushQuest then QuestLogPushQuest() end
        end)
    end)
end)

---------------------------------------------------------------------------
-- Quest starters: tell the party when you loot an item that starts a quest
-- (counted in your bags, so it works however the item arrives).
---------------------------------------------------------------------------
local starterOf -- itemID -> questID
local counts = {}
local function Starters()
    if starterOf then return starterOf end
    if not QuestLiteDropQuests then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if load then pcall(load, "QuestLite_Text") end
    end
    if not QuestLiteDropQuests then return nil end
    starterOf = {}
    for qid, q in pairs(QuestLiteDropQuests) do starterOf[q[4]] = qid end
    return starterOf
end

local function Count(itemID)
    local n = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(itemID) or 0
    if ns.IsSecret and ns.IsSecret(n) then return nil end
    return n
end

local function CheckStarters(silent)
    local map = Starters()
    if not map then return end
    for itemID, qid in pairs(map) do
        local n = Count(itemID)
        if n then
            local before = counts[itemID]
            counts[itemID] = n
            if not silent and before and n > before and ns.db and ns.db.announceStarter
                and not (C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(qid)) then
                local q = QuestLiteDropQuests[qid]
                local link = C_Item and C_Item.GetItemInfo and select(2, C_Item.GetItemInfo(itemID))
                local itemText = link or ("[" .. q[1] .. "]")
                SayWithQuestLink(qid, q[1], function(questLink)
                    return ("looted %s, it starts %s"):format(itemText, questLink)
                end)
            end
        end
    end
end

local starters = CreateFrame("Frame")
starters:RegisterEvent("PLAYER_ENTERING_WORLD")
starters:RegisterEvent("BAG_UPDATE_DELAYED")
starters:SetScript("OnEvent", function(_, event)
    ns.Safe("quest starters", CheckStarters, event == "PLAYER_ENTERING_WORLD")
end)
