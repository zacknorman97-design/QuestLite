-- Shared quest list for the QuestLite window (Dungeon Prep and zone pages):
--   list view   quest chains as compact cards (header + next step, click the
--               header to see every part), single quests below; reward icons
--               you can hover; "Show on map" opens the map and pins the giver
--   detail view click a quest: its full text, chain, where to get it and its
--               rewards as item icons (hover, Shift-click to link, Ctrl-click
--               to preview), with Show on map and Back
--
-- A quest record is an array (the dungeon data's layout):
--   { questID, name, level, minLevel, giver, mapID, x, y, faction, inside, needsDungeon }
-- with x, y in 0..1000.

local ADDON, ns = ...

local function IsSecret(v) return ns.IsSecret and ns.IsSecret(v) end
local function Done(id) return C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id) end
local function Active(id) return C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id) end
ns.QuestDone, ns.QuestActive = Done, Active

local function LoadText()
    if not QuestLiteObjectiveText then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if load then pcall(load, "QuestLite_Text") end
    end
end

---------------------------------------------------------------------------
-- Status of a quest record
---------------------------------------------------------------------------
-- You have to go into a dungeon: objectives in there, starts in there (giver or
-- item inside), or its giver has no outdoor spot. Only for dungeon records.
function ns.NeedsDungeon(e)
    if e and not e.dungeon and ns.DungeonRecord then e = ns.DungeonRecord(e[1]) or e end
    if not (e and e.dungeon) then return false end
    if e[11] or e[10] or e[5] == "item" then return true end
    if e[5] then
        local info = e[6] and C_Map.GetMapInfo(e[6])
        return not (info and info.name and info.name ~= "")
    end
    return false
end

-- Quests your character can never take (other faction, race or class).
local OTHER = { ["other faction"] = true, ["not for your race"] = true, ["not for your class"] = true }
local function OtherSide(id)
    local ok, _, reason = ns.QuestAvailability(id)
    if ok == false and OTHER[reason] then return reason end
    local dr = ns.DungeonRecord and ns.DungeonRecord(id)
    local player = ns.PlayerQuestState()
    if dr and dr[9] and player.faction and dr[9] ~= player.faction then return "other faction" end
end

-- A breadcrumb: an optional lead-in that closes once you take the quest it
-- points to (Trouble in the Deeps -> The Essence of Aku'Mai). Returns that quest.
function ns.BreadcrumbTarget(id)
    local D = ns.StartsData
    local target = D and D.Breadcrumb and D.Breadcrumb[id]
    if not target then return end
    local tq = D.Quests[target]
    local name = tq and tq[1]
    if not name then
        local ids, names = ns.ChainQuests(ns.ChainIndex and ns.ChainIndex(id))
        for k, cid in ipairs(ids or {}) do if cid == target then name = names[k] end end
    end
    return target, name or ("quest " .. target)
end

-- A chain as your character sees it: parts meant for the other side
-- (an Alliance-only start of a chain Horde joins later, say) and optional
-- breadcrumbs left out.
function ns.MyChain(ci)
    local ids, names = ns.ChainQuests(ci)
    if not ids then return end
    local myIds, myNames = {}, {}
    for k, id in ipairs(ids) do
        if not OtherSide(id) and not ns.BreadcrumbTarget(id) then myIds[#myIds + 1] = id; myNames[#myNames + 1] = names[k] end
    end
    if #myIds == 0 then return end
    return myIds, myNames
end

-- Item names load on demand: lists rebuild once a requested one arrives.
local pendingItems = {}
local function ItemName(itemID)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)
    if type(name) == "string" and name ~= "" and not IsSecret(name) then return name end
    pendingItems[itemID] = true
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
end
ns.QUEST_PENDING_ITEMS = pendingItems

local function ZoneName(mapID)
    local info = mapID and C_Map.GetMapInfo(mapID)
    return info and info.name ~= "" and info.name or nil
end
local function Coords(x, y)
    return x and (" (%d, %d)"):format(math.floor(x / 10 + 0.5), math.floor(y / 10 + 0.5)) or ""
end

-- Where a quest starts, two ways: what to do ("Loot Damp Note from ...") and
-- a plain description for the detail page ("Damp Note, dropped by ...").
function ns.QuestStartText(e)
    local id, _, _, _, giver, mapID, x, y, _, inside = unpack(e, 1, 10)
    local zoneName = ZoneName(mapID)
    local coords = Coords(x, y)
    if giver == "item" then
        LoadText()
        local d = QuestLiteDropQuests and QuestLiteDropQuests[id]
        local itemID = (d and d[4]) or e[12]
        local item = itemID and ItemName(itemID) or "an item"
        local mob = d and d[10] ~= "" and d[10] or nil
        local place = e.dungeon and "inside the dungeon" or (d and ZoneName(d[7]) and ("in " .. ZoneName(d[7]))) or nil
        local verb = "Loot " .. item .. (mob and (" from " .. mob) or "") .. (place and (" " .. place) or "")
        local plain = (item:gsub("^an item$", "An item")) .. (mob and (", dropped by " .. mob) or ", dropped by mobs")
            .. (place and (" (" .. place .. ")") or "")
        return verb, plain, "item"
    elseif inside or (e.dungeon and giver and not zoneName) then
        return "Talk to " .. (giver or "?") .. " inside the dungeon", (giver or "?") .. " (inside the dungeon)", "inside"
    elseif giver and zoneName then
        return ("Talk to %s, %s%s"):format(giver, zoneName, coords), ("%s, %s%s"):format(giver, zoneName, coords), "npc"
    elseif giver then
        return "Talk to " .. giver, giver, "npc"
    elseif zoneName then
        return ("Pick up in %s%s"):format(zoneName, coords), zoneName .. coords, "npc"
    end
    return "Where it starts isn't in the quest data yet", "Not in the quest data yet", "unknown"
end

-- status, text, r, g, b
function ns.QuestStatusOf(e)
    local id, _, level, minLevel, giver, mapID, x, y, faction, inside = unpack(e, 1, 10)
    local player = ns.PlayerQuestState()
    if Done(id) then return "done", "Done", 0.5, 0.5, 0.5 end
    if Active(id) then return "log", "In your quest log", 0.25, 1, 0.25 end
    if faction and player.faction and faction ~= player.faction then return "other" end
    local where = ns.QuestStartText(e)
    local ok, _, reason = ns.QuestAvailability(id)
    if ok == nil then -- not in the quest giver data: judge by level and its chain
        if player.level < (minLevel or 0) then return "later", "Requires level " .. minLevel, 1, 0.3, 0.3 end
        -- the part before it in its chain is for the other side: this copy isn't yours
        local allIds = ns.ChainQuests(ns.ChainIndex and ns.ChainIndex(id))
        if allIds then
            for pos, cid in ipairs(allIds) do
                if cid == id and pos > 1 and OtherSide(allIds[pos - 1]) then return "other" end
            end
        end
        local ids, names = ns.MyChain(ns.ChainIndex and ns.ChainIndex(id))
        if ids then
            for pos, cid in ipairs(ids) do
                if cid == id and pos > 1 then
                    local prev = ids[pos - 1]
                    -- parts that share a name ("Allegiance to the Old Gods" twice) go by number
                    local prevName = names[pos - 1] == names[pos] and ("part %d"):format(pos - 1) or ('"' .. names[pos - 1] .. '"')
                    if Active(prev) then return "later", ("Finish %s first"):format(prevName), 1, 0.3, 0.3 end
                    if not Done(prev) then return "later", ("Not yet: do %s first"):format(prevName), 1, 0.3, 0.3 end
                end
            end
            return "maybe", where, 1, 0.82, 0
        end
        -- a quest that starts from a looted item or inside the dungeon has no
        -- giver to check, so no "may need" guess for it
        if giver == "item" or inside or not giver then return "maybe", where, 1, 0.82, 0 end
        return "maybe", where .. " (may need an earlier quest)", 1, 0.82, 0
    end
    if ok then return "available", where, 1, 0.82, 0 end
    if reason == "other faction" or reason == "not for your race" or reason == "not for your class" then return "other" end
    -- you took the other branch (or its follow-up): this one's closed for good
    if reason:find("^not available after ") then return "other" end
    -- the part before it has the same name: "do part 1 first" reads better
    if e[2] and reason:find(('"' .. e[2] .. '"'), 1, true) then
        local ids = ns.MyChain(ns.ChainIndex and ns.ChainIndex(id))
        for pos, cid in ipairs(ids or {}) do
            if cid == id and pos > 1 then reason = reason:gsub('"' .. e[2]:gsub("%p", "%%%0") .. '"', ("part %d"):format(pos - 1)) end
        end
        reason = reason:gsub("^requires ", "do ")
    end
    return "later", "Not yet: " .. reason, 1, 0.3, 0.3
end

---------------------------------------------------------------------------
-- Locations and the map
---------------------------------------------------------------------------
local giverOf -- questID -> npcID (from the quest giver data)
local function GiverName(questID)
    local D = ns.StartsData
    if not giverOf then
        giverOf = {}
        for npc, list in pairs(D and D.Givers or {}) do for _, q in ipairs(list) do giverOf[q] = giverOf[q] or npc end end
    end
    local npc = giverOf[questID]
    LoadText()
    return npc and QuestLiteNPCNames and QuestLiteNPCNames[npc]
end

-- A record for any quest QuestLite knows (for zone pages and chain parts).
local startCache, startIndex = {}, nil
-- Learned or shared quests were added: rebuild these lookups.
function ns.ResetQuestIndex() giverOf, startIndex = nil, nil; wipe(startCache) end
function ns.QuestRecord(id, preferMap)
    local dr = ns.DungeonRecord and ns.DungeonRecord(id)
    if dr then return dr end
    local D = ns.StartsData
    local q = D and D.Quests and D.Quests[id]
    local key = id .. ":" .. tostring(preferMap)
    local loc = startCache[key]
    if loc == nil then
        loc = false
        if preferMap and D and D.Starts[preferMap] then
            local list = D.Starts[preferMap]
            for i = 1, #list, 3 do if list[i] == id then loc = { preferMap, list[i + 1], list[i + 2] } break end end
        end
        if not loc then
            if not startIndex then -- questID -> first start, built once
                startIndex = {}
                for mapID, list in pairs(D and D.Starts or {}) do
                    for i = 1, #list, 3 do
                        if not startIndex[list[i]] then startIndex[list[i]] = { mapID, list[i + 1], list[i + 2] } end
                    end
                end
            end
            loc = startIndex[id] or false
        end
        startCache[key] = loc
    end
    local name = (q and q[1]) or (ns.ChainName and ns.ChainName(id)) or ("Quest " .. id)
    return { id, name, q and q[2] or 0, q and q[3] or 0, GiverName(id),
        loc and loc[1] or nil, loc and loc[2] or nil, loc and loc[3] or nil, nil, nil, nil }
end

local function LocOf(e)
    if not (e and e[6] and e[7]) or e[5] == "item" or e[10] then return end
    local info = C_Map.GetMapInfo(e[6])
    if not (info and info.name and info.name ~= "") then return end
    return { mapID = e[6], x = e[7] / 1000, y = e[8] / 1000, name = e[5] ~= "item" and e[5] or nil }
end

-- Show on map: opens the map there and pins the quest giver.
function ns.ShowQuestOnMap(loc)
    if not (loc and loc.mapID) then return end
    if C_Map.SetUserWaypoint and UiMapPoint then
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(loc.mapID, loc.x, loc.y))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    end
    if not (WorldMapFrame and WorldMapFrame:IsShown()) then
        if ToggleWorldMap then ToggleWorldMap() elseif WorldMapFrame then ShowUIPanel(WorldMapFrame) end
    end
    if WorldMapFrame and WorldMapFrame.SetMapID then WorldMapFrame:SetMapID(loc.mapID) end
