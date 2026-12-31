-- Stubbed game for Bulk.lua: a log, watches, abandon calls and the menu API.
local log = {
    { isHeader = true, title = "Arathi Highlands" },
    { questID = 11, title = "Sigil of Strom", difficultyLevel = 37 },
    { questID = 12, title = "Call to Arms", difficultyLevel = 38 },
    { isHeader = true, title = "Maraudon" },
    { questID = 21, title = "The Pariah's Instructions", difficultyLevel = 48 },
    { questID = 22, title = "Hidden", isHidden = true },
}
local elite, diff, tag = { [11] = true }, { [11] = 2, [12] = 2, [21] = 4 }, { [11] = { tagID = 1 }, [21] = { tagID = 81 } }
local watched, nwatch, abandoned, selected = {}, 0, {}, nil
C_QuestLog = {
    GetNumQuestLogEntries = function() return #log end,
    GetInfo = function(i) return log[i] end,
    GetQuestTagInfo = function(id) return tag[id] end,
    IsEliteQuest = function(id) return elite[id] or false end,
    IsRepeatableQuest = function() return false end,
    GetQuestWatchType = function(id) return watched[id] and 0 or nil end,
    GetNumQuestWatches = function() return nwatch end,
    AddQuestWatch = function(id) watched[id] = true; nwatch = nwatch + 1 end,
    RemoveQuestWatch = function(id) watched[id] = nil; nwatch = nwatch - 1 end,
    CanAbandonQuest = function() return true end,
    SetSelectedQuest = function(id) selected = id end,
    SetAbandonQuest = function() end,
    AbandonQuest = function() abandoned[#abandoned + 1] = selected end,
    GetLogIndexForQuestID = function() return nil end,
}
C_PlayerInfo = { GetContentDifficultyQuestForPlayer = function(id) return diff[id] end }
Constants = { QuestConsts = { QUEST_INFO_ELITE_ID = 1, QUEST_INFO_DUNGEON_ID = 81, QUEST_INFO_RAID_ID = 62 },
    QuestWatchConsts = { MAX_QUEST_WATCHES = 1 } }
local errors = {}
UIErrorsFrame = { AddMessage = function(_, m) errors[#errors + 1] = m end }
local timers = {}
C_Timer = { After = function(_, f) timers[#timers + 1] = f end }
print = function() end

-- Frames: just enough for the confirm window.
local function Obj()
    local o = {}
    setmetatable(o, { __index = function(t, k)
        if k == "GetChecked" then return function(s) return s.checked end end
        if k == "SetChecked" then return function(s, v) s.checked = v end end
        if k == "IsShown" then return function(s) return s.shown end end
        if k == "Show" then return function(s) s.shown = true end end
        if k == "Hide" then return function(s) s.shown = false end end
        if k == "SetScript" then return function(s, n, f) s[n] = f end end
        if k == "SetText" then return function(s, v) s.text = v end end
        if k == "CreateFontString" or k == "CreateTexture" then return function() return Obj() end end
        return function() end
    end })
    return o
end
CreateFrame = function() return Obj() end

local menus = {}
Menu = { ModifyMenu = function(tag, fn) menus[tag] = fn end }
local function Desc(text)
    local d = { text = text, kids = {}, enabled = true }
    function d:CreateButton(t, f) local c = Desc(t); c.fn = f; self.kids[#self.kids + 1] = c; return c end
    function d:CreateTitle(t) return self:CreateButton("#" .. t) end
    function d:CreateDivider() return self:CreateButton("-") end
    function d:SetEnabled(v) self.enabled = v end
    return d
end
local function Find(d, prefix)
    for _, c in ipairs(d.kids) do if c.text:sub(1, #prefix) == prefix then return c end end
end

local ns = {}
assert(loadfile("Groups.lua"))("LogLock", ns)
assert(loadfile("Bulk.lua"))("LogLock", ns)
ns.InstallBulk()

local failed = 0
local function check(c, name) if not c then failed = failed + 1; io.write("FAIL " .. name .. "\n") end end

check(menus.MENU_QUEST_MAP_FRAME_SETTINGS and menus.MENU_QUEST_MAP_FRAME, "both menus hooked")

local root = Desc("gear")
menus.MENU_QUEST_MAP_FRAME_SETTINGS(nil, root)
local yellow = Find(root, "Yellow")
check(yellow and yellow.text:find("2"), "yellow counts two quests (hidden one left out)")
check(Find(root, "Grey").enabled == false, "empty group greyed")
check(Find(root, "Elite").text:find("1"), "elite counts one")

Find(yellow, "Track all").fn()
check(watched[11] and not watched[12], "track stops at the cap")
check(errors[1] and errors[1]:find("Tracked 1 of 2 yellow"), "cap message")

Find(yellow, "Untrack all").fn()
check(nwatch == 0, "untrack all")

local header = Desc("header")
menus.MENU_QUEST_MAP_FRAME({ questLogIndex = 4 }, header)
local drop = Find(header, "|cffff5050Drop all 1 quest")
check(drop, "header drop names the zone's count")
drop.fn()
local dlg = ns.BulkTest.Dialog()
check(dlg and dlg.shown, "confirm window shown")
check(dlg.rows[1].questID == 21 and dlg.rows[1].checked, "the zone's quest listed and ticked")
check(dlg.drop.text == "Drop 1", "drop button counts the ticks")
dlg.drop.OnClick()
check(abandoned[1] == 21 and #abandoned == 1, "drops the ticked quest only")
check(not dlg.shown, "window closes")
timers[1]()

local dungeon = Find(root, "Dungeon")
check(dungeon and dungeon.text:find("1"), "dungeon counts one")

if failed > 0 then io.write(failed .. " failed\n"); os.exit(1) end
io.write("bulk smoke passed\n")
