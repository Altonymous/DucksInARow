-- A fake party of two game clients, each with its own globals, joined by a
-- stubbed addon channel. The real Ace libraries and Comm.lua run in both.
local clients = {}
local now = 1000

local function check(ok, what)
    if not ok then
        error("FAILED: " .. what, 2)
    end
    print("ok  " .. what)
end

local function NewClient(name, fullName)
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.strmatch, env.strsub, env.strlen, env.strbyte, env.strchar =
        string.match, string.sub, string.len, string.byte, string.char
    env.strfind, env.format, env.gsub, env.tinsert, env.tremove =
        string.find, string.format, string.gsub, table.insert, table.remove
    env.Enum = {}
    env.wipe = function(t)
        for k in pairs(t) do
            t[k] = nil
        end
        return t
    end
    local frames = {}
    env.CreateFrame = function()
        local f = { scripts = {}, events = {} }
        function f:SetScript(n, fn)
            self.scripts[n] = fn
        end
        function f:GetScript(n)
            return self.scripts[n]
        end
        function f:RegisterEvent(e)
            self.events[e] = true
        end
        function f:UnregisterEvent(e)
            self.events[e] = nil
        end
        function f:UnregisterAllEvents()
            self.events = {}
        end
        function f:Show()
            self.shown = true
        end
        function f:Hide()
            self.shown = false
        end
        function f:IsShown()
            return self.shown
        end
        frames[#frames + 1] = f
        return f
    end
    env.hooksecurefunc = function(t, k, fn)
        if type(t) ~= "table" then
            t, k, fn = env, t, k
        end
        local orig = t[k]
        t[k] = function(...)
            local r = { orig(...) }
            fn(...)
            return unpack(r)
        end
    end
    env.GetTime = function()
        return now
    end
    env.GetFramerate = function()
        return 60
    end
    env.time = function()
        return now
    end
    env.date = os.date
    env.UnitName = function(unit)
        if unit == "player" then
            return name
        end
    end
    env.IsInRaid = function()
        return false
    end
    env.IsInGroup = function()
        return true
    end
    env.geterrorhandler = function()
        return function(e)
            print("ERROR in " .. name .. ": " .. tostring(e))
            os.exit(1)
        end
    end
    env.Ambiguate = function(n)
        return n
    end
    env.securecallfunction = function(fn, ...)
        return fn(...)
    end
    env.C_ChatInfo = {
        RegisterAddonMessagePrefix = function()
            return true
        end,
        SendAddonMessage = function(prefix, text, channel)
            -- The game echoes party messages back to the sender too.
            for _, other in ipairs(clients) do
                other.deliver(prefix, text, channel, fullName)
            end
            return 0
        end,
    }
    local client = { env = env, name = name, frames = frames }
    function client.deliver(prefix, text, channel, sender)
        for _, f in ipairs(frames) do
            local on = f.scripts.OnEvent
            if on and f.events.CHAT_MSG_ADDON then
                on(f, "CHAT_MSG_ADDON", prefix, text, channel, sender)
            end
        end
    end
    function client.tick()
        for _, f in ipairs(frames) do
            if f.shown ~= false and f.scripts.OnUpdate then
                f.scripts.OnUpdate(f, 1)
            end
        end
    end
    local ns = { chardb = {} }
    for _, file in ipairs({
        "Libs/LibStub/LibStub.lua",
        "Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua",
        "Libs/AceComm-3.0/ChatThrottleLib.lua",
        "Libs/AceComm-3.0/AceComm-3.0.lua",
        "Libs/AceSerializer-3.0/AceSerializer-3.0.lua",
        "Comm.lua",
    }) do
        local chunk = assert(loadfile(file))
        setfenv(chunk, env)
        chunk("DucksInARow", ns)
    end
    client.ns = ns
    clients[#clients + 1] = client
    return client
end

local rowan = NewClient("Rowan", "Rowan Ashford")
local lark = NewClient("Lark", "Lark Fennwick")

local function Pump()
    for _ = 1, 20 do
        now = now + 1
        for _, c in ipairs(clients) do
            c.tick()
        end
    end
end

local got = {}
for kind in pairs(lark.ns.Comm.KINDS) do
    lark.ns.Comm.On(kind, function(who, msg)
        got[#got + 1] = { who = who, msg = msg }
    end)
end
local rowanGot = 0
for kind in pairs(rowan.ns.Comm.KINDS) do
    rowan.ns.Comm.On(kind, function()
        rowanGot = rowanGot + 1
    end)
end

local Comm = rowan.ns.Comm
local many = {}
for i = 1, 3000 do
    many[i] = i * 3
end
local samples = {
    hello = { addonVersion = "0.2", level = 12, race = "Human", class = "Warrior", autoShareOn = false },
    questList = {
        quests = {
            { questID = 65, cannotShare = false, readyToTurnIn = false },
            { questID = 169, cannotShare = false, readyToTurnIn = true },
        },
    },
    completedList = { completedQuestIDsPacked = Comm.PackIDs(many) },
    completedOne = { questID = 60 },
    sessionStart = { sessionID = "Rowan-1798745645" },
    pushing = { sessionID = "Rowan-1798745645", questID = 83 },
    accepted = { sessionID = "Rowan-1798745645", questID = 83 },
    turnEnd = { sessionID = "Rowan-1798745645" },
    stop = { sessionID = "Rowan-1798745645" },
    shareAsk = { questID = 60 },
    turnInWaypoint = { questID = 169, uiMapID = 1433, x = 0.335, y = 0.489, npcName = "Marshal Marris" },
}
local kinds = {}
for kind in pairs(Comm.KINDS) do
    kinds[#kinds + 1] = kind
end
table.sort(kinds)
check(#kinds == 11, "eleven message kinds")
for _, kind in ipairs(kinds) do
    check(Comm.Send(kind, samples[kind]), "sent " .. kind)
end
Pump()

local byKind = {}
for _, g in ipairs(got) do
    byKind[g.msg.kind] = g
end
for _, kind in ipairs(kinds) do
    local g = byKind[kind]
    check(g and g.who == "Rowan" and g.msg.protocol == 1, "Lark got " .. kind .. " from Rowan")
end
check(#got == 11, "each kind arrived once")
check(rowanGot == 0, "own messages are ignored")
check(byKind.questList.msg.quests[2].readyToTurnIn == true, "nested quest entries survive")
check(byKind.turnInWaypoint.msg.x == 0.335, "fractions survive")
local back = Comm.UnpackIDs(byKind.completedList.msg.completedQuestIDsPacked)
check(#back == 3000 and back[1] == 3 and back[3000] == 9000, "a 3000-quest finished list arrives whole in pieces")

check(Comm.PackIDs({ 169, 123 }) == "3f,1a", "packed as base-36 gaps, sorted")
check(Comm.PackIDs({ 60 }) == "1o", "single ID packs")
check(#Comm.UnpackIDs("") == 0, "empty list unpacks")
check(Comm.UnpackIDs("1o,!") == nil, "bad packing is refused")
check(Comm.Key("Coding Horror") == "Coding" and Comm.Key("Lark") == "Lark", "two-part names match on the first")

check(not pcall(Comm.Send, "hello", { level = 3 }), "sending a half message is a bug, caught at once")
check(not pcall(Comm.On, "party", function() end), "handlers only for known kinds")

-- Bad messages from the wire are dropped and counted, never handed on.
local Serializer = rowan.env.LibStub("AceSerializer-3.0")
local AceComm = rowan.env.LibStub("AceComm-3.0")
local raw = {}
AceComm:Embed(raw)
local before = #got
raw:SendCommMessage("DucksInARow", Serializer:Serialize({ protocol = 1, kind = "pushing", sessionID = "x" }), "PARTY")
raw:SendCommMessage("DucksInARow", Serializer:Serialize({ protocol = 1, kind = "party" }), "PARTY")
raw:SendCommMessage("DucksInARow", Serializer:Serialize({ protocol = 1, kind = "questList", quests = { 5 } }), "PARTY")
raw:SendCommMessage("DucksInARow", "not serialized", "PARTY")
Pump()
local s = lark.ns.Comm.stats
check(#got == before and s.rejected == 4, "four bad messages dropped")
check(s.lastReject == "unreadable", "last drop reason kept")
local log = lark.ns.chardb.debug.partyLog
check(
    #log == 4 and log[1].text == "Dropped a message from Rowan: pushing missing questID",
    "drops logged with the sender"
)

for i = 1, 250 do
    lark.ns.Comm.Log("line " .. i)
end
check(#log == 200 and log[200].text == "line 250", "party log keeps the last 200")

lark.env.IsInGroup = function()
    return false
end
check(lark.ns.Comm.Send("completedOne", { questID = 1 }) == false, "nothing sent outside a group")

local printed = {}
lark.ns.Comm.Debug(function(...)
    printed[#printed + 1] = table.concat({ ... }, " ")
end)
check(printed[1]:find("dropped 4", 1, true) and #printed == 12, "debug party report")

print("comm smoke passed")
