-- "Where to level" tab: zones ranked by how many quests you can pick up right
-- now (no grey or red ones), from QuestLite's bundled quest giver data.
-- Click a zone to open it on the world map.

local ADDON, ns = ...
local MAX_ROWS = 24 -- pool; how many show depends on the window size
local offset = 0
local panel

local function ZoneName(mapID)
    local info = C_Map.GetMapInfo(mapID)
    return info and info.name or ("Map " .. mapID)
end

local function OpenMap(mapID)
    if not (WorldMapFrame and WorldMapFrame:IsShown()) then
        if ToggleWorldMap then ToggleWorldMap() elseif WorldMapFrame then ShowUIPanel(WorldMapFrame) end
    end
    if WorldMapFrame and WorldMapFrame.SetMapID then WorldMapFrame:SetMapID(mapID) end
end

local function Build(parent)
    -- root holds the zone list and the zone page, so switching tabs hides both
    local root = CreateFrame("Frame", nil, parent)
    root:SetAllPoints()
    panel = CreateFrame("Frame", nil, root)
    panel:SetAllPoints()

    panel.heading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    panel.heading:SetPoint("TOPLEFT", 16, -14)
    panel.heading:SetText("Where to level")
    panel.sub = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.sub:SetPoint("TOPLEFT", panel.heading, "BOTTOMLEFT", 0, -4)
    panel.sub:SetPoint("RIGHT", -150, 0)
    panel.sub:SetJustifyH("LEFT")
    panel.sub:SetTextColor(0.75, 0.75, 0.75)
    local near = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    near:SetSize(130, 24)
    near:SetPoint("TOPRIGHT", -14, -12)
    near:SetText("Quests near me")
    near:SetScript("OnClick", function() ns.ShowNearPage() end)
    near:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Quests near me", 1, 1, 1)
        GameTooltip:AddLine(("Quests you can pick up within %d yards, nearest first."):format(ns.NEAR_RANGE or 500), 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    near:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- column titles, like Blizzard's list headers
    local function Col(text, x, justify)
        local fs = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", x, -58)
        fs:SetText(text)
        if justify then fs:SetJustifyH(justify) end
        return fs
    end
    Col("Zone", 24)
    Col("Quest levels", 330)
    local ch = Col("Chains", 0)
    ch:ClearAllPoints()
    ch:SetPoint("TOPRIGHT", -146, -58)
    local q = Col("Quests", 0)
    q:ClearAllPoints()
    q:SetPoint("TOPRIGHT", -64, -58)
    local line = panel:CreateTexture(nil, "ARTWORK")
    line:SetAtlas("Options_HorizontalDivider", true)
    line:SetPoint("TOPLEFT", 14, -72)
    line:SetPoint("TOPRIGHT", -14, -72)

    panel.rows = {}
    for i = 1, MAX_ROWS do
        local r = CreateFrame("Button", nil, panel)
        r:SetHeight(36)
        r:SetPoint("TOPLEFT", 14, -78 - (i - 1) * 37)
        r:SetPoint("TOPRIGHT", -14, -78 - (i - 1) * 37)
        r:SetHighlightAtlas("Options_List_Active", "ADD")
        if i % 2 == 0 then
            local stripe = r:CreateTexture(nil, "BACKGROUND")
            stripe:SetAllPoints()
            stripe:SetColorTexture(1, 1, 1, 0.03)
        end
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        r.name:SetPoint("TOPLEFT", 10, -4)
        r.name:SetWidth(300)
        r.name:SetJustifyH("LEFT")
        r.sub = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 8, -3)
        r.sub:SetPoint("RIGHT", -44, 0)
        r.sub:SetJustifyH("LEFT")
        r.levels = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.levels:SetPoint("TOPLEFT", 316, -4)
        r.chains = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.chains:SetPoint("TOPRIGHT", -148, -4)
        r.count = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.count:SetPoint("TOPRIGHT", -50, -4)
        -- map button: opens the world map on this zone (no pin)
        r.mapBtn = CreateFrame("Button", nil, r)
        r.mapBtn:SetSize(26, 26)
        r.mapBtn:SetPoint("RIGHT", -8, 0)
        r.mapBtn.icon = r.mapBtn:CreateTexture(nil, "ARTWORK")
        r.mapBtn.icon:SetAllPoints()
        r.mapBtn.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
        r.mapBtn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.mapBtn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        r.mapBtn.row = r
        r.mapBtn:SetScript("OnClick", function(self) if self.row.mapID then OpenMap(self.row.mapID) end end)
        r.mapBtn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Show on map", 1, 1, 1)
            GameTooltip:AddLine("Opens the world map on this zone", 0.75, 0.75, 0.75)
            GameTooltip:Show()
        end)
        r.mapBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self) if self.zone then ns.ShowZonePage(self.zone) end end)
        r:SetScript("OnEnter", function(self)
            if not self.zone then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(ZoneName(self.mapID), 1, 1, 1)
            for _, c in ipairs(self.zone.chainList or {}) do
                local tags = {}
                if c.attune then tags[#tags + 1] = "|cffff8040attunement: " .. c.attune .. "|r" end
                if #c.dungeons > 0 then tags[#tags + 1] = "|cff66ccffleads to " .. table.concat(c.dungeons, ", ") .. " quests|r" end
                GameTooltip:AddLine(("Chain: %s (%d parts)%s"):format(c.first, c.total, #tags > 0 and ("  " .. table.concat(tags, "  ")) or ""), 1, 0.82, 0, true)
            end
            GameTooltip:AddLine("Click to see its quests", 0.75, 0.75, 0.75)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        panel.rows[i] = r
    end
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(_, delta)
        offset = math.max(0, offset - delta)
        ns.TabPanels.where.Refresh()
    end)

    panel.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    panel.empty:SetPoint("TOP", 0, -140)
    panel.empty:SetWidth(420)
    panel.empty:SetText("No quests found for you right now. Turn on Trivial Quests tracking on the minimap to include grey ones.")

    panel.note = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.note:SetPoint("BOTTOMLEFT", 16, 6)
    panel.note:SetText("Counts quest givers QuestLite knows about. Quests Forever added recently may be missing.")
    return root
end

-- Chains you can start in a zone, and where they lead.
local function ZoneChains(z)
    local list, seen = {}, {}
    for _, id in ipairs(z.ids or {}) do
        local ci = ns.ChainIndex and ns.ChainIndex(id)
        local ids, names = ns.ChainQuests(ci)
        if ids and #ids >= 2 and not seen[ci] then
            seen[ci] = true
            list[#list + 1] = { first = names[1], total = #ids, attune = ns.ChainAttunement(ci), dungeons = ns.ChainDungeons(ci) }
        end
    end
    table.sort(list, function(a, b)
        local wa = (a.attune and 2 or 0) + (#a.dungeons > 0 and 1 or 0)
        local wb = (b.attune and 2 or 0) + (#b.dungeons > 0 and 1 or 0)
        if wa ~= wb then return wa > wb end
        return a.first < b.first
    end)
    return list
end

local function Summary(list)
    local dungeon, attune, dnames, anames = 0, 0, {}, {}
    for _, c in ipairs(list) do
        if #c.dungeons > 0 then
            dungeon = dungeon + 1
            for _, n in ipairs(c.dungeons) do if not tContains(dnames, n) then dnames[#dnames + 1] = n end end
        end
        if c.attune then
            attune = attune + 1
            if not tContains(anames, c.attune) then anames[#anames + 1] = c.attune end
        end
    end
    local parts = {}
    if dungeon > 0 then parts[#parts + 1] = ("|cff66ccff%d %s to dungeon quests (%s)|r"):format(dungeon, dungeon == 1 and "leads" or "lead", table.concat(dnames, ", ")) end
    if attune > 0 then parts[#parts + 1] = ("|cffff8040attunement: %s|r"):format(table.concat(anames, ", ")) end
    return table.concat(parts, "   ")
end

local function Refresh()
    local zones = ns.AvailableByZone and ns.AvailableByZone() or {}
    local here = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    panel.sub:SetText(("Zones with the most quests you can pick up now at level %d (no grey or red quests). Hover a zone for its quest chains."):format(UnitLevel("player") or 0))
    panel.empty:SetShown(#zones == 0)
    local ROWS = math.max(3, math.floor(((panel:GetHeight() or 470) - 78 - 24) / 37))
    offset = math.min(offset, math.max(0, #zones - ROWS))
    local more = #zones > ROWS and ("Zones %d-%d of %d, scroll for more.  "):format(offset + 1, math.min(#zones, offset + ROWS), #zones) or ""
    panel.note:SetText(more .. "Counts quest givers QuestLite knows about; quests Forever added recently may be missing.")
    for i, r in ipairs(panel.rows) do
        local z = i <= ROWS and zones[i + offset]
        if z then
            r.mapID, r.zone = z.mapID, z
            z.chainList = ZoneChains(z)
            r.name:SetText(ZoneName(z.mapID) .. (z.mapID == here and "  |cff66ff66(you are here)|r" or ""))
            local c = ns.DifficultyColor({ level = z.max })
            r.levels:SetText(z.min <= z.max and (z.min == z.max and tostring(z.min) or (z.min .. " - " .. z.max)) or "")
            r.levels:SetTextColor(c.r, c.g, c.b)
            r.chains:SetText(#z.chainList > 0 and #z.chainList or "")
            r.count:SetText(z.count)
            local summary = Summary(z.chainList)
            r.sub:SetText(summary ~= "" and summary or "|cff999999" .. (#z.chainList > 0 and "no dungeon or attunement chains" or "no quest chains") .. "|r")
            r:Show()
        else
            r.mapID, r.zone = nil, nil
            r:Hide()
        end
    end
end

---------------------------------------------------------------------------
-- Zone page: the zone's quests you can pick up, as chain cards
---------------------------------------------------------------------------
local zonePage, zoneList, currentZone
local function BuildZonePage()
    zonePage = CreateFrame("Frame", nil, panel:GetParent())
    zonePage:SetAllPoints()
    zonePage:Hide()
    local back = CreateFrame("Button", nil, zonePage, "UIPanelButtonTemplate")
    back:SetSize(90, 22)
    back:SetPoint("TOPLEFT", 12, -10)
    back:SetText("< All zones")
    back:SetScript("OnClick", function()
        zonePage:Hide()
        panel:Show()
        currentZone = nil
        ns.TabPanels.where.Refresh()
    end)
    zonePage.mapBtn = CreateFrame("Button", nil, zonePage, "UIPanelButtonTemplate")
    zonePage.mapBtn:SetSize(110, 22)
    zonePage.mapBtn:SetPoint("TOPRIGHT", -12, -10)
    zonePage.mapBtn:SetText("Show on map")
    zonePage.mapBtn:SetScript("OnClick", function() if currentZone then OpenMap(currentZone.mapID) end end)
    zonePage.title = zonePage:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    zonePage.title:SetPoint("TOPLEFT", back, "BOTTOMLEFT", 4, -10)
    zonePage.sub = zonePage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    zonePage.sub:SetPoint("TOPLEFT", zonePage.title, "BOTTOMLEFT", 0, -4)
    zonePage.sub:SetPoint("RIGHT", -12, 0)
    zonePage.sub:SetJustifyH("LEFT")
    zonePage.sub:SetTextColor(0.75, 0.75, 0.75)
    local line = zonePage:CreateTexture(nil, "ARTWORK")
    line:SetAtlas("Options_HorizontalDivider", true)
    line:SetPoint("TOPLEFT", 8, -84)
    line:SetPoint("TOPRIGHT", -8, -84)
    local holder = CreateFrame("Frame", nil, zonePage)
    holder:SetPoint("TOPLEFT", 12, -90)
    holder:SetPoint("BOTTOMRIGHT", -12, 4)
    zoneList = ns.NewQuestList(holder, 0)
end

function ns.ShowZonePage(z)
    if not zonePage then BuildZonePage() end
    currentZone = z
    panel:Hide()
    zonePage:Show()
    zonePage.title:SetText(ZoneName(z.mapID))
    local summary = z.chainList and Summary(z.chainList) or ""
    zonePage.sub:SetText(("%d quests you can pick up now, levels %d-%d%s. Click a chain to open it, a quest for its details. + = group content.")
        :format(z.count, z.min, z.max, summary ~= "" and (". " .. summary) or ""))
    local records = {}
    for _, id in ipairs(z.ids or {}) do records[#records + 1] = ns.QuestRecord(id, z.mapID) end
    zoneList:SetRecords(records, "No quests to pick up here right now.", { mapID = z.mapID })
end

---------------------------------------------------------------------------
-- Quests near me: pickups within NEAR_RANGE yards, nearest first
---------------------------------------------------------------------------
ns.NEAR_RANGE = 500
local HBD = LibStub and LibStub("HereBeDragons-2.0", true)

-- { {rec, dist}, ... } nearest first; nil, reason when your position isn't known
function ns.QuestsNearMe(range)
    range = range or ns.NEAR_RANGE
    if not HBD then return nil, "no map library" end
    local px, py, mapID = HBD:GetPlayerZonePosition()
    if not (px and mapID) then return nil, "QuestLite can't tell where you are right now" end
    local w, h = HBD:GetZoneSize(mapID)
    if not (w and h and w > 0) then return nil, "this zone has no size the game can give" end
    local D = ns.StartsData
    local out, seen = {}, {}
    local list = D and D.Starts and D.Starts[mapID] or {}
    for i = 1, #list, 3 do
        local qid, x, y = list[i], list[i + 1] / 1000, list[i + 2] / 1000
        local dx, dy = (x - px) * w, (y - py) * h
        local d = math.sqrt(dx * dx + dy * dy)
        if d <= range and (not seen[qid] or d < seen[qid].dist) then
            local ok, trivial = ns.QuestAvailability(qid)
            if ok and not trivial then
                local base = ns.QuestRecord(qid, mapID)
                local rec = { unpack(base, 1, 11) } -- a copy: this spot, the near one
                rec.dungeon = base.dungeon
                rec[6], rec[7], rec[8] = mapID, list[i + 1], list[i + 2]
                if seen[qid] then seen[qid].rec, seen[qid].dist = rec, d
                else
                    seen[qid] = { rec = rec, dist = d }
                    out[#out + 1] = seen[qid]
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.dist < b.dist end)
    return out, mapID
end

function ns.ShowNearPage()
    if not zonePage then BuildZonePage() end
    local list, mapID = ns.QuestsNearMe()
    currentZone = mapID and type(mapID) == "number" and { mapID = mapID } or nil
    panel:Hide()
    zonePage:Show()
    zonePage.title:SetText(("Quests near you (%d yd)"):format(ns.NEAR_RANGE))
    local dist, records = {}, {}
    for _, e in ipairs(list or {}) do
        records[#records + 1] = e.rec
        dist[e.rec[1]] = e.dist
    end
    zonePage.sub:SetText(list and (#records > 0 and ("%d quests you can pick up around you, nearest first. Click a chain to open it, a quest for its details."):format(#records)
        or "") or ("|cffff6060%s.|r"):format(tostring(mapID)))
    local function Near(card)
        local best
        for _, st in ipairs(card.steps) do
            local d = dist[st.id]
            if d and (not best or d < best) then best = d end
        end
        return best
    end
    zoneList:SetRecords(records, "Nothing to pick up within " .. ns.NEAR_RANGE .. " yards. Try a zone from the list instead.", {
        mapID = currentZone and currentZone.mapID,
        sectionOf = function(card) return Near(card) or 99999 end,
        note = function(id)
            local d = dist[id]
            local other = ns.DefaultQuestNote and ns.DefaultQuestNote(id)
            local yards = d and ("|cff88ccff%d yd|r"):format(math.floor(d + 0.5)) or nil
            if yards and other then return yards .. "  " .. other end
            return yards or other
        end,
    })
end

ns.TabPanels = ns.TabPanels or {}
ns.TabPanels.where = { title = "Where to Level", Build = Build, Refresh = function()
    if zonePage and zonePage:IsShown() then
        ns.Safe("zone page", function() zoneList:Render() end)
    else
        ns.Safe("where to level", Refresh)
    end
end }

function ns.ShowNextZone() ns.ShowWindow("where") end
