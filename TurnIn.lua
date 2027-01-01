local addonName, ns = ...
local stats = ns.stats

local TurnIn = {}
ns.TurnIn = TurnIn

-- The quest database is read through its versioned entry point; 8 is the
-- contract this file was written against.
local CONTRACT = 8
local lib
local function Database()
    if lib == nil then
        lib = false
        if type(GetLibQuestieDB) == "function" then
            local ok, got = pcall(GetLibQuestieDB, CONTRACT, addonName)
            if ok and got and got.Quest and got.Npc then
                lib = got
            end
        end
    end
    return lib or nil
end

local areaToMap
local function MapForArea(areaID)
    if areaToMap == nil then
        areaToMap = false
        local db = Database()
        local zones = db and db.Support and db.Support.Get and db.Support.Get("ZoneDB")
        local raw = zones and zones.private and zones.private.areaIdToUiMapId
        -- The table ships as source text, loaded on first use.
        if type(raw) == "string" then
            local chunk = loadstring(raw)
            local ok, t = pcall(chunk or error)
            raw = ok and t or nil
        end
        if type(raw) == "table" then
            areaToMap = raw
        end
    end
    return areaToMap and areaToMap[areaID] or nil
end

local function Get(entity, id, key)
    local ok, v = pcall(entity.Get, id, key)
    if ok then
        return v
    end
end

