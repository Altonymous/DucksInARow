local addonName, ns = ...
local Order = ns.Order

local DEFAULTS = {
    order = "steady",
    holdHeaders = true,
    expandTracked = true,
    trackedFirst = true,
    showTurnIn = true,
    turnInWhere = "both",
    shareTurnIn = true,
}
local ORDER_NAMES = { steady = "Steady", alpha = "Alphabetical", game = "Game's own" }
ns.ORDER_NAMES = ORDER_NAMES

-- Saved per character so the counts outlive a /reload.
local COUNTERS = {
    passes = 0,
    moved = 0,
    lastSkip = "none yet",
    resets = 0,
    headerFixes = 0,
    lastFixSkip = "none yet",
    zonesOpened = 0,
    tracked = 0,
    untracked = 0,
    capped = 0,
    dropAsked = 0,
    dropped = 0,
    lastDrop = "none yet",
    waypoints = 0,
    trackerPasses = 0,
}

local db, chardb
local state = Order.NewState()
local hooked = {}
local stats = {}
for k, v in pairs(COUNTERS) do
    stats[k] = v
end
ns.stats = stats

-- QuestMapFrame.lua's gap above a row in a plain zone section, by the type
-- of the row before it and its own (QuestLogQuests_UpdateButtonSpacing):
-- GAP[before][row]. A moved row takes the gap of its new neighbour.
local GAP = {
    Header = { Header = 6, Quest = 2 },
    Quest = { Header = 4, Quest = -3 },
}

local function TypeName(row)
    local t = row.GetButtonType and row:GetButtonType()
    if not (t and QuestLogButtonTypes) then
        return nil
    end
    if t == QuestLogButtonTypes.Header then
        return "Header"
    end
    if t == QuestLogButtonTypes.Quest then
        return "Quest"
    end
    return nil
end