end

---------------------------------------------------------------------------
-- Reward item buttons: hover for the full item, Shift-click to link,
-- Ctrl-click to preview (the game's own modified-click handling)
---------------------------------------------------------------------------
local rewardButtons = {}
local function ItemLink(id)
    local link = C_Item and C_Item.GetItemInfo and select(2, C_Item.GetItemInfo(id))
    if not link and GetItemInfo then link = select(2, GetItemInfo(id)) end
    return link
end

local function UpdateQuality(b)
    local q = b.itemID and C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(b.itemID)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c and q >= 2 then b.border:SetVertexColor(c.r, c.g, c.b); b.border:Show() else b.border:Hide() end
    if b.label then
        b.label:SetTextColor(c and c.r or 1, c and c.g or 1, c and c.b or 1)
    end
end

function ns.RewardButton(parent, size, withLabel)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.border = b:CreateTexture(nil, "OVERLAY")
    b.border:SetTexture("Interface\\Common\\WhiteIconFrame")
    b.border:SetAllPoints()
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.label = false
    if withLabel then
        b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        b.label:SetPoint("LEFT", b, "RIGHT", 6, 0)
        b.label:SetWidth(170)
        b.label:SetJustifyH("LEFT")
    end
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnEnter", function(self)
        if not self.itemID then return end
        if self.tipBeside then
            -- next to the frame it sits under, so it doesn't cover it
            GameTooltip:SetOwner(self, "ANCHOR_NONE")
            GameTooltip:ClearAllPoints()
            GameTooltip:SetPoint("TOPLEFT", self.tipBeside, "TOPRIGHT", 4, 0)
        else
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        end
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        local link = self.itemID and ItemLink(self.itemID)
        if link and HandleModifiedItemClick then HandleModifiedItemClick(link) end
    end)
    function b:SetItem(id, name)
        self.itemID = id
        local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
        self.icon:SetTexture(icon or 134400)
        if self.label then self.label:SetText(name or "") end
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        UpdateQuality(self)
        self:Show()
    end
    rewardButtons[#rewardButtons + 1] = b
    return b
end

local itemEvents = CreateFrame("Frame")
itemEvents:RegisterEvent("GET_ITEM_INFO_RECEIVED")
itemEvents:SetScript("OnEvent", function(_, _, id)
    for _, b in ipairs(rewardButtons) do if b.itemID == id and b:IsShown() then UpdateQuality(b) end end
    if pendingItems[id] then pendingItems[id] = nil; ns.QuestCardsChanged() end
end)

---------------------------------------------------------------------------
-- Cards from records
---------------------------------------------------------------------------
-- records: quest records to show; opts.mapID: prefer starts in this zone for chain parts
-- The quests that lead to this one, in order, ending with it: its own chain,
-- or for a side quest the chain up to the part that opens it.
function ns.QuestPath(id)
    local ci = ns.ChainIndex and ns.ChainIndex(id)
    local ids, names = ns.MyChain(ci)
    if ids and #ids >= 2 then return ids, names end
    local D = ns.StartsData
    local q = D and D.Quests[id]
    for _, list in ipairs({ q and q[7] or {}, q and q[6] or {} }) do
        for _, p in ipairs(list) do
            local pids, pnames = ns.MyChain(ns.ChainIndex and ns.ChainIndex(p))
            for pos, cid in ipairs(pids or {}) do
                if cid == p then
                    local outIds, outNames = {}, {}
                    for k = 1, pos do outIds[k], outNames[k] = pids[k], pnames[k] end
                    outIds[pos + 1], outNames[pos + 1] = id, q and q[1] or "?"
                    return outIds, outNames
                end
            end
        end
    end
end

-- Dungeon Prep: one row per dungeon quest (like OneForAll). A quest behind
-- earlier steps says how far along its path you are and what to do next;
-- the full path is on the quest page.
local function BuildPathCards(records, opts)
    local cards, seenName = {}, {}
    local heads, headOrder = {}, {} -- chain starts you can take now, with what they lead to
    local inList = {}
    for _, e in ipairs(records) do inList[e[1]] = true end
    -- optional lead-ins to quests listed here aren't rows of their own (decided
    -- up front, so a chain that starts with one can still put it in Pick up now)
    local skip = {}
    for _, e in ipairs(records) do
        local target = ns.BreadcrumbTarget(e[1])
        if target and inList[target] then skip[e[1]] = true end
    end
    for id in pairs(skip) do inList[id] = nil end
    for _, e in ipairs(records) do
        -- an optional lead-in to a quest listed here isn't a dungeon quest itself
        if skip[e[1]] then e = nil end
        if e then
        local st0, text0 = ns.QuestStatusOf(e)
        if st0 ~= "other" and (st0 ~= "done" or (opts and opts.showDone)) and not seenName[e[2]] then
            local state, text, chainActive, startLoc
            if st0 == "done" then state, text = "done", "You have completed this quest"
            elseif st0 == "log" then state, text = "log", "In your quest log"
            else
                -- the first step on its path you haven't done
                local ids, names = ns.QuestPath(e[1])
                local at
                for k, cid in ipairs(ids or {}) do
                    if cid == e[1] then break end
                    if not Done(cid) then at = k; break end
                end
                local total
                for k, cid in ipairs(ids or {}) do if cid == e[1] then total = k end end
                if at and total then
                    state = "later"
                    local cid = ids[at]
                    if Active(cid) then
                        chainActive = true
                        text = ("Chain in your log: finish %s (step %d of %d)"):format(names[at], at, total)
                    else
                        local rec = (ns.DungeonRecord and ns.DungeonRecord(cid)) or ns.QuestRecord(cid, opts and opts.mapID)
                        local ok, _, why = ns.QuestAvailability(cid)
                        local how = ok and rec and ns.QuestStartText(rec)
                        local head = (at == 1) and ("Chain start: %s"):format(names[at])
                            or ("Chain step %d of %d: %s"):format(at, total, names[at])
                        -- a step you can take now gets its own row in Pick up now
                        if how and rec and not inList[cid] then
                            if not heads[cid] then
                                heads[cid] = { rec = rec, leads = {}, seen = {} }
                                headOrder[#headOrder + 1] = cid
                            end
                            if not heads[cid].seen[e[2]] then
                                heads[cid].seen[e[2]] = true
                                table.insert(heads[cid].leads, e[2])
                            end
                        end
                        if inList[cid] or (how and rec) then
                            -- that step has its own row in this list
                            text = ("%s %s, listed above"):format(at == 1 and "Starts with" or ("Step %d of %d is"):format(at, total), names[at])
                            if not ok and why then text = text .. " (" .. (why:gsub("^requires ", "needs ")) .. ")" end
                            startLoc = ok and rec and LocOf(rec) or nil
                        elseif why then
                            text = head .. " (" .. (why:gsub("^requires ", "needs ")) .. ")"
                        else
                            text = head
                        end
                        if at == 1 then text = text .. (" · %d steps"):format(total) end
                    end
                else
                    state = (st0 == "later") and "later" or "available"
                    text = text0
                end
            end
            -- the same quest twice (two copies): the one you can take wins
            local key = e[2]
            seenName[key] = true
            local pids = ns.QuestPath(e[1])
            local depth = 0
            for k, cid in ipairs(pids or {}) do if cid == e[1] then depth = k end end
            cards[#cards + 1] = { single = true, level = e[3], depth = depth, steps = { {
                id = e[1], name = e[2], level = e[3], rec = e, next = true, state = state, text = text,
                chainActive = chainActive, loc = (state == "available") and LocOf(e) or startLoc } } }
        end
        end
    end
    for _, cid in ipairs(headOrder) do
        local h = heads[cid]
        local rec = h.rec
        cards[#cards + 1] = { single = true, level = rec[3] or 0, depth = 0, steps = { {
            id = cid, name = rec[2], level = rec[3], rec = rec, next = true, state = "available",
            text = (ns.QuestStartText(rec)),
            extraNote = "Starts the chain to " .. table.concat(h.leads, ", "),
            loc = LocOf(rec) } } }
    end
    local sectionOf = opts and opts.sectionOf
    for _, card in ipairs(cards) do
        if sectionOf then card.order, card.section = sectionOf(card) end
        card.order = card.order or 0
    end
    table.sort(cards, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        if a.level ~= b.level then return a.level < b.level end
        if a.depth ~= b.depth then return a.depth < b.depth end -- earlier in its chain first
        return a.steps[1].name < b.steps[1].name
    end)
    return cards
