-- Stubbed game: a quest log, the quest log's row pools and its layout frame.
local log = {
    { isHeader = true, title = "Elwynn", isCollapsed = false },
    { questID = 1, title = "Apple" },
    { questID = 2, title = "Beta" },
    { isHeader = true, title = "Westfall", isCollapsed = false },
    { questID = 3, title = "Gamma" },
}
local watched = {}
C_QuestLog = {
    GetNumQuestLogEntries = function()
        return #log
    end,
    GetInfo = function(i)
        return log[i]
    end,
    GetQuestWatchType = function(id)
        return watched[id] and 0 or nil
    end,
    GetHeaderIndexForQuest = function(id)
        local h
        for i, e in ipairs(log) do
            if e.isHeader then
                h = i
            elseif e.questID == id then
                return h
            end
        end
    end,
}
local timers = {}
C_Timer = {
    After = function(_, f)
        timers[#timers + 1] = f
    end,
}
date = os.date
QuestLogButtonTypes = { Header = 3, Quest = 8 }
local calls = {}
function ExpandQuestHeader(i)
    calls[#calls + 1] = "expand " .. log[i].title
    log[i].isCollapsed = false
end
function CollapseQuestHeader(i)
    calls[#calls + 1] = "collapse " .. log[i].title
    log[i].isCollapsed = true
end
function hooksecurefunc(a, b, c)
    if type(a) == "table" then
        local orig = a[b]
        a[b] = function(...)
            orig(...)
            c(...)
        end
    else
        local orig = _G[a]
        _G[a] = function(...)
            orig(...)
            b(...)
        end
    end
end
function strtrim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end
SlashCmdList = {}
local printed = {}
print = function(...)
    printed[#printed + 1] = table.concat({ ... }, " ")
end

local function Row(kind, h)
    local r = { kind = kind, h = h, shown = true }
    function r:IsShown()
        return self.shown
    end
    function r:GetButtonType()
        return QuestLogButtonTypes[self.kind]
    end
    function r:GetPoint()
        return "TOPLEFT", nil, "TOPLEFT", self.x, self.y
    end
    function r:ClearAllPoints()
        self.x, self.y = nil, nil
    end
    function r:SetPoint(_, _, _, x, y)
        self.x, self.y = x, y
    end
    return r
end
local function Pool(list)
    return {
        EnumerateActive = function()
            local i = 0
            return function()
                i = i + 1
                return list[i]
            end
        end,
    }
end

local headers, titles = {}, {}
local contents = { spacing = 0, Separator = { layoutIndex = 1 }, height = 0 }
function contents:GetChildPadding(c)
    return 0, 0, c.topPadding or 0, 0
end
function contents:GetChildSize(c)
    return 300, c.h
end
function contents:GetHeight()
    return self.height
end
function contents:SetHeight(h)
    self.height = h
end
function contents:Layout()
    local kids = {}
    for _, r in ipairs(headers) do
        kids[#kids + 1] = r
    end
    for _, r in ipairs(titles) do
        kids[#kids + 1] = r
    end
    table.sort(kids, function(a, b)
        return a.layoutIndex < b.layoutIndex
    end)
    local top = 20
    for _, c in ipairs(kids) do
        top = top + (c.topPadding or 0)
        c.x, c.y = 2, -top
        top = top + c.h
    end
    self.height = top
end
QuestScrollFrame = { Contents = contents, headerFramePool = Pool(headers), titleFramePool = Pool(titles) }

-- The game's redraw: rows in log order, with its gaps.
local function Redraw()
    for i = #headers, 1, -1 do
        headers[i] = nil
    end
    for i = #titles, 1, -1 do
        titles[i] = nil
    end
    local li, prev = 2, nil
    for i, e in ipairs(log) do
        local r
        if e.isHeader then
            r = Row("Header", 26)
            r.questLogIndex = i
            headers[#headers + 1] = r
        elseif not (prev and prev.collapsedHeader) then
            r = Row("Quest", 16)
            r.questID = e.questID
            r.info = e
            titles[#titles + 1] = r
        end
        if e.isHeader then
            prev = { collapsedHeader = e.isCollapsed }
        end
        if r then
            r.layoutIndex = li
            li = li + 1
            r.topPadding = (r.kind == "Header") and 4 or 2
        end
    end
    contents:Layout()
end
function QuestMapFrame_ResetFilters()
    for i, e in ipairs(log) do
        if e.isHeader then
            e.isCollapsed = (e.title ~= "Westfall")
        end
    end
end

local frames = {}
function CreateFrame()
    local f = { ev = {} }
    function f:RegisterEvent(e)
        self.ev[e] = true
    end
    function f:SetScript(_, fn)
        self.fn = fn
    end
    frames[#frames + 1] = f
    return f
end

local ns = {}
assert(loadfile("Order.lua"))("DucksInARow", ns)
assert(loadfile("Core.lua"))("DucksInARow", ns)
local ev = frames[1]
ev.fn(ev, "PLAYER_LOGIN")

local failed = 0
local function check(cond, name)
    if not cond then
        failed = failed + 1
        io.write("FAIL " .. name .. "\n")
    end
end

Redraw()
local before = {}
for _, r in ipairs(headers) do
    before[r.questLogIndex] = r.y
end

-- The map opens over Westfall: the game re-sorts Westfall first and closes Elwynn.
log = { log[4], log[5], log[1], log[2], log[3] }
QuestMapFrame_ResetFilters()
check(#calls == 1 and calls[1] == "expand Elwynn", "Elwynn reopened after the game's reset")
Redraw()
local y = {}
for _, r in ipairs(headers) do
    y[log[r.questLogIndex].title] = r.y
end
for _, r in ipairs(titles) do
    y[r.questID] = r.y
end
check(
    y.Elwynn > y[1] and y[1] > y[2] and y[2] > y.Westfall and y.Westfall > y[3],
    "rows shown Elwynn, 1, 2, Westfall, 3"
)
check(y.Elwynn == -24, "first row keeps its slot")
check(contents.height == 20 + 4 + 26 + 2 + 16 - 3 + 16 + 4 + 26 + 2 + 16, "height follows the gaps")

-- Tracking quest 2 puts it first in Elwynn; untracking puts it back.
watched[2] = true
Redraw()
y = {}
for _, r in ipairs(titles) do
    y[r.questID] = r.y
end
check(y[2] > y[1], "a tracked quest leads its zone")
watched[2] = nil
Redraw()
y = {}
for _, r in ipairs(titles) do
    y[r.questID] = r.y
end
check(y[1] > y[2], "an untracked quest goes back to its place")

-- Tracking a quest in a closed zone opens it, a frame later.
local wi
for i, e in ipairs(log) do
    if e.title == "Westfall" then
        wi = i
    end
end
log[wi].isCollapsed = true
calls = {}
watched[3] = true
ev.fn(ev, "QUEST_WATCH_LIST_CHANGED", 3, true)
check(#calls == 0, "zone not opened inside the watch event")
timers[#timers]()
check(calls[1] == "expand Westfall", "tracking opens the quest's zone")
calls = {}
ev.fn(ev, "QUEST_WATCH_LIST_CHANGED", 3, false)
check(#timers == 1, "untracking opens nothing")
DucksInARowDB.expandTracked = false
log[wi].isCollapsed = true
ev.fn(ev, "QUEST_WATCH_LIST_CHANGED", 3, true)
check(#timers == 1, "setting off: no zone opened")
DucksInARowDB.expandTracked = true
watched[3] = nil

-- A turn-in line that wraps makes its row taller; the rows below move down.
Redraw()
local y0 = {}
for _, r in ipairs(titles) do
    y0[r.questID] = r.y
end
local h0 = contents.height
ns.TurnInApply = function(list)
    for _, r in ipairs(list) do
        if r.questID == 1 then
            r.h = r.h + 12
        end
    end
    return true
end
Redraw()
local y1 = {}
for _, r in ipairs(titles) do
    y1[r.questID] = r.y
end
check(y1[1] == y0[1] and y1[2] == y0[2] - 12, "rows below a taller turn-in line move down")
check(contents.height == h0 + 12, "the log grows with the line")
ns.TurnInApply = nil

DucksInARowDB.trackedFirst = false
DucksInARowDB.order = "game"
Redraw()
local wy = nil
for _, r in ipairs(headers) do
    if log[r.questLogIndex].title == "Westfall" then
        wy = r.y
    end
end
check(wy == -24, "Game's own leaves the game's order")

check(DucksInARowCharDB.debug.zonesOpened == 1 and DucksInARowCharDB.debug.passes > 0, "counts kept in the saved table")
SlashCmdList.DUCKSINAROW("debug reset")
check(DucksInARowCharDB.debug.passes == 0, "debug reset zeroes the counts")
printed = {}
SlashCmdList.DUCKSINAROW("debug")
check(#printed >= 4, "debug prints a report")
for _, line in ipairs(printed) do
    io.write(line, "\n")
end

if failed > 0 then
    io.write(failed .. " failed\n")
    os.exit(1)
end
io.write("smoke passed\n")