-- The quest's finisher from the database: name and every spawn as
-- { mapID, x, y } with x, y from 0 to 1.
local function Finisher(questID)
    local db = Database()
    if not db then
        return nil
    end
    local by = Get(db.Quest, questID, "finishedBy")
    if type(by) ~= "table" then
        return nil
    end
    local npcs, objects = by[1], by[2]
    local entity, id
    if type(npcs) == "table" and npcs[1] then
        entity, id = db.Npc, npcs[1]
    elseif type(objects) == "table" and objects[1] and db.Object then
        entity, id = db.Object, objects[1]
    end
    if not id then
        return nil
    end
    local found = { name = Get(entity, id, "name"), spots = {} }
    local spawns = Get(entity, id, "spawns")
    if type(spawns) == "table" then
        for areaID, list in pairs(spawns) do
            local mapID = MapForArea(areaID)
            if mapID and mapID > 0 and type(list) == "table" then
                for _, xy in ipairs(list) do
                    if type(xy) == "table" and type(xy[1]) == "number" and xy[1] >= 0 then
                        found.spots[#found.spots + 1] = { mapID = mapID, x = xy[1] / 100, y = xy[2] / 100 }
                    end
                end
            end
        end
    end
    return found
end

local function NativeSpot(questID)
    local mapID = GetQuestUiMapID and GetQuestUiMapID(questID)
    if not (mapID and mapID > 0) then
        return nil
    end
    for _, poi in ipairs(C_QuestLog.GetQuestsOnMap(mapID) or {}) do
        if poi.questID == questID and poi.x and poi.y then
            return { mapID = mapID, x = poi.x, y = poi.y }, mapID
        end
    end
    return nil, mapID
end

local cache = {}

-- Where a completed quest is handed in, or nil when nothing knows.
-- The game's own map spot comes first; the database names the finisher and
-- fills the spot when the game has none.
function TurnIn.Find(questID)
    if cache[questID] ~= nil then
        return cache[questID] or nil
    end
    local spot, questMap = NativeSpot(questID)
    local finisher = Finisher(questID)
    if not spot and finisher and #finisher.spots > 0 then
        spot = finisher.spots[1]
        for _, s in ipairs(finisher.spots) do
            if s.mapID == questMap then
                spot = s
                break
            end
        end
    end
    local found = false
    if spot then
        local map = C_Map.GetMapInfo(spot.mapID)
        found = {
            mapID = spot.mapID,
            x = spot.x,
            y = spot.y,
            zone = map and map.name or "",
            npc = finisher and finisher.name or nil,
        }
    end
    cache[questID] = found
    return found or nil
end

-- indent: put before the later lines, so they line up under the first's text.
-- Coordinates stays the last line: only it takes the waypoint click.
local SUB = "   "
function TurnIn.Text(found, indent)
    local pad = (indent or "") .. SUB
    local lines = { "Turn In:", pad .. "Zone: " .. found.zone }
    if found.npc then
        lines[#lines + 1] = pad .. "NPC: " .. found.npc
    end
    lines[#lines + 1] = ("%sCoordinates: %.1f, %.1f"):format(pad, found.x * 100, found.y * 100)
    return table.concat(lines, "\n")
end

-- Puts a click area over the last line of fs. A long zone or NPC name can
-- wrap, so the line height comes from the font when the client says it.
function TurnIn.PlaceOnLastLine(h, fs)
    local full = fs:GetStringHeight()
    local one = fs.GetLineHeight and fs:GetLineHeight()
    if not one or one <= 0 then
        local _, breaks = (fs:GetText() or ""):gsub("\n", "")
        one = full / (breaks + 1)
    end
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", fs, "TOPLEFT", 0, one - full)
    h:SetPoint("TOPRIGHT", fs, "TOPRIGHT", 0, one - full)
    h:SetHeight(one)
end

function TurnIn.Shows(where)
    local db = ns.db
    return db.showTurnIn and (db.turnInWhere == "both" or db.turnInWhere == where)
end

function TurnIn.Tooltip(owner, found, title, questID)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title or "", 1, 0.82, 0)
    if found.npc then
        GameTooltip:AddLine(found.npc, 1, 1, 1)
    end
    GameTooltip:AddLine(("%s  %.1f, %.1f"):format(found.zone, found.x * 100, found.y * 100), 1, 1, 1)
    local route = questID and C_QuestLog.GetNextWaypointText and C_QuestLog.GetNextWaypointText(questID)
    if route and route ~= "" then
        GameTooltip:AddLine("Route: " .. route, 0.8, 0.8, 0.8, true)
    end
    GameTooltip:AddLine("Click: set a waypoint", 0.5, 0.8, 1)
    GameTooltip:Show()
end

function TurnIn.SetWaypoint(found, title)
    if not (C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(found.mapID)) then
        UIErrorsFrame:AddMessage("The game can't place a waypoint on that map.", 1, 0.1, 0.1)
        return
    end
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(found.mapID, found.x, found.y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end
    stats.waypoints = (stats.waypoints or 0) + 1
    if TomTom and TomTom.AddWaypoint then
        pcall(
            TomTom.AddWaypoint,
            TomTom,
            found.mapID,
            found.x,
            found.y,
            { title = found.npc or title, from = "Ducks in a Row" }
        )
    end
end

-- Ducks in a Row's own click areas over the turn-in lines; the game's rows only
-- get new text and height through their methods.
local hits = {}
local used = 0

local function Hit(i)
    local h = hits[i]
    if h then
        return h
    end
    h = CreateFrame("Button", nil, QuestScrollFrame.Contents)
    h:RegisterForClicks("LeftButtonUp")
    h:SetScript("OnClick", function(self)
        TurnIn.SetWaypoint(self.found, self.title)
    end)
    h:SetScript("OnEnter", function(self)
        TurnIn.Tooltip(self, self.found, self.title, self.questID)
    end)
    h:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    local glow = h:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints()
    glow:SetColorTexture(1, 0.82, 0, 0.12)
    hits[i] = h
    return h
end

function TurnIn.Clear()
    for i = 1, used do
        hits[i]:Hide()
    end
    used = 0
end
ns.TurnInClear = TurnIn.Clear

-- Rewrites the turn-in line of each completed quest among rows. Returns true
-- when a row grew, so the caller re-spaces the rows below it.
function TurnIn.Apply(rows)
    if not TurnIn.Shows("log") then
        return false
    end
    local scroll = QuestScrollFrame
    if not (scroll and scroll.objectiveFramePool) then
        return false
    end
    local lineOf = {}
    for obj in scroll.objectiveFramePool:EnumerateActive() do
        if obj.questID then
            lineOf[obj.questID] = lineOf[obj.questID] == nil and obj or false
        end
    end
    local grew = false
    for _, row in ipairs(rows) do
        local id = row.questID
        local line = id and lineOf[id]
        if line and line.Text and C_QuestLog.IsComplete(id) then
            local found = TurnIn.Find(id)
            if found then
                local before = line:GetHeight()
                line.Text:SetText(TurnIn.Text(found))
                local after = line.Text:GetStringHeight()
                if after ~= before then
                    line:SetHeight(after)
                    row:SetHeight(row:GetHeight() + after - before)
                    grew = true
                end
                used = used + 1
                local h = Hit(used)
                h.found, h.title, h.questID = found, row.info and row.info.title, id
                TurnIn.PlaceOnLastLine(h, line.Text)
                h:SetFrameLevel(row:GetFrameLevel() + 5)
                h:Show()
            end
        end
    end
    return grew
end
ns.TurnInApply = TurnIn.Apply

-- A quest that leaves the log may come back with another finisher.
local events = CreateFrame("Frame")
events:RegisterEvent("QUEST_REMOVED")
events:RegisterEvent("QUEST_ACCEPTED")
events:SetScript("OnEvent", function(_, _, questID)
    if questID then
        cache[questID] = nil
    end
end)

-- What every source gives for each completed quest, for checking a client.
function TurnIn.Probe()
    local p = function(...)
        print("|cffe6b85cDucks in a Row|r", ...)
    end
    local db = Database()
    p("quest database:", db and "loaded" or "not loaded")
    local n = 0
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader and info.questID and C_QuestLog.IsComplete(info.questID) then
            n = n + 1
            local id = info.questID
            local spot, questMap = NativeSpot(id)
            p(
                ("%s (%d): quest map %s, game spot %s"):format(
                    info.title or "?",
                    id,
                    tostring(questMap),
                    spot and ("%.1f, %.1f"):format(spot.x * 100, spot.y * 100) or "none"
                )
            )
            local wm, wx, wy = C_QuestLog.GetNextWaypoint(id)
            local wt = C_QuestLog.GetNextWaypointText(id)
            p(
                "   next waypoint:",
                wm and ("%s %.1f, %.1f"):format(wm, wx * 100, wy * 100) or "none",
                wt and ("(" .. wt .. ")") or ""
            )
            p("   game's line:", GetQuestLogCompletionText(i) or "none")
            local f = Finisher(id)
            p("   database:", f and (tostring(f.name) .. ", " .. #f.spots .. " spot(s)") or "none")
            cache[id] = nil
            local found = TurnIn.Find(id)
            p("   shown:", found and TurnIn.Text(found):gsub("\n", " / ") or "the game's line")
        end
    end
    if n == 0 then
        p("no completed quests in the log")
    end
end
