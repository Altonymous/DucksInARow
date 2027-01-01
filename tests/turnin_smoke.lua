-- Stubbed game and quest database for TurnIn.lua.
local complete = { [11] = true, [12] = true, [13] = true }
C_QuestLog = {
    IsComplete = function(id)
        return complete[id] or false
    end,
    GetQuestsOnMap = function(map)
        if map == 1429 then
            return { { questID = 11, x = 0.482, y = 0.401 } }
        end
        return {}
    end,
    GetNumQuestLogEntries = function()
        return 0
    end,
}
function GetQuestUiMapID(id)
    return ({ [11] = 1429, [12] = 1429, [13] = 0 })[id]
end
C_Map = {
    GetMapInfo = function(id)
        return ({ [1429] = { name = "Elwynn Forest" }, [1436] = { name = "Westfall" } })[id]
    end,
    CanSetUserWaypointOnMap = function()
        return true
    end,
    SetUserWaypoint = function(p)
        C_Map.point = p
    end,
    GetUserWaypointHyperlink = function()
        return "|Hworldmap:1429|h[Map Pin]|h"
    end,
}
UiMapPoint = {
    CreateFromCoordinates = function(m, x, y)
        return { m = m, x = x, y = y }
    end,
}
local supertracked = false
C_SuperTrack = {
    SetSuperTrackedUserWaypoint = function(v)
        supertracked = v
    end,
}
local sent = {}
SendChatMessage = function(msg, channel)
    sent[#sent + 1] = { msg = msg, channel = channel }
end
local grouped = false
IsInRaid = function()
    return false
end
IsInGroup = function()
    return grouped
end
LE_PARTY_CATEGORY_HOME, LE_PARTY_CATEGORY_INSTANCE = 1, 2
UIErrorsFrame = { AddMessage = function() end }
GameTooltip = setmetatable({}, {
    __index = function()
        return function() end
    end,
})

-- The quest database: quest 12 has no game spot, so its finisher's spawn is used.
local function Entity(rows)
    return {
        Get = function(id, key)
            return rows[id] and rows[id][key]
        end,
    }
end
local zones = { private = { areaIdToUiMapId = "return { [12] = 1429, [40] = 1436 }" } }
local lib = {
    Quest = Entity({ [11] = { finishedBy = { { 900 } } }, [12] = { finishedBy = { { 901 } } } }),
    Npc = Entity({
        [900] = { name = "Eagan Peltskinner", spawns = { [12] = { { 48.2, 40.1 } } } },
        [901] = { name = "Gryan Stoutmantle", spawns = { [40] = { { 56.3, 47.5 } } } },
    }),
    Support = {
        Get = function(name)
            return name == "ZoneDB" and zones or nil
        end,
    },
}
function GetLibQuestieDB(contract, name)
    assert(contract == 8 and name == "DucksInARow")
    return lib
end

local function Obj(kind)
    local o = { kind = kind, h = 0, scripts = {} }
    setmetatable(o, {
        __index = function(_, k)
            if k == "SetScript" then
                return function(s, n, f)
                    s.scripts[n] = f
                end
            end
            if k == "SetHeight" then
                return function(s, v)
                    s.h = v
                end
            end
            if k == "GetHeight" then
                return function(s)
                    return s.h
                end
            end
            if k == "Show" then
                return function(s)
                    s.shown = true
                end
            end
            if k == "Hide" then
                return function(s)
                    s.shown = false
                end
            end
            if k == "SetPoint" then
                return function(s, pt, _, _, _, y)
                    if pt == "TOPLEFT" then
                        s.top = y
                    end
                end
            end
            if k == "GetFrameLevel" then
                return function()
                    return 3
                end
            end
            if k == "CreateTexture" then
                return function()
                    return Obj("tex")
                end
            end
            return function() end
        end,
    })
    return o
end
local buttons = {}
CreateFrame = function(kind)
    local o = Obj(kind)
    if kind == "Button" then
        buttons[#buttons + 1] = o
    end
    return o
end

-- A text line whose height follows its text: 12 per 30 characters.
local function Line(questID)
    local line = Obj("line")
    line.questID, line.h = questID, 12
    line.Text = {
        SetText = function(s, t)
            s.text = t
        end,
        GetText = function(s)
            return s.text
        end,
        GetStringHeight = function(s)
            local n = 0
            for part in ((s.text or "") .. "\n"):gmatch("(.-)\n") do
                n = n + math.max(1, math.ceil(#part / 30))
            end
            return 12 * n
        end,
    }
    return line
end
local lines = { Line(11), Line(12), Line(13) }
QuestScrollFrame = {
    Contents = Obj("contents"),
    objectiveFramePool = {
        EnumerateActive = function()
            local i = 0
            return function()
                i = i + 1
                return lines[i]
            end
        end,
    },
}
local function Row(id, title)
    local r = Obj("row")
    r.questID, r.h, r.info = id, 40, { title = title }
    return r
end
local rows = { Row(11, "Wolves Across the Border"), Row(12, "The Defias Brotherhood"), Row(13, "Lost Letter") }

local ns = { stats = {}, db = { showTurnIn = true, turnInWhere = "both", shareTurnIn = true } }
assert(loadfile("TurnIn.lua"))("DucksInARow", ns)

local failed = 0
local function check(c, name)
    if not c then
        failed = failed + 1
        io.write("FAIL " .. name .. "\n")
    end
end

local grew = ns.TurnInApply(rows)
check(
    lines[1].Text.text == "Turn In:\n   Zone: Elwynn Forest\n   NPC: Eagan Peltskinner\n   Coordinates: 48.2, 40.1",
    "game spot with the database's name"
)
check(
    lines[2].Text.text == "Turn In:\n   Zone: Westfall\n   NPC: Gryan Stoutmantle\n   Coordinates: 56.3, 47.5",
    "database spot when the game has none"
)
check(lines[3].Text.text == nil, "no data: the game's line stays")
check(grew and rows[1].h == 40 + 36 and lines[1].h == 48, "four lines grow the row")
check(buttons[1] and buttons[1].top == -36 and buttons[1].h == 12, "click area only over the Coordinates line")

ns.TurnIn.SetWaypoint(ns.TurnIn.Find(11), "Wolves Across the Border")
check(C_Map.point.m == 1429 and math.abs(C_Map.point.x - 0.482) < 1e-9 and supertracked, "waypoint set and tracked")
grouped = true
ns.TurnIn.SetWaypoint(ns.TurnIn.Find(11), "Wolves Across the Border")
check(#sent == 0, "nothing posted to chat, grouped or not")

ns.db.turnInWhere = "tracker"
for _, l in ipairs(lines) do
    l.Text.text = nil
end
check(ns.TurnInApply(rows) == false and lines[1].Text.text == nil, "tracker only: quest log untouched")
ns.db.turnInWhere = "both"

ns.db.showTurnIn = false
for _, l in ipairs(lines) do
    l.Text.text = nil
end
check(ns.TurnInApply(rows) == false and lines[1].Text.text == nil, "setting off: lines untouched")

if failed > 0 then
    io.write(failed .. " failed\n")
    os.exit(1)
end
io.write("turn-in smoke passed\n")
