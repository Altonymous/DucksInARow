local addonName, ns = ...

local Comm = {}
ns.Comm = Comm

Comm.PREFIX = "DucksInARow"
Comm.PROTOCOL = 1
local LOG_MAX = 200

local AceComm = LibStub("AceComm-3.0")
local Serializer = LibStub("AceSerializer-3.0")
local receiver = {}
AceComm:Embed(receiver)

-- Fields every kind must carry, by type. A message missing one, or with the
-- wrong type, is dropped whole so no handler ever sees half a message.
local QUEST_ENTRY = { questID = "number", cannotShare = "boolean", readyToTurnIn = "boolean" }
Comm.KINDS = {
    hello = { addonVersion = "string", level = "number", race = "string", class = "string", autoShareOn = "boolean" },
    questList = { quests = "table" },
    completedList = { completedQuestIDsPacked = "string" },
    completedOne = { questID = "number" },
    sessionStart = { sessionID = "string" },
    pushing = { sessionID = "string", questID = "number" },
    accepted = { sessionID = "string", questID = "number" },
    turnEnd = { sessionID = "string" },
    stop = { sessionID = "string" },
    shareAsk = { questID = "number" },
    turnInWaypoint = { questID = "number", uiMapID = "number", x = "number", y = "number", npcName = "string" },
}

-- The finished-quest list of a long-played character runs to thousands, so it
-- goes at bulk priority and never holds up sharing.
local PRIORITY = { completedList = "BULK" }

local handlers = {}
local stats = { sent = 0, received = 0, rejected = 0, lastReject = "none yet" }
Comm.stats = stats

-- Forever names have two parts. Units give only the first ("Coding"), while
-- addon messages are signed with both ("Coding Horror"), so members are
-- matched on the first part.
function Comm.Key(name)
    if not name then
        return nil
    end
    return name:match("^[^%s%-]+") or name
end

function Comm.Log(text)
    local chardb = ns.chardb
    if not chardb then
        return
    end
    chardb.debug = chardb.debug or {}
    local log = chardb.debug.partyLog or {}
    chardb.debug.partyLog = log
    log[#log + 1] = { loggedAt = time(), text = text }
    while #log > LOG_MAX do
        table.remove(log, 1)
    end
end

local function Channel()
    if IsInRaid() then
        return "RAID"
    end
    if IsInGroup() then
        return "PARTY"
    end
end

local function Fits(fields, spec)
    for key, kind in pairs(spec) do
        if type(fields[key]) ~= kind then
            return false, key
        end
    end
    return true
end

local function Valid(msg)
    if type(msg) ~= "table" then
        return false, "not a table"
    end
    if type(msg.protocol) ~= "number" then
        return false, "no protocol"
    end
    local spec = Comm.KINDS[msg.kind]
    if not spec then
        return false, "unknown kind " .. tostring(msg.kind)
    end
    local ok, bad = Fits(msg, spec)
    if not ok then
        return false, msg.kind .. " missing " .. bad
    end
    if msg.kind == "questList" then
        for i, entry in ipairs(msg.quests) do
            if type(entry) ~= "table" or not Fits(entry, QUEST_ENTRY) then
                return false, "questList entry " .. i
            end
        end
    end
    return true
end

function Comm.On(kind, fn)
    assert(Comm.KINDS[kind], "unknown kind " .. tostring(kind))
    handlers[kind] = handlers[kind] or {}
    table.insert(handlers[kind], fn)
end

function Comm.Send(kind, fields)
    local channel = Channel()
    if not channel then
        return false
    end
    local msg = { protocol = Comm.PROTOCOL, kind = kind }
    for k, v in pairs(fields or {}) do
        msg[k] = v
    end
    local ok, bad = Valid(msg)
    assert(ok, bad)
    receiver:SendCommMessage(Comm.PREFIX, Serializer:Serialize(msg), channel, nil, PRIORITY[kind] or "NORMAL")
    stats.sent = stats.sent + 1
    return true
end

local function Reject(sender, why)
    stats.rejected = stats.rejected + 1
    stats.lastReject = why
    Comm.Log("Dropped a message from " .. tostring(sender) .. ": " .. why)
end

function receiver:OnCommReceived(prefix, text, _, sender)
    if prefix ~= Comm.PREFIX then
        return
    end
    local who = Comm.Key(sender)
    if who == Comm.Key(UnitName("player")) then
        return
    end
    local okText, msg = Serializer:Deserialize(text)
    if not okText then
        return Reject(who, "unreadable")
    end
    local ok, why = Valid(msg)
    if not ok then
        return Reject(who, why)
    end
    stats.received = stats.received + 1
    for _, fn in ipairs(handlers[msg.kind] or {}) do
        fn(who, msg, sender)
    end
end
receiver:RegisterComm(Comm.PREFIX)

-- Sorted IDs as base-36 gaps: "1o,2k" is 60, then 60 + 92.
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function Base36(n)
    if n == 0 then
        return "0"
    end
    local out = ""
    while n > 0 do
        local d = n % 36
        out = DIGITS:sub(d + 1, d + 1) .. out
        n = (n - d) / 36
    end
    return out
end

function Comm.PackIDs(ids)
    local sorted = {}
    for _, id in ipairs(ids) do
        sorted[#sorted + 1] = id
    end
    table.sort(sorted)
    local parts, last = {}, 0
    for _, id in ipairs(sorted) do
        if id > last then
            parts[#parts + 1] = Base36(id - last)
            last = id
        end
    end
    return table.concat(parts, ",")
end

function Comm.UnpackIDs(text)
    local ids, last = {}, 0
    for part in (text or ""):gmatch("[^,]+") do
        local gap = tonumber(part, 36)
        if not gap then
            return nil
        end
        last = last + gap
        ids[#ids + 1] = last
    end
    return ids
end

function Comm.Debug(p)
    p(
        "party messages: sent",
        stats.sent,
        " received",
        stats.received,
        " dropped",
        stats.rejected,
        " last dropped:",
        stats.lastReject
    )
    local log = ns.chardb and ns.chardb.debug and ns.chardb.debug.partyLog or {}
    p("party log:", #log, "lines")
    for i = math.max(1, #log - 9), #log do
        p(date("%H:%M:%S", log[i].loggedAt), log[i].text)
    end
end