end

local function BuildCards(records, opts)
    if opts and opts.paths then return BuildPathCards(records, opts) end
    local cards, byChain = {}, {}
    local recOf = {}
    for _, e in ipairs(records) do recOf[e[1]] = e end
    for _, e in ipairs(records) do
        local st = ns.QuestStatusOf(e)
        if st ~= "other" and (st ~= "done" or (opts and opts.showDone)) then
            local ci = ns.ChainIndex and ns.ChainIndex(e[1])
            local ids, names = ns.MyChain(ci)
            if ids and #ids >= 2 and not (opts and opts.flat) then
                if not byChain[ci] then
                    local card = { chain = ci, level = e[3], steps = {}, total = #ids, first = names[1] }
                    byChain[ci] = card
                    cards[#cards + 1] = card
                    local nextFound, doneCount = false, 0
                    for pos, id in ipairs(ids) do
                        local rec = recOf[id] or ns.QuestRecord(id, opts and opts.mapID)
                        local step = { id = id, pos = pos, name = names[pos], rec = rec, level = rec[3] }
                        if Done(id) then
                            step.state = "done"; doneCount = doneCount + 1
                        elseif Active(id) then
                            step.state = "log"; step.text = "In your quest log"
                            if not nextFound then nextFound = true; step.next = true end
                        elseif not nextFound then
                            nextFound = true
                            step.next = true
                            local st2, text = ns.QuestStatusOf(rec)
                            step.state = (st2 == "later") and "later" or "available"
                            step.text = text
                            step.loc = step.state ~= "later" and LocOf(rec) or nil
                        else
                            step.state = "locked"
                        end
                        card.steps[#card.steps + 1] = step
                    end
                    card.done = doneCount
                end
                if e[3] < byChain[ci].level then byChain[ci].level = e[3] end
            else
                local st2, text = ns.QuestStatusOf(e)
                -- in a flat list, chain parts sort in chain order
                local chainPos, chainKey = nil, ci
                if ids then for pos, cid in ipairs(ids) do if cid == e[1] then chainPos = pos end end end
                if not chainPos and opts and opts.flat then
                    -- a side quest: right after the chain part that opens it
                    local q = ns.StartsData and ns.StartsData.Quests[e[1]]
                    for _, list in ipairs({ q and q[7] or {}, q and q[6] or {} }) do
                        for _, p in ipairs(list) do
                            local pci = ns.ChainIndex and ns.ChainIndex(p)
                            local pids = pci and ns.MyChain(pci)
                            for pos, cid in ipairs(pids or {}) do
                                if cid == p and not chainPos then chainKey, chainPos = pci, pos + 0.5 end
                            end
                        end
                    end
                end
                cards[#cards + 1] = { single = true, level = e[3], chainKey = chainKey, chainPos = chainPos, steps = { {
                    id = e[1], name = e[2], level = e[3], rec = e, next = true,
                    state = st2 == "done" and "done" or st2 == "log" and "log" or (st2 == "later" and "later" or "available"),
                    text = st2 == "done" and "You have completed this quest" or text,
                    loc = (st2 ~= "later" and st2 ~= "log" and st2 ~= "done") and LocOf(e) or nil } } }
            end
        end
    end
    -- Branches: a quest that opens after a step of a chain shown here (Blood Red
    -- Bandanas after part 2 of The Elite of the Elite) joins that chain's card
    -- instead of standing alone pointing at a quest you can't see.
    local stepAt = {}
    for _, card in ipairs(cards) do
        if not card.single then for _, st in ipairs(card.steps) do stepAt[st.id] = { card = card, step = st } end end
    end
    if next(stepAt) and not (opts and opts.flat) then
        local D = ns.StartsData
        local kept = {}
        for _, card in ipairs(cards) do
            local home
            if card.single then
                local q = D and D.Quests[card.steps[1].id]
                for _, list in ipairs({ q and q[7] or {}, q and q[6] or {} }) do
                    for _, p in ipairs(list) do
                        if not home and stepAt[p] then home = stepAt[p] end
                    end
                end
            end
            if home then
                local st = card.steps[1]
                st.branch, st.afterPos, st.afterName = true, home.step.pos, home.step.name
                if st.state == "later" then
                    st.text = ("Opens after part %d of this chain (%s)"):format(home.step.pos, home.step.name)
                end
                home.card.branches = home.card.branches or {}
                -- the same quest twice (two copies of it): keep the one you can take
                local dup
                for k, b in ipairs(home.card.branches) do if b.name == st.name then dup = k end end
                if not dup then
                    table.insert(home.card.branches, st)
                elseif home.card.branches[dup].state == "later" and st.state ~= "later" then
                    home.card.branches[dup] = st
                end
            else
                kept[#kept + 1] = card
            end
        end
        cards = kept
    end

    -- optional sections (class milestones, turn-ins first, ...)
    local sectionOf = opts and opts.sectionOf
    for _, card in ipairs(cards) do
        if sectionOf then card.order, card.section = sectionOf(card) end
        card.order = card.order or 0
    end
    table.sort(cards, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        if not sectionOf and (a.single or false) ~= (b.single or false) then return not a.single end
        if a.level ~= b.level then return a.level < b.level end
        if a.chainKey and a.chainKey == b.chainKey and a.chainPos and b.chainPos and a.chainPos ~= b.chainPos then
            return a.chainPos < b.chainPos
        end
        if (a.chainKey or 0) ~= (b.chainKey or 0) then return (a.chainKey or 0) < (b.chainKey or 0) end
        -- same quest twice (Alliance and Horde copies): the one you can take first
        local ra = (a.steps[1] and a.steps[1].text or ""):find("may need", 1, true) and 1 or 0
        local rb = (b.steps[1] and b.steps[1].text or ""):find("may need", 1, true) and 1 or 0
        return ra < rb
    end)
    return cards
end

---------------------------------------------------------------------------
-- Reputation rewards
---------------------------------------------------------------------------
-- Names for when the game can't tell us (a faction you haven't met yet).
local FACTION_NAMES = {
    [21] = "Booty Bay", [47] = "Ironforge", [54] = "Gnomeregan Exiles", [59] = "Thorium Brotherhood",
    [68] = "Undercity", [69] = "Darnassus", [70] = "Syndicate", [72] = "Stormwind", [76] = "Orgrimmar",
    [81] = "Thunder Bluff", [87] = "Bloodsail Buccaneers", [92] = "Gelkis Clan Centaur",
    [93] = "Magram Clan Centaur", [169] = "Steamwheedle Cartel", [270] = "Zandalar Tribe",
    [349] = "Ravenholdt", [369] = "Gadgetzan", [470] = "Ratchet", [471] = "Wildhammer Clan",
    [509] = "League of Arathor", [510] = "The Defilers", [529] = "Argent Dawn", [530] = "Darkspear Trolls",
    [576] = "Timbermaw Hold", [577] = "Everlook", [589] = "Wintersaber Trainers", [609] = "Cenarion Circle",
    [729] = "Frostwolf Clan", [730] = "Stormpike Guard", [749] = "Hydraxian Waterlords",
    [809] = "Shen'dralar", [889] = "Warsong Outriders", [890] = "Silverwing Sentinels",
    [909] = "Darkmoon Faire", [910] = "Brood of Nozdormu",
}
function ns.FactionName(f)
    local name
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local ok, data = pcall(C_Reputation.GetFactionDataByID, f)
        if ok and type(data) == "table" then name = data.name end
    end
    if not name and GetFactionInfoByID then
        local ok, n = pcall(GetFactionInfoByID, f)
        if ok then name = n end
    end
    if type(name) ~= "string" or name == "" or IsSecret(name) then name = nil end
    return name or FACTION_NAMES[f] or ("Faction " .. f), (name or FACTION_NAMES[f]) and true or false
end

-- { {faction, amount}, ... } for a quest, or nil
function ns.QuestRep(id)
    LoadText()
    local r = QuestLiteRep and QuestLiteRep[id]
    if not r then return end
    local out = {}
    for i = 1, #r, 2 do out[#out + 1] = { r[i], r[i + 1] } end
    return out
end

local function RepText(id, only)
    local list = ns.QuestRep(id)
    if not list then return end
    local parts = {}
    for _, e in ipairs(list) do
        if not only or e[1] == only then
            parts[#parts + 1] = ("%s%d %s"):format(e[2] > 0 and "+" or "", e[2], ns.FactionName(e[1]))
        end
    end
    return #parts > 0 and table.concat(parts, ", ") or nil
end
ns.QuestRepText = RepText

-- Factions everyone earns just by leveling; they don't get called out on cards.
local CITY = { [47] = true, [54] = true, [69] = true, [72] = true, [76] = true, [81] = true, [68] = true, [530] = true,
    [21] = true, [369] = true, [470] = true, [577] = true, [169] = true }
ns.CITY_FACTIONS = CITY

-- What a card says beside its pickup line in the other lists: rep with a faction
-- worth noting, or that it's one of your class quests.
function ns.DefaultQuestNote(id)
    local parts = {}
    local q = ns.StartsData and ns.StartsData.Quests[id]
    local _, leadsTo = ns.BreadcrumbTarget(id)
    if leadsTo then parts[#parts + 1] = "Optional: leads to " .. leadsTo end
    if q and q[5] and #q[5] <= 4 and not q[9] then parts[#parts + 1] = "Class quest" end
    for _, e in ipairs(ns.QuestRep(id) or {}) do
        if not CITY[e[1]] and e[2] > 0 then parts[#parts + 1] = ("+%d %s"):format(e[2], (ns.FactionName(e[1]))) end
    end
    return #parts > 0 and table.concat(parts, ", ") or nil
end

-- Lists rebuild their cards only when your quests change (or new records come in),
-- so scrolling and opening chains stay cheap on long lists.
local cardsGen = 1
local genEvents = CreateFrame("Frame")
for _, e in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "PLAYER_LEVEL_UP", "UPDATE_FACTION" }) do
    pcall(genEvents.RegisterEvent, genEvents, e)
end
genEvents:SetScript("OnEvent", function() cardsGen = cardsGen + 1 end)
function ns.QuestCardsChanged() cardsGen = cardsGen + 1 end

---------------------------------------------------------------------------
-- The list widget
---------------------------------------------------------------------------
local ICON = {
    available = "Interface\\GossipFrame\\AvailableQuestIcon",
    maybe = "Interface\\GossipFrame\\AvailableQuestIcon",
    log = "Interface\\GossipFrame\\ActiveQuestIcon",
    done = "Interface\\Buttons\\UI-CheckBox-Check",
    locked = "Interface\\LFGFrame\\UI-LFG-ICON-LOCK",
    later = "Interface\\LFGFrame\\UI-LFG-ICON-LOCK",
    drop = "Interface\\Icons\\INV_Misc_Bag_08",
}
ns.QUEST_STATE_ICON = ICON

local REWARDS_PER_ROW = 6

local function LevelTag(step)
    local lvl = step.level and step.level > 0 and step.level
    if not lvl then return "" end
    local id = step.id or (step.rec and step.rec[1])
    local tag = ""
    if ns.NeedsDungeon(step.rec) then tag = "D"
    elseif id and QuestLiteGroup and QuestLiteGroup[id] then tag = "+" end
    return ("[%d%s] "):format(lvl, tag)
end

-- parent: frame to fill; top: y offset where the list starts
function ns.NewQuestList(parent, top)
    local L = { parent = parent, top = top or 0, offset = 0, expanded = {}, records = {} }

    -- list view ------------------------------------------------------------
    -- A real scroll frame: smooth pixel scrolling and a scroll bar. Only the rows
    -- you can see exist as frames; they're reused as you scroll.
    local list = CreateFrame("Frame", nil, parent)
    list:SetPoint("TOPLEFT", 0, L.top)
    list:SetPoint("BOTTOMRIGHT")
    list.owner = L
    L.list = list
    local scroll = CreateFrame("ScrollFrame", nil, list, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", -24, 2)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(400, 10)
    scroll:SetScrollChild(child)
    L.scroll, L.child, L.scrollY = scroll, child, 0

    L.rows = {}
    local function NewRow()
        local r = CreateFrame("Button", nil, child)
        r:SetHeight(36)
        r.band = r:CreateTexture(nil, "BACKGROUND")
        r.band:SetAllPoints()
        r.line = r:CreateTexture(nil, "BORDER")
        r.line:SetColorTexture(0.55, 0.78, 1, 0.35)
        r.line:SetWidth(2)
        r.line:SetPoint("TOPLEFT", 12, 0)
        r.line:SetPoint("BOTTOMLEFT", 12, 0)
        -- section headers: a gold rule under a tinted band
        r.rule = r:CreateTexture(nil, "BORDER")
        r.rule:SetHeight(2)
        r.rule:SetPoint("BOTTOMLEFT", 0, 0)
        r.rule:SetPoint("BOTTOMRIGHT", 0, 0)
        r.rule:SetColorTexture(1, 0.82, 0, 0.55)
        r.rule:Hide()
        r.hl = r:CreateTexture(nil, "HIGHLIGHT")
        r.hl:SetAllPoints()
        r.hl:SetAtlas("Options_List_Active")
        r.hl:SetBlendMode("ADD")
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(16, 16)
        r.title = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        r.title:SetJustifyH("LEFT")
        r.status = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.status:SetJustifyH("LEFT")
        r.rewards = {}
        for k = 1, REWARDS_PER_ROW do r.rewards[k] = ns.RewardButton(r, 20) ; r.rewards[k]:Hide() end
        r.map = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        r.map:SetSize(96, 20)
        r.map:SetPoint("TOPRIGHT", -6, -6)
        r.map:SetText("Show on map")
        r.map.row = r
        r.map:SetScript("OnClick", function(self) ns.ShowQuestOnMap(self.row.loc) end)
        r:SetScript("OnClick", function(self)
            if self.section then
                L.closed[self.section] = not L:SectionClosed(self.section)
                L.relayout = true
                L:Render()
            elseif self.chain then
                L.expanded[self.chain] = not L.expanded[self.chain] or nil
                L.relayout = true
                L:Render()
            elseif self.step then
                L:ShowDetail(self.step)
            end
        end)
        r:SetScript("OnEnter", function(self)
            if not self.step then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.step.name or "", 1, 0.82, 0)
            local tag = LevelTag(self.step)
            if tag:find("D]", 1, true) then GameTooltip:AddLine("D: you have to go into the dungeon", 1, 1, 1, true)
            elseif tag:find("+]", 1, true) then GameTooltip:AddLine("+: group content (elite enemies, or right outside a dungeon)", 1, 1, 1, true) end
            GameTooltip:AddLine("Click for the full quest", 0.75, 0.75, 0.75)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:Hide()
        return r
    end
    L.measure = NewRow() -- never shown; used to work out row heights

    list.empty = list:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    list.empty:SetPoint("TOPLEFT", 6, -10)
    list.empty:SetPoint("RIGHT", -30, 0)
    list.empty:SetJustifyH("LEFT")

    local STEP = 48 -- pixels per mouse wheel notch
    local function ScrollTo(y)
        local max = math.max(0, (L.total or 0) - (scroll:GetHeight() or 0))
        y = math.max(0, math.min(y, max))
        L.scrollY = y
        scroll:SetVerticalScroll(y)
        ns.FitScrollBar(scroll, L.total)
        L:Draw()
    end
    L.ScrollTo = ScrollTo
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta) ScrollTo(L.scrollY - delta * STEP) end)
    -- dragging the scroll bar
    scroll:HookScript("OnVerticalScroll", function(_, offset)
        if type(offset) == "number" and math.abs(offset - L.scrollY) > 0.5 then
            L.scrollY = offset
            L:Draw()
        end
    end)

    -- detail view ----------------------------------------------------------
    local detail = CreateFrame("Frame", nil, parent)
    detail:SetPoint("TOPLEFT", 0, L.top)
    detail:SetPoint("BOTTOMRIGHT")
    detail:Hide()
    L.detail = detail
    local back = CreateFrame("Button", nil, detail, "UIPanelButtonTemplate")
    back:SetSize(80, 22)
    back:SetPoint("TOPLEFT", 4, -4)
    back:SetText("< Back")
    back:SetScript("OnClick", function() L:ShowList() end)
    detail.mapBtn = CreateFrame("Button", nil, detail, "UIPanelButtonTemplate")
    detail.mapBtn:SetSize(110, 22)
    detail.mapBtn:SetPoint("TOPRIGHT", -8, -4)
    detail.mapBtn:SetText("Show on map")
    detail.mapBtn:SetScript("OnClick", function(self) ns.ShowQuestOnMap(self.loc) end)
    local scroll = CreateFrame("ScrollFrame", nil, detail, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -32)
    scroll:SetPoint("BOTTOMRIGHT", -26, 4)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(400, 600)
    scroll:SetScrollChild(body)
    detail.scroll, detail.body = scroll, body
    local function FS(font) local f = body:CreateFontString(nil, "OVERLAY", font); f:SetJustifyH("LEFT"); return f end
    detail.title = FS("QuestTitleFont") or FS("GameFontNormalLarge")
    detail.chain = FS("GameFontNormalSmall")
    detail.status = FS("GameFontHighlight")
    detail.objHead = FS("GameFontNormalLarge"); detail.objHead:SetText("Objectives")
    detail.obj = FS("QuestFont") or FS("GameFontHighlight")
    detail.descHead = FS("GameFontNormalLarge"); detail.descHead:SetText("Description")
    detail.desc = FS("QuestFont") or FS("GameFontHighlight")
    detail.rewHead = FS("GameFontNormalLarge"); detail.rewHead:SetText("Rewards")
    detail.rep = FS("GameFontHighlight")
    detail.rewards = {}
    for k = 1, 10 do detail.rewards[k] = ns.RewardButton(body, 32, true); detail.rewards[k]:Hide() end
    detail.partsHead = FS("GameFontNormalLarge"); detail.partsHead:SetText("Quest chain")
    -- Where to go: labelled rows, each with its own map button
    detail.where = {}
    for k = 1, 3 do
        local w = CreateFrame("Frame", nil, body)
        w.band = w:CreateTexture(nil, "BACKGROUND"); w.band:SetAllPoints(); w.band:SetColorTexture(1, 1, 1, 0.04)
        w.label = w:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        w.label:SetPoint("TOPLEFT", 8, -6); w.label:SetWidth(108); w.label:SetJustifyH("LEFT")
        w.value = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        w.value:SetPoint("TOPLEFT", 120, -6); w.value:SetJustifyH("LEFT")
        w.map = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
        w.map:SetSize(100, 20); w.map:SetPoint("TOPRIGHT", -4, -3); w.map:SetText("Show on map")
        w.map:SetScript("OnClick", function(self) ns.ShowQuestOnMap(self.loc) end)
        w:Hide()
        detail.where[k] = w
    end
    detail.parts = {}
    for k = 1, 20 do
        local p = CreateFrame("Button", nil, body)
        p:SetHeight(20)
        p.icon = p:CreateTexture(nil, "ARTWORK"); p.icon:SetSize(14, 14); p.icon:SetPoint("LEFT", 2, 0)
        p.text = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); p.text:SetPoint("LEFT", p.icon, "RIGHT", 6, 0)
        p.label = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); p.label:SetPoint("RIGHT", -6, 0)
        p.text:SetPoint("RIGHT", p.label, "LEFT", -8, 0); p.text:SetJustifyH("LEFT"); p.text:SetWordWrap(false)
        p:SetHighlightAtlas("Options_List_Active", "ADD")
        p:SetScript("OnClick", function(self) if self.step then L:ShowDetail(self.step, true) end end)
        p:Hide()
        detail.parts[k] = p
    end

    ---------------------------------------------------------------------
    function L:SetRecords(records, emptyText, opts)
        self.records, self.emptyText, self.opts = records or {}, emptyText, opts
        self.dirty = true
        self.scrollY = 0
        self:ShowList()
        scroll:SetVerticalScroll(0)
    end

    L.closed = {}
    function L:SectionClosed(label)
        local c = self.closed[label]
        if c == nil then c = self.opts and self.opts.closedByDefault and self.opts.closedByDefault[label] or false end
        return c and true or false
    end

    function L:ShowList()
        detail:Hide()
        list:Show()
        self:Render()
    end

    -- Fills one row for a line; returns its height. measure: skip the icons.
    local function FillRow(r, line, width, measure)
        r.chain, r.loc, r.step, r.section = false, false, false, false
        r.icon:ClearAllPoints(); r.title:ClearAllPoints(); r.status:ClearAllPoints()
        r.map:Hide(); r.status:SetText("")
        for _, b in ipairs(r.rewards) do b:Hide(); b:ClearAllPoints() end
        r.title:SetWordWrap(line.kind == "detail"); r.status:SetWordWrap(true)
        local inChain = line.card and not line.card.single
        r.band:ClearAllPoints()
        r.band:SetAllPoints()
        r.rule:Hide()
        r.hl:ClearAllPoints()
        r.hl:SetAllPoints()
        r.hl:SetShown(line.kind ~= "section" or line.foldable and true or false)
        r.band:SetColorTexture(1, 1, 1, line.kind == "header" and 0.07 or 0.035)
        r.line:SetShown(inChain and line.kind ~= "header")
        local h
        r.icon:SetShown(line.kind ~= "section")
        if line.kind == "section" then
            -- space above (none for the first), then a tinted band with a gold rule
            local gap = line.first and 2 or 14
            h = 30 + gap
            r.band:ClearAllPoints()
            r.band:SetPoint("TOPLEFT", 0, -gap)
            r.band:SetPoint("BOTTOMRIGHT")
            r.band:SetColorTexture(1, 0.82, 0, 0.09)
            r.rule:Show()
            r.hl:ClearAllPoints()
            r.hl:SetPoint("TOPLEFT", 0, -gap)
            r.hl:SetPoint("BOTTOMRIGHT")
            r.title:SetWordWrap(false)
            local x = 8
            if line.foldable then
                r.section = line.label
                r.icon:Show()
                r.icon:SetTexture(line.closed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
                r.icon:SetDesaturated(false)
                r.icon:SetPoint("BOTTOMLEFT", 6, 8)
                x = 26
            end
            r.title:SetPoint("BOTTOMLEFT", x, 7)
            r.title:SetWidth(width - x - 6)
            r.title:SetText(line.label .. (line.count and ("  |cffbbbbbb(" .. line.count .. ")|r") or ""))
            r.title:SetTextColor(1, 0.82, 0)
            r.title:SetFontObject(GameFontNormalLarge)
            r:SetHeight(h)
            return h
        end
        r.title:SetFontObject(GameFontNormal)
        if line.kind == "header" then
            h = 24
            r.chain = line.card.chain
            r.icon:SetTexture(L.expanded[line.card.chain] and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
            r.icon:SetDesaturated(false)
            r.icon:SetPoint("LEFT", 6, 0)
            r.title:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
            r.title:SetWidth(width - 34)
            r.title:SetText(line.card.first .. "  |cff999999" .. line.meta .. "|r")
            r.title:SetTextColor(0.9, 0.9, 0.9)
        else
            local st = line.step
            local indent = inChain and 22 or 6
            r.step = st
            local isDrop = st.rec and st.rec[5] == "item" and st.state == "available"
            r.icon:SetTexture(isDrop and ICON.drop or ICON[st.state] or ICON.locked)
            local part = (inChain and st.pos) and ("|cff999999%d.|r "):format(st.pos)
                or (st.branch and ("|cff999999after part %d:|r "):format(st.afterPos or 0)) or ""
            if line.kind == "detail" then
                local w = width - indent - 22 - (st.loc and 110 or 8)
                r.icon:SetPoint("TOPLEFT", indent, -4)
                r.title:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 1)
                r.title:SetWidth(w)
                r.status:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -3)
                r.status:SetWidth(w)
                r.title:SetText(part .. LevelTag(st) .. st.name)
                local c = ns.DifficultyColor({ level = st.level or 0 })
                r.title:SetTextColor(c.r, c.g, c.b)
                local note
                if L.opts and L.opts.note then note = L.opts.note(st.id, st) else note = ns.DefaultQuestNote(st.id) end
                r.status:SetText((st.text or "") .. (note and ("  |cff66ccff" .. note .. "|r") or ""))
                if st.state == "done" then r.status:SetTextColor(0.45, 0.75, 0.45)
                elseif st.state == "later" and st.chainActive then r.status:SetTextColor(0.45, 0.9, 0.45) -- on its way
                elseif st.state == "later" then r.status:SetTextColor(1, 0.35, 0.35)
                elseif st.state == "log" then r.status:SetTextColor(0.3, 1, 0.3)
                else r.status:SetTextColor(0.95, 0.85, 0.5) end
                r.loc = st.loc
                if st.loc then r.map:Show() end
                h = 10 + (r.title:GetStringHeight() or 14) + 3 + (r.status:GetStringHeight() or 12)
                -- reward icons (hover for the item)
                local rewards = ns.QuestRewards and ns.QuestRewards(st.id)
                if rewards and #rewards > 0 then
                    if not measure then
                        local prev
                        for k, item in ipairs(rewards) do
                            local b = r.rewards[k]
                            if not b then break end
                            if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0)
                            else b:SetPoint("TOPLEFT", r.status, "BOTTOMLEFT", 0, -4) end
                            b:SetItem(item.id, item.name)
                            prev = b
                        end
                    end
                    h = h + 24
                end
                h = math.max(38, h)
            else
                h = 20
                r.icon:SetPoint("LEFT", indent, 0)
                r.title:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
                r.title:SetWidth(width - indent - 30)
                local more = line.more and line.more > 0 and ("  |cff777777+%d more|r"):format(line.more) or ""
                r.title:SetText((line.thenLine and "|cff999999then:|r " or "") .. part .. LevelTag(st) .. st.name .. more)
                if st.state == "done" then r.title:SetTextColor(0.45, 0.75, 0.45) else r.title:SetTextColor(0.6, 0.6, 0.6) end
            end
            r.icon:SetDesaturated(line.kind == "compact" and st.state == "locked")
        end
        r:SetHeight(h)
        return h
    end

    function L:Render()
        if not list:IsShown() then return end
        local rebuild = self.dirty or self.gen ~= cardsGen or not self.cards
        if rebuild then
            self.cards = BuildCards(self.records, self.opts)
            self.gen, self.dirty = cardsGen, false
        end
        local width = scroll:GetWidth() or 0
        if width < 50 then width = 430 end
        if not (rebuild or self.relayout or width ~= self.width) and self.lines then
            self:Draw()
            return
        end
        self.relayout, self.width = false, width
        local cards = self.cards
        -- flatten; identical-looking cards (Horde/Alliance copies) show once
        local lines, seen, lastSection, namesShown = {}, {}, nil, {}
        local sectionLine, counts, sectionCards = nil, {}, {}
        for _, card in ipairs(cards) do
            local nextStep = card.steps[1]
            for _, st in ipairs(card.steps) do if st.next then nextStep = st end end
            local key = (card.first or nextStep.name) .. "|" .. tostring(nextStep.name) .. "|" .. tostring(nextStep.text) .. "|" .. tostring(card.total)
            -- a single quest already listed by name (in a chain, or the other
            -- faction's copy of it) shows once
            local dupName = card.single and nextStep and namesShown[nextStep.name]
            if not seen[key] and not dupName then
                seen[key] = true
                for _, st in ipairs(card.steps) do if st.name then namesShown[st.name] = true end end
                if card.section and card.section ~= lastSection then
                    if lines[#lines] and lines[#lines].kind == "gap" then lines[#lines] = nil end
                    local foldable = self.opts and self.opts.foldable and self.opts.foldable[card.section]
                    sectionLine = { kind = "section", label = card.section, foldable = foldable,
                        closed = foldable and self:SectionClosed(card.section) or nil }
                    sectionLine.first = #lines == 0
                    lines[#lines + 1] = sectionLine
                    lastSection = card.section
                end
                if card.section then
                    counts[card.section] = (counts[card.section] or 0) + 1
                    sectionCards[card.section] = sectionCards[card.section] or {}
                    table.insert(sectionCards[card.section], card)
                    if sectionLine and self.opts and self.opts.sectionCounts then sectionLine.count = counts[card.section] end
                end
                if sectionLine and sectionLine.closed then
                    -- folded section: counted, not drawn
                elseif card.single then
                    lines[#lines + 1] = { kind = "detail", step = nextStep, card = card }
                else
                    local meta = ("%d parts"):format(card.total) .. (card.done >= card.total and " · |cff73bf73complete|r"
                        or card.done > 0 and (" · %d done"):format(card.done) or "")
                        .. (card.branches and (" · opens %d side quest%s"):format(#card.branches, #card.branches == 1 and "" or "s") or "")
                    local lastStep = card.steps[#card.steps]
                    local finalReward = lastStep and ns.RewardText and ns.RewardText(lastStep.id, 1)
                    if finalReward then meta = meta .. " · ends with " .. finalReward end
                    local extra = self.opts and self.opts.headerNote and self.opts.headerNote(card)
                    if extra then meta = meta .. "  " .. extra end
                    lines[#lines + 1] = { kind = "header", card = card, meta = meta }
                    local afterNext
                    for k, st in ipairs(card.steps) do
                        if st.next then
                            lines[#lines + 1] = { kind = "detail", step = st, card = card }
                            afterNext = k + 1
                        elseif self.expanded[card.chain] then
                            lines[#lines + 1] = { kind = "compact", step = st, card = card }
                        end
                    end
                    -- folded chain: just the part that comes next
                    local nxt = afterNext and card.steps[afterNext]
                    if nxt and not self.expanded[card.chain] then
                        lines[#lines + 1] = { kind = "compact", step = nxt, card = card, thenLine = true,
                            more = #card.steps - afterNext }
                    end
                    -- side quests the chain opens: full line once you can take
                    -- them, a short "after part N" line until then
                    for _, br in ipairs(card.branches or {}) do
                        if br.state == "later" or br.state == "locked" then
                            lines[#lines + 1] = { kind = "compact", step = br, card = card }
                        else
                            lines[#lines + 1] = { kind = "detail", step = br, card = card }
                        end
                    end
                end
                if not (sectionLine and sectionLine.closed) then lines[#lines + 1] = { kind = "gap" } end
            end
        end
        if lines[#lines] and lines[#lines].kind == "gap" then lines[#lines] = nil end
        self.sectionCounts, self.sectionCards = counts, sectionCards
        list.empty:SetShown(#cards == 0)
        list.empty:SetText(self.emptyText or "Nothing to show.")

        -- lay everything out once (heights), then draw only what's visible
        local y = 2
        for _, line in ipairs(lines) do
            line.y = y
            line.h = line.kind == "gap" and 6 or FillRow(self.measure, line, width, true)
            y = y + line.h
        end
        self.lines, self.total = lines, y + 4
        child:SetSize(width, math.max(self.total, 1))
        self.ScrollTo(self.scrollY) -- keeps the position, clamped to the new length
        if self.opts and self.opts.onRender then ns.Safe("quest list", self.opts.onRender, self) end
    end

    -- Places pooled rows on the lines inside the visible window.
    function L:Draw()
        local lines = self.lines
        if not lines then return end
        local top = self.scrollY or 0
        local bottom = top + math.max(scroll:GetHeight() or 0, 100)
        local used = 0
        for _, line in ipairs(lines) do
            if line.kind ~= "gap" and line.y + line.h >= top and line.y <= bottom then
                used = used + 1
                local r = self.rows[used]
                if not r then r = NewRow(); self.rows[used] = r end
                FillRow(r, line, self.width)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -line.y)
                r:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -line.y)
                r:Show()
            elseif line.y > bottom then
                break
            end
        end
        for i = used + 1, #self.rows do self.rows[i]:Hide() end
    end

    -- Detail page for one quest step.
    function L:ShowDetail(step, keepScroll)
        list:Hide()
        detail:Show()
        LoadText()
        local id = step.id
        local rec = ns.DungeonRecord and ns.DungeonRecord(id) or step.rec or ns.QuestRecord(id, self.opts and self.opts.mapID)
        local width = (detail:GetWidth() or 450) - 40
        if width < 200 then width = 420 end
        body:SetWidth(width + 10)
        local y = -4
        local function Place(fs, text, gapAfter)
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", 6, y)
            fs:SetWidth(width)
            fs:SetText(text or "")
            fs:Show()
            y = y - (fs:GetStringHeight() or 14) - (gapAfter or 6)
        end
        local c = ns.DifficultyColor({ level = rec[3] or 0 })
        Place(detail.title, LevelTag({ level = rec[3], rec = rec }) .. (rec[2] or step.name), 4)
        detail.title:SetTextColor(c.r, c.g, c.b)
        local ids, names = ns.QuestPath(id)
        if ids and #ids < 2 then ids, names = nil, nil end
        if ids then
            local pos
            for k, cid in ipairs(ids) do if cid == id then pos = k end end
            Place(detail.chain, ("Part %d of %d: %s"):format(pos or 0, #ids, names[1]), 6)
            detail.chain:SetTextColor(0.55, 0.78, 1)
        else
            detail.chain:Hide()
        end
        local st, text, sr, sg, sb = ns.QuestStatusOf(rec)
        if st == "other" then
            local why = OtherSide(id) or "other faction"
            text = ({ ["other faction"] = "Not available to you: it's for the other faction",
                ["not for your race"] = "Not available to you: it's for other races",
                ["not for your class"] = "Not available to you: it's for another class" })[why]
            sr, sg, sb = 1, 0.3, 0.3
        end
        local tagNote = ns.NeedsDungeon(rec) and "\n|cffbbbbbbD: you have to go into the dungeon for this one.|r"
            or (QuestLiteGroup and QuestLiteGroup[id] and "\n|cffbbbbbb+: group content. Elite enemies, or it's right outside a dungeon.|r") or ""
        local nextText = text
        if st == "log" then
            local ender = ns.QuestEndInfo and ns.QuestEndInfo(id)
            local who = ender and ender.npc and ns.StartsData.Names and ns.StartsData.Names[ender.npc]
            nextText = "Do the objectives" .. (who and (", then turn in to " .. who) or ", then turn it in")
        elseif st == "done" then
            nextText = "You have completed this quest"
        end
        local label = (st == "available" or st == "maybe" or st == "log") and "|cffffd100Next step:|r " or ""
        Place(detail.status, label .. nextText .. tagNote, 10)
        detail.status:SetTextColor(sr or 1, sg or 0.82, sb or 0)
        detail.mapBtn:Hide()

        -- Where: in the order you play it
        local rows = {}
        if ids then
            local pos
            for k, cid in ipairs(ids) do if cid == id then pos = k end end
            if pos and pos > 1 then
                local first = (ns.DungeonRecord and ns.DungeonRecord(ids[1])) or ns.QuestRecord(ids[1], self.opts and self.opts.mapID)
                local _, plain = ns.QuestStartText(first)
                rows[#rows + 1] = { "Chain starts at", plain, LocOf(first) }
            end
        end
        local _, startPlain = ns.QuestStartText(rec)
        rows[#rows + 1] = { "Starts at", startPlain, LocOf(rec) }
        local ender = ns.QuestEndInfo and ns.QuestEndInfo(id)
        if ender then
            local who = ender.npc and ns.StartsData.Names and ns.StartsData.Names[ender.npc]
            local sp = ender.spots[1]
            local info = sp and C_Map.GetMapInfo(sp.mapID)
            local zone = info and info.name ~= "" and info.name
            local text = (who or "Turn-in") .. (zone and (", " .. zone .. (" (%d, %d)"):format(math.floor(sp.x * 100 + 0.5), math.floor(sp.y * 100 + 0.5))) or "")
            rows[#rows + 1] = { "Turn in", text, zone and { mapID = sp.mapID, x = sp.x, y = sp.y, name = who } or nil }
        end
        for k, w in ipairs(detail.where) do
            local row = rows[k]
            if row then
                w.label:SetText(row[1])
                w.value:SetWidth(width - 120 - (row[3] and 110 or 8))
                w.value:SetText(row[2])
                w.map.loc = row[3]
                w.map:SetShown(row[3] ~= nil)
                local h = math.max(26, (w.value:GetStringHeight() or 14) + 12)
                w:ClearAllPoints()
                w:SetPoint("TOPLEFT", 4, y)
                w:SetSize(width + 2, h)
                w:Show()
                y = y - h - 2
            else
                w:Hide()
            end
        end
        y = y - 10

        -- Objectives (bundled), and the story text when the quest is in your log
        local objective = QuestLiteObjectiveText and QuestLiteObjectiveText[id]
        local description
        if Active(id) and C_QuestLog.GetLogIndexForQuestID and GetQuestLogQuestText then
            local idx = C_QuestLog.GetLogIndexForQuestID(id)
            if idx and C_QuestLog.SetSelectedQuest then
                local prevSel = C_QuestLog.GetSelectedQuest and C_QuestLog.GetSelectedQuest()
                C_QuestLog.SetSelectedQuest(id)
                local d, o = GetQuestLogQuestText(idx)
                if prevSel and prevSel ~= 0 then C_QuestLog.SetSelectedQuest(prevSel) end
                if type(d) == "string" and not IsSecret(d) and d ~= "" then description = d end
                if type(o) == "string" and not IsSecret(o) and o ~= "" then objective = o end
            end
        end
        if objective then
            local name = UnitName("player") or ""
            objective = objective:gsub("%$[Nn]", name)
            Place(detail.objHead, "Objectives", 2)
            Place(detail.obj, objective, 12)
            detail.obj:SetTextColor(1, 1, 1)
        else
            detail.objHead:Hide(); detail.obj:Hide()
        end
        if description then
            Place(detail.descHead, "Description", 2)
            Place(detail.desc, description:gsub("%$[Nn]", UnitName("player") or ""), 12)
            detail.desc:SetTextColor(0.9, 0.9, 0.9)
        else
            detail.descHead:Hide(); detail.desc:Hide()
            if not objective then
                Place(detail.objHead, "Objectives", 2)
                Place(detail.obj, "The game only shows a quest's full text once it's in your quest log.", 12)
                detail.obj:SetTextColor(0.7, 0.7, 0.7)
            end
        end

        -- Rewards: icons you can hover, Shift-click or Ctrl-click
        for _, b in ipairs(detail.rewards) do b:Hide() end
        local rewards = ns.QuestRewards and ns.QuestRewards(id)
        if rewards and #rewards > 0 then
            Place(detail.rewHead, "Rewards", 6)
            local colW = math.floor(width / 2)
            for k, item in ipairs(rewards) do
                local b = detail.rewards[k]
                if not b then break end
                local col, row = (k - 1) % 2, math.floor((k - 1) / 2)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", 8 + col * colW, y - row * 38)
                b.label:SetWidth(colW - 50)
                b:SetItem(item.id, item.name)
            end
            y = y - math.ceil(math.min(#rewards, #detail.rewards) / 2) * 38 - 8
        else
            detail.rewHead:Hide()
        end
        local rep = RepText(id)
        if rep then
            Place(detail.rep, "|cffffd100Reputation:|r " .. rep, 12)
        else
            detail.rep:Hide()
        end

        -- The whole chain, each part clickable
        for _, p in ipairs(detail.parts) do p:Hide() end
        if ids then
            Place(detail.partsHead, "Quest chain", 4)
            for k, cid in ipairs(ids) do
                local p = detail.parts[k]
                if not p then break end
                local state = Done(cid) and "done" or Active(cid) and "log" or (cid == id and "available") or "locked"
                p.icon:SetTexture(ICON[state])
                p.icon:SetDesaturated(state == "locked")
                local partRec = ns.QuestRecord(cid, self.opts and self.opts.mapID)
                p.text:SetText(("%d. %s%s"):format(k, LevelTag({ level = partRec[3], rec = partRec }), names[k]))
                -- what this step is to you, on the right
                local label, lr, lg, lb
                if state == "done" then label, lr, lg, lb = "Done", 0.45, 0.75, 0.45
                elseif state == "log" then label, lr, lg, lb = "In log", 0.4, 0.8, 1
                elseif cid == id then label, lr, lg, lb = "This quest", 1, 0.82, 0
                elseif ns.NeedsDungeon(ns.DungeonRecord and ns.DungeonRecord(cid) or partRec) then label, lr, lg, lb = "Dungeon quest", 1, 0.82, 0
                else label, lr, lg, lb = "Required", 0.7, 0.7, 0.7 end
                p.label:SetText(label)
                p.label:SetTextColor(lr, lg, lb)
                if cid == id then p.text:SetTextColor(1, 0.82, 0)
                elseif state == "done" then p.text:SetTextColor(0.45, 0.75, 0.45)
                else p.text:SetTextColor(0.8, 0.8, 0.8) end
                p.step = { id = cid, name = names[k], rec = partRec, level = partRec[3] }
                p:ClearAllPoints()
                p:SetPoint("TOPLEFT", 6, y)
                p:SetPoint("RIGHT", body, "RIGHT", -6, 0)
                p:Show()
                y = y - 21
            end
        else
            detail.partsHead:Hide()
        end
        body:SetHeight(-y + 20)
        ns.FitScrollBar(scroll, -y + 20)
        if not keepScroll and scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
    end

    return L
end
