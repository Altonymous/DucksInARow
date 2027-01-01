C_QuestLog = {
    IsComplete = function(id)
        return id == 11
    end,
    GetLogIndexForQuestID = function(id)
        return id
    end,
    GetNextWaypointText = function()
        return nil
    end,
}
function GetQuestLogCompletionText(i)
    if i == 11 then
        return "Take Kravel's Crate to Hemet in Stranglethorn."
    end
end
QUEST_WATCH_QUEST_READY = "Ready for turn-in"
C_Timer = {
    After = function(_, f)
        f()
    end,
}
GameTooltip = setmetatable({}, {
    __index = function()
        return function() end
    end,
})

local function Obj()
    local o = { scripts = {}, shown = true }
    setmetatable(o, {
        __index = function(_, k)
            if k == "SetScript" then
                return function(s, n, f)
                    s.scripts[n] = f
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
            if k == "IsShown" then
                return function(s)
                    return s.shown
                end
            end
            if k == "SetHeight" then
                return function(s, h)
                    s.h = h
                end
            end
            if k == "GetFrameLevel" then
                return function()
                    return 2
                end
            end
            if k:match("^%u") then
                return function() end
            end
        end,
    })
    return o
end
CreateFrame = function()
    return Obj()
end

local function Text(t)
    return {
        t = t,
        SetText = function(s, v)
            s.t = v
        end,
        GetText = function(s)
            return s.t
        end,
        GetStringHeight = function(s)
            local n = 1
            for _ in s.t:gmatch("\n") do
                n = n + 1
            end
            return 14 * n
        end,
    }
end
local function Row(kind, id, text)
    local r = Obj()
    r.kind, r.id, r.text, r.lastText, r.lastH = kind, id, Text(text), text, 14
    return r
end
local title = Row("quest", 11, "[31] Hemet Nesingwary")
local done = Row("obj", 11, "- Take Kravel's Crate to Hemet in Stranglethorn.")
done.head = title
local other = Row("obj", 12, "- 0/10 Encrusted Tail Fin")
local list = Obj()
function list:GetChildren()
    return title, done, other
end
local slot = Obj()
function slot:GetParent()
    return title
end
function title:GetParent()
    return list
end

local renders, hookFn = 0, nil
EllesmereUI = {
    RegisterQuestTrackerRow = function(id, fn, w)
        hookFn = fn
        return id == "DucksInARow" and w == 0
    end,
    RefreshQuestTrackerRows = function()
        renders = renders + 1
    end,
}

local ns = { stats = { waypoints = 0 }, db = { showTurnIn = true, turnInWhere = "both" } }
ns.TurnIn = {
    Shows = function(where)
        return ns.db.showTurnIn and (ns.db.turnInWhere == "both" or ns.db.turnInWhere == where)
    end,
    Find = function(id)
        if id == 11 then
            return { npc = "Hemet Nesingwary", zone = "Stranglethorn Vale", x = 0.322, y = 0.176 }
        end
    end,
    Text = function(f, indent)
        local pad = (indent or "") .. "   "
        return ("Turn In:\n%sZone: %s\n%sNPC: %s\n%sCoordinates: %.1f, %.1f"):format(
            pad,
            f.zone,
            pad,
            f.npc,
            pad,
            f.x * 100,
            f.y * 100
        )
    end,
    PlaceOnLastLine = function(h, fs)
        h.over = fs
    end,
    SetWaypoint = function(f)
        ns.set = f
    end,
    Tooltip = function() end,
    NewHit = function(parent)
        local h = CreateFrame("Button", nil, parent)
        h:SetScript("OnClick", function(self)
            ns.TurnIn.SetWaypoint(self.found, self.title)
        end)
        return h
    end,
}
assert(loadfile("Tracker.lua"))("DucksInARow", ns)

local failed = 0
local function check(c, name)
    if not c then
        failed = failed + 1
        io.write("FAIL " .. name .. "\n")
    end
end

ns.InstallTracker()
check(ns.trackerHooked and hookFn, "row hook registered")
hookFn(slot, 11)
check(
    done.text.t
        == "- Turn In:\n      Zone: Stranglethorn Vale\n      NPC: Hemet Nesingwary\n      Coordinates: 32.2, 17.6",
    "completed line rewritten"
)
check(done.lastH == 56 and done.h == 56 and renders == 1, "taller row: one more render")
check(done.ducksHit.over == done.text, "click area placed on the row's last line")
check(other.text.t == "- 0/10 Encrusted Tail Fin", "unfinished quest untouched")
check(done.lastText == "- Take Kravel's Crate to Hemet in Stranglethorn.", "the tracker's own text kept for its cache")
hookFn(slot, 11)
check(renders == 1, "no render loop")
done.ducksHit.scripts.OnClick(done.ducksHit)
check(ns.set and ns.set.npc == "Hemet Nesingwary", "click sets the waypoint")

ns.db.turnInWhere = "log"
hookFn(slot, 11)
check(
    done.lastText == nil and renders == 2 and not done.ducksHit.shown,
    "quest log only: tracker gets its own line back"
)

if failed > 0 then
    io.write(failed .. " failed\n")
    os.exit(1)
end
io.write("tracker smoke passed\n")