local function ReadLog()
    local entries, headers = {}, {}
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info then
            entries[#entries + 1] = { isHeader = info.isHeader, title = info.title, questID = info.questID }
            if info.isHeader and info.title then
                headers[#headers + 1] =
                    { title = info.title, isCollapsed = info.isCollapsed and true or false, index = i }
            end
        end
    end
    return entries, headers
end

local function Skip(reason)
    stats.lastSkip = reason
end

-- Only rows after the separator (the plain zones) move: campaign rows and the
-- zone story header above it keep the game's place. Rows are moved with
-- SetPoint alone, never by writing layoutIndex or any other key on the
-- game's frames, since the World Map refresh reads those from secure code.
local function Reanchor(contents)
    stats.passes = stats.passes + 1
    local scroll = QuestScrollFrame
    local sep = contents and contents.Separator
    if not (scroll and scroll.headerFramePool and scroll.titleFramePool and sep and sep.layoutIndex) then
        return Skip("quest log frames not found")
    end
    if ns.TurnInClear then
        ns.TurnInClear()
    end
    local rows = {}
    for _, pool in ipairs({ scroll.headerFramePool, scroll.titleFramePool }) do
        for row in pool:EnumerateActive() do
            if row:IsShown() and row.layoutIndex and row.layoutIndex > sep.layoutIndex then
                rows[#rows + 1] = row
            end
        end
    end
    if #rows < 2 then
        return Skip("fewer than two rows")
    end
    table.sort(rows, function(a, b)
        return a.layoutIndex < b.layoutIndex
    end)
    for i, row in ipairs(rows) do
        if not TypeName(row) then
            return Skip("a row that is not a zone or quest")
        end
        if i > 1 and row.layoutIndex ~= rows[i - 1].layoutIndex + 1 then
            return Skip("another frame between the rows")
        end
    end

    -- Each row's top, walked as VerticalLayoutMixin walks them, from the
    -- first row's place: the first row takes that slot's gap, later rows the
    -- gap of their new neighbour.
    local spacing = contents.spacing or 0
    local _, _, _, _, firstY = rows[1]:GetPoint(1)
    local function Tops(list, gapOf)
        local tops, top = {}, -(firstY or 0)
        for i, row in ipairs(list) do
            local _, _, pad, bottomPad = contents:GetChildPadding(row)
            if i > 1 then
                top = top + gapOf(list[i - 1], row, pad)
            end
            tops[i] = top
            local _, h = contents:GetChildSize(row)
            top = top + h + bottomPad + spacing
        end
        return tops, top
    end
    -- Measured before a turn-in line can make a row taller.
    local _, oldBottom = Tops(rows, function(_, _, pad)
        return pad
    end)
    local grew = ns.TurnInApply and ns.TurnInApply(rows) or false

    local ordered = rows
    if not (db.order == "game" and not db.trackedFirst) then
        local blocks, block = {}, nil
        local first = db.trackedFirst and {} or nil
        for _, row in ipairs(rows) do
            if TypeName(row) == "Header" then
                local info = row.questLogIndex and C_QuestLog.GetInfo(row.questLogIndex)
                block = { title = info and info.title or "", header = row, quests = {} }
                blocks[#blocks + 1] = block
            else
                if not block then
                    block = { title = "", quests = {} }
                    blocks[#blocks + 1] = block
                end
                local title = row.info and row.info.title
                block.quests[#block.quests + 1] = { questID = row.questID, title = title, row = row }
                if first and row.questID and C_QuestLog.GetQuestWatchType(row.questID) ~= nil then
                    first[row.questID] = true
                end
            end
        end
        Order.Observe(state, (ReadLog()))
        ordered = Order.Arrange(state, db.order, blocks, first)
    end
    local same = true
    for i, row in ipairs(ordered) do
        if row ~= rows[i] then
            same = false
            break
        end
    end
    if same and not grew then
        return Skip(db.order == "game" and not db.trackedFirst and "order is Game's own" or "already in order")
    end

    local tops, newBottom = Tops(ordered, function(prev, row)
        return GAP[TypeName(prev)][TypeName(row)]
    end)
    local x = {}
    for _, row in ipairs(rows) do
        local _, _, _, px = row:GetPoint(1)
        x[row] = px or 0
    end
    for i, row in ipairs(ordered) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", contents, "TOPLEFT", x[row], -tops[i])
    end
    if newBottom ~= oldBottom then
        contents:SetHeight(contents:GetHeight() + newBottom - oldBottom)
    end
    if not same then
        stats.moved = stats.moved + 1
    end
    Skip(same and "none: rows re-spaced for turn-in lines" or "none: rows moved")
end

local function SaveHeaders()
    if not db.holdHeaders then
        return
    end
    local _, headers = ReadLog()
    for _, h in ipairs(headers) do
        chardb.headers[h.title] = h.isCollapsed
    end
end

-- Runs right after the game's own reset of the headers (QuestMapFrame_ResetFilters,
-- each time the map's quest log refreshes), so the redraw that follows already
-- shows the headers as the player left them.
local function RestoreHeaders()
    stats.resets = stats.resets + 1
    if not db.holdHeaders then
        stats.lastFixSkip = "setting off"
        return
    end
    local _, headers = ReadLog()
    local fixes = Order.HeaderFixes(chardb.headers, headers)
    if #fixes == 0 then
        stats.lastFixSkip = "nothing to change"
        return
    end
    for _, fix in ipairs(fixes) do
        -- Indexes are found again for each fix: a collapse may renumber the log.
        local _, now = ReadLog()
        for _, h in ipairs(now) do
            if h.title == fix.title and h.isCollapsed ~= fix.collapse then
                if fix.collapse then
                    CollapseQuestHeader(h.index)
                else
                    ExpandQuestHeader(h.index)
                end
                stats.headerFixes = stats.headerFixes + 1
                break
            end
        end
    end
    stats.lastFixSkip = "none: headers restored"
end

ns.SaveHeaders = SaveHeaders

-- Opened a frame later, not inside the watch event: a bulk track or the
-- game's header Track all is still walking the log by index then.
local toOpen = {}
local function OpenTrackedZones()
    for questID in pairs(toOpen) do
        toOpen[questID] = nil
        local index = C_QuestLog.GetHeaderIndexForQuest and C_QuestLog.GetHeaderIndexForQuest(questID)
        local info = index and C_QuestLog.GetInfo(index)
        if info and info.isHeader and info.isCollapsed then
            ExpandQuestHeader(index)
            stats.zonesOpened = stats.zonesOpened + 1
        end
    end
end

local function OnWatchChanged(questID, added)
    if not (db.expandTracked and questID and added) then
        return
    end
    if next(toOpen) == nil then
        C_Timer.After(0, OpenTrackedZones)
    end
    toOpen[questID] = true
end

local function Install()
    local contents = QuestScrollFrame and QuestScrollFrame.Contents
    if contents and contents.Layout and not hooked.layout then
        hooksecurefunc(contents, "Layout", Reanchor)
        hooked.layout = true
    end
    if ns.InstallBulk then
        ns.InstallBulk()
    end
    if ns.InstallTracker then
        ns.InstallTracker()
    end
    if QuestMapFrame_ResetFilters and not hooked.reset then
        hooksecurefunc("QuestMapFrame_ResetFilters", RestoreHeaders)
        hooked.reset = true
    end
end

local function Debug()
    local p = function(...)
        print("|cffe6b85cDucks in a Row|r", ...)
    end
    p("order:", ORDER_NAMES[db.order] or tostring(db.order), " keep headers:", tostring(db.holdHeaders))
    p("tracked first:", tostring(db.trackedFirst), " open zones on track:", tostring(db.expandTracked))
    p("hooks: layout", tostring(hooked.layout or false), " header reset", tostring(hooked.reset or false))
    p("counts since", stats.since or "?", "(/ducks debug reset zeroes them)")
    p("passes:", stats.passes, " rows moved:", stats.moved, " last skip:", stats.lastSkip)
    p("header resets seen:", stats.resets, " headers restored:", stats.headerFixes, " last:", stats.lastFixSkip)
    p("zones held:", #state.headers, " zones opened on track:", stats.zonesOpened)
    local b = ns.bulkMenus
    if b then
        p("menus: gear", tostring(b.gear), " header", tostring(b.header))
    end
    p("tracked:", stats.tracked, " untracked:", stats.untracked, " over the cap:", stats.capped)
    p("drops asked:", stats.dropAsked, " dropped:", stats.dropped, " last:", stats.lastDrop)
    p("turn-in lines:", tostring(db.showTurnIn), " in:", tostring(db.turnInWhere), " waypoints set:", stats.waypoints)
    p("tracker hook:", tostring(ns.trackerHooked or false), " tracker re-renders:", stats.trackerPasses)
end

local function ResetCounters()
    for k, v in pairs(COUNTERS) do
        stats[k] = v
    end
    stats.since = date("%Y-%m-%d %H:%M")
end

SLASH_DUCKSINAROW1 = "/ducks"
SLASH_DUCKSINAROW2 = "/loglock"
SlashCmdList.DUCKSINAROW = function(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "debug" then
        return Debug()
    end
    if msg == "turnin" then
        return ns.TurnIn and ns.TurnIn.Probe()
    end
    if msg == "debug party" and ns.Party then
        return ns.Party.Debug(function(...)
            print("|cffe6b85cDucks in a Row|r", ...)
        end)
    end
    if msg == "debug reset" then
        ResetCounters()
        return print("|cffe6b85cDucks in a Row|r debug counts reset.")
    end
    local category = ns.optionsCategory
    if category and Settings.OpenToCategory then
        Settings.OpenToCategory(category:GetID())
    else
        Debug()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("QUEST_LOG_UPDATE")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("QUEST_WATCH_LIST_CHANGED")
events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "PLAYER_LOGIN" then
        DucksInARowDB = DucksInARowDB or {}
        DucksInARowCharDB = DucksInARowCharDB or {}
        db, chardb = DucksInARowDB, DucksInARowCharDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then
                db[k] = v
            end
        end
        if not ORDER_NAMES[db.order] then
            db.order = DEFAULTS.order
        end
        chardb.headers = chardb.headers or {}
        -- The live table becomes the saved one, keeping counts from before login.
        local saved = chardb.debug or {}
        for k, v in pairs(stats) do
            if saved[k] == nil then
                saved[k] = v
            end
        end
        if saved.since == nil then
            saved.since = date("%Y-%m-%d %H:%M")
        end
        for k in pairs(stats) do
            stats[k] = nil
        end
        chardb.debug = saved
        setmetatable(stats, { __index = saved, __newindex = saved })
        SaveHeaders()
        Order.Observe(state, (ReadLog()))
        ns.db, ns.chardb = db, chardb
        if ns.Party then
            ns.Party.Init(db)
        end
        if ns.BuildOptions then
            ns.BuildOptions()
        end
        Install()
    elseif event == "ADDON_LOADED" then
        if
            db
            and (arg1 == "Blizzard_UIPanels_Game" or arg1 == "Blizzard_WorldMap" or arg1 == "EllesmereUIQuestTracker")
        then
            Install()
        end
    elseif event == "QUEST_LOG_UPDATE" then
        if db then
            SaveHeaders()
        end
    elseif event == "QUEST_WATCH_LIST_CHANGED" then
        if db then
            OnWatchChanged(arg1, arg2)
        end
    end
end)
