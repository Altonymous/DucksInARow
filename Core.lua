local addonName, ns = ...
local Order = ns.Order

local DEFAULTS = { order = "steady", holdHeaders = true }
local ORDER_NAMES = { steady = "Steady", alpha = "Alphabetical", game = "Game's own" }

local db, chardb
local state = Order.NewState()
local stats = {
    hooked = {}, passes = 0, moved = 0, lastSkip = "none yet",
    resets = 0, headerFixes = 0, lastFixSkip = "none yet",
}

-- QuestMapFrame.lua's gap above a row in a plain zone section, by the type
-- of the row before it and its own (QuestLogQuests_UpdateButtonSpacing):
-- GAP[before][row]. A moved row takes the gap of its new neighbour.
local GAP = {
    Header = { Header = 6, Quest = 2 },
    Quest = { Header = 4, Quest = -3 },
}

local function TypeName(row)
    local t = row.GetButtonType and row:GetButtonType()
    if not (t and QuestLogButtonTypes) then return nil end
    if t == QuestLogButtonTypes.Header then return "Header" end
    if t == QuestLogButtonTypes.Quest then return "Quest" end
    return nil
end

local function ReadLog()
    local entries, headers = {}, {}
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info then
            entries[#entries + 1] = { isHeader = info.isHeader, title = info.title, questID = info.questID }
            if info.isHeader and info.title then
                headers[#headers + 1] = { title = info.title, isCollapsed = info.isCollapsed and true or false, index = i }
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
    if db.order == "game" then return Skip("order is Game's own") end
    local scroll = QuestScrollFrame
    local sep = contents and contents.Separator
    if not (scroll and scroll.headerFramePool and scroll.titleFramePool and sep and sep.layoutIndex) then
        return Skip("quest log frames not found")
    end
    local rows = {}
    for _, pool in ipairs({ scroll.headerFramePool, scroll.titleFramePool }) do
        for row in pool:EnumerateActive() do
            if row:IsShown() and row.layoutIndex and row.layoutIndex > sep.layoutIndex then
                rows[#rows + 1] = row
            end
        end
    end
    if #rows < 2 then return Skip("fewer than two rows") end
    table.sort(rows, function(a, b) return a.layoutIndex < b.layoutIndex end)
    for i, row in ipairs(rows) do
        if not TypeName(row) then return Skip("a row that is not a zone or quest") end
        if i > 1 and row.layoutIndex ~= rows[i - 1].layoutIndex + 1 then
            return Skip("another frame between the rows")
        end
    end

    local blocks, block = {}, nil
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
        end
    end

    Order.Observe(state, (ReadLog()))
    local ordered = Order.Arrange(state, db.order, blocks)
    local same = true
    for i, row in ipairs(ordered) do
        if row ~= rows[i] then same = false; break end
    end
    if same then return Skip("already in order") end

    -- Each row's top, walked as VerticalLayoutMixin walks them, from the
    -- first row's place: the first row takes that slot's gap, later rows the
    -- gap of their new neighbour.
    local spacing = contents.spacing or 0
    local _, _, _, _, firstY = rows[1]:GetPoint(1)
    local function Tops(list, gapOf)
        local tops, top = {}, -(firstY or 0)
        for i, row in ipairs(list) do
            local _, _, pad, bottomPad = contents:GetChildPadding(row)
            if i > 1 then top = top + gapOf(list[i - 1], row, pad) end
            tops[i] = top
            local _, h = contents:GetChildSize(row)
            top = top + h + bottomPad + spacing
        end
        return tops, top
    end
    local _, oldBottom = Tops(rows, function(_, _, pad) return pad end)
    local tops, newBottom = Tops(ordered, function(prev, row) return GAP[TypeName(prev)][TypeName(row)] end)
    local x = {}
    for _, row in ipairs(rows) do
        local _, _, _, px = row:GetPoint(1)
        x[row] = px or 0
    end
    for i, row in ipairs(ordered) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", contents, "TOPLEFT", x[row], -tops[i])
    end
    if newBottom ~= oldBottom then contents:SetHeight(contents:GetHeight() + newBottom - oldBottom) end
    stats.moved = stats.moved + 1
    Skip("none: rows moved")
end

local function SaveHeaders()
    if not db.holdHeaders then return end
    local _, headers = ReadLog()
    for _, h in ipairs(headers) do chardb.headers[h.title] = h.isCollapsed end
end

-- Runs right after the game's own reset of the headers (QuestMapFrame_ResetFilters,
-- each time the map's quest log refreshes), so the redraw that follows already
-- shows the headers as the player left them.
local function RestoreHeaders()
    stats.resets = stats.resets + 1
    if not db.holdHeaders then stats.lastFixSkip = "setting off"; return end
    local _, headers = ReadLog()
    local fixes = Order.HeaderFixes(chardb.headers, headers)
    if #fixes == 0 then stats.lastFixSkip = "nothing to change"; return end
    for _, fix in ipairs(fixes) do
        -- Indexes are found again for each fix: a collapse may renumber the log.
        local _, now = ReadLog()
        for _, h in ipairs(now) do
            if h.title == fix.title and h.isCollapsed ~= fix.collapse then
                if fix.collapse then CollapseQuestHeader(h.index) else ExpandQuestHeader(h.index) end
                stats.headerFixes = stats.headerFixes + 1
                break
            end
        end
    end
    stats.lastFixSkip = "none: headers restored"
end

local function Install()
    local contents = QuestScrollFrame and QuestScrollFrame.Contents
    if contents and contents.Layout and not stats.hooked.layout then
        hooksecurefunc(contents, "Layout", Reanchor)
        stats.hooked.layout = true
    end
    if ns.InstallBulk then ns.InstallBulk() end
    if QuestMapFrame_ResetFilters and not stats.hooked.reset then
        hooksecurefunc("QuestMapFrame_ResetFilters", RestoreHeaders)
        stats.hooked.reset = true
    end
end

local category

local function RegisterSettings()
    if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterAddOnSetting) then return end
    local layout
    category, layout = Settings.RegisterVerticalLayoutCategory("Log Lock")

    local order = Settings.RegisterAddOnSetting(category, "LOGLOCK_ORDER", "order", db,
        Settings.VarType.String, "Quest log order", DEFAULTS.order)
    local function Options()
        local c = Settings.CreateControlTextContainer()
        c:Add("steady", ORDER_NAMES.steady, "Zones and quests keep the place they had when you logged in. A new quest joins its own zone.")
        c:Add("alpha", ORDER_NAMES.alpha, "Zones A to Z, and quests A to Z inside each zone.")
        c:Add("game", ORDER_NAMES.game, "The game's order, which moves with the map you view and where you stand.")
        return c:GetData()
    end
    Settings.CreateDropdown(category, order, Options, "How the World Map's quest log is ordered.")

    local hold = Settings.RegisterAddOnSetting(category, "LOGLOCK_HOLD_HEADERS", "holdHeaders", db,
        Settings.VarType.Boolean, "Keep zone headers as I left them", DEFAULTS.holdHeaders)
    Settings.CreateCheckbox(category, hold,
        "The game closes every zone not on the map you open. With this on, zones stay open or closed the way you left them.")
    hold:SetValueChangedCallback(function(_, value) if value then SaveHeaders() end end)

    Settings.RegisterAddOnCategory(category)
end

local function Debug()
    local p = function(...) print("|cffe6b85cLog Lock|r", ...) end
    p("order:", ORDER_NAMES[db.order] or tostring(db.order), " keep headers:", tostring(db.holdHeaders))
    p("hooks: layout", tostring(stats.hooked.layout or false), " header reset", tostring(stats.hooked.reset or false))
    p("passes:", stats.passes, " rows moved:", stats.moved, " last skip:", stats.lastSkip)
    p("header resets seen:", stats.resets, " headers restored:", stats.headerFixes, " last:", stats.lastFixSkip)
    p("zones held:", #state.headers)
    local b = ns.bulkStats
    if b then
        p("menus: gear", tostring(b.gearHooked), " header", tostring(b.headerHooked))
        p("tracked:", b.tracked, " untracked:", b.untracked, " over the cap:", b.capped)
        p("drops asked:", b.dropAsked, " dropped:", b.dropped, " last:", b.lastDrop)
    end
end

SLASH_LOGLOCK1 = "/loglock"
SlashCmdList.LOGLOCK = function(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "debug" then return Debug() end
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
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" then
        LogLockDB = LogLockDB or {}
        LogLockCharDB = LogLockCharDB or {}
        db, chardb = LogLockDB, LogLockCharDB
        for k, v in pairs(DEFAULTS) do if db[k] == nil then db[k] = v end end
        if not ORDER_NAMES[db.order] then db.order = DEFAULTS.order end
        chardb.headers = chardb.headers or {}
        SaveHeaders()
        Order.Observe(state, (ReadLog()))
        RegisterSettings()
        Install()
    elseif event == "ADDON_LOADED" then
        if db and (arg1 == "Blizzard_UIPanels_Game" or arg1 == "Blizzard_WorldMap") then Install() end
    elseif event == "QUEST_LOG_UPDATE" then
        if db then SaveHeaders() end
    end
end)
