-- Announce quest progress to party chat (all off by default).
--   announceProgress  every objective step   "QuestLite: Kobold Vermin slain: 4/10 (Kobold Camp)"
--   announceObjDone   finished objectives    "QuestLite: Kobold Vermin slain: 10/10 (Kobold Camp) - done"
--   announceComplete  whole quest finished   "QuestLite: [5] Kobold Camp - complete!"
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
                            Say(o.text .. " (" .. q.title .. ") - done")
                        elseif db.announceProgress then
                            Say(o.text .. " (" .. q.title .. ")")
                        end
                    end
                end
                if q.complete and not before.complete and db.announceComplete then
                    Say(q.tag .. q.title .. " - complete!")
                end
            end
        end
    end
    last = now
    primed = true
end

ns.onRebuild[#ns.onRebuild + 1] = Check
