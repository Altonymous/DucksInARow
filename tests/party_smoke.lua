-- Stubbed game with a party of Lark (has the addon) and Bram (does not).
-- Comm.lua runs on a stubbed AceComm that records what is sent.
local function check(ok, what)
    if not ok then
        error("FAILED: " .. what, 2)
    end
    print("ok  " .. what)
end

local now, clock = 100, 1798745000
GetTime = function()
    return now
end
time = function()
    return clock
end
date = os.date

local timers = {}
C_Timer = {
    After = function(_, f)
        timers[#timers + 1] = f
    end,
    NewTicker = function() end,
}
local function Flush()
    for _ = 1, 5 do
        local run = timers
        timers = {}
        for _, f in ipairs(run) do
            f()
        end
    end
end

local units = { player = { name = "Rowan", level = 12, race = "Human", class = "WARRIOR" } }
local function Join(unit, info)
    units[unit] = info
end
local grouped = false
IsInGroup = function()
    return grouped
end
IsInRaid = function()
    return false
end
GetNumSubgroupMembers = function()
    local n = 0
    for i = 1, 4 do
        if units["party" .. i] then
            n = i
        end
    end
    return n
end
GetNumGroupMembers = GetNumSubgroupMembers
UnitName = function(u)
    return units[u] and units[u].name
end
UnitLevel = function(u)
    return units[u] and units[u].level
end
UnitRace = function(u)
    return "x", units[u] and units[u].race
end
UnitClass = function(u)
    return "x", units[u] and units[u].class
end
UnitIsConnected = function(u)
    return units[u] and not units[u].offline
end
C_AddOns = {
    GetAddOnMetadata = function()
        return "0.2"
    end,
}

local myLog = { 65, 83 }
C_QuestLog = {
    GetNumQuestLogEntries = function()
        return #myLog + 1
    end,
    GetInfo = function(i)
        if i == 1 then
            return { isHeader = true, title = "Elwynn Forest" }
        end
        return { questID = myLog[i - 1] }
    end,
    IsPushableQuest = function(id)
        return id ~= 83
    end,
    IsComplete = function(id)
        return id == 65
    end,
    GetAllCompletedQuestIDs = function()
        return { 60, 61 }
    end,
    IsUnitOnQuest = function(unit, id)
        local on = units[unit] and units[unit].on
        if on == nil then
            return false
        end
        return on[id] and true or false
    end,
}

local eventFrames = {}
CreateFrame = function()
    local f = { events = {} }
    function f:RegisterEvent(e)
        self.events[e] = true
    end
    function f:SetScript(_, fn)
        self.onEvent = fn
    end
    eventFrames[#eventFrames + 1] = f
    return f
end
local function Fire(event, ...)
    for _, f in ipairs(eventFrames) do
        if f.events[event] and f.onEvent then
            f.onEvent(f, event, ...)
        end
    end
end

-- Stubbed Ace libraries: messages pass as table references.
local sent, receiver = {}, nil
local store = {}
LibStub = function(name)
    if name == "AceComm-3.0" then
        return {
            Embed = function(_, target)
                receiver = target
                function target:RegisterComm() end
                function target:SendCommMessage(_, text)
                    sent[#sent + 1] = store[text]
                end
            end,
        }
    end
    return {
        Serialize = function(_, t)
            store[#store + 1] = t
            return #store
        end,
        Deserialize = function(_, key)
            return true, store[key]
        end,
    }
end

local ns = {}
for _, file in ipairs({ "Comm.lua", "PartyLogic.lua", "Party.lua" }) do
    assert(loadfile(file))("DucksInARow", ns)
end
local Party, Comm = ns.Party, ns.Comm

local function Receive(sender, msg)
    msg.protocol = 1
    store[#store + 1] = msg
    receiver:OnCommReceived("DucksInARow", #store, "PARTY", sender)
end
local function Sent(kind)
    local out = {}
    for _, m in ipairs(sent) do
        if m.kind == kind then
            out[#out + 1] = m
        end
    end
    return out
end
local function Find(list, name)
    for _, m in ipairs(list) do
        if m.name == name then
            return m
        end
    end
end

local changes = 0
Party.OnChange(function()
    changes = changes + 1
end)

local db = {
    party = {
        members = {
            Wren = {
                hasAddon = true,
                level = 10,
                race = "Gnome",
                class = "MAGE",
                lastSeenAt = clock - 3 * 86400,
                quests = { [83] = { cannotShare = false, readyToTurnIn = false } },
                completedQuestIDsPacked = "1o",
            },
            Old = { hasAddon = true, lastSeenAt = clock - 31 * 86400, quests = {}, completedQuestIDsPacked = "" },
        },
    },
}
ns.chardb = {}
Party.Init(db)
check(db.party.members.Old == nil and db.party.members.Wren, "forgotten after 30 days; three days is kept")
check(
    db.party.settings.acceptPartyShares == true and db.party.settings.oneClickSharing == false,
    "settings get their defaults"
)
check(#sent == 0, "nothing sent while solo")
check(#Party.Members() == 1, "solo: only me")

local mine = Party.Mine()
check(mine.quests[83].cannotShare == true and mine.quests[65].readyToTurnIn == true, "my own log read with its flags")
check(mine.done[60] and mine.race == "Human" and mine.class == "WARRIOR", "my finished quests, race and class")

-- Lark and Bram join.
grouped = true
Join("party1", { name = "Lark", level = 11, race = "NightElf", class = "DRUID", on = {} })
Join("party2", { name = "Bram", level = 12, race = "Dwarf", class = "HUNTER" })
Fire("GROUP_ROSTER_UPDATE")
Flush()
check(
    #Sent("hello") == 1 and Sent("hello")[1].class == "WARRIOR" and Sent("hello")[1].addonVersion == "0.2",
    "hello sent on joining"
)
check(#Sent("questList") == 1 and #Sent("questList")[1].quests == 2, "my quest list follows")
check(db.party.members.Bram and db.party.members.Bram.hasAddon == false, "newcomers are remembered")
check(table.concat(Party.Checking(), ",") == "Bram,Lark", "both still being read")

Fire("QUEST_LOG_UPDATE")
Flush()
check(#Sent("questList") == 1, "an unchanged list is not sent again")

Receive(
    "Lark Fennwick",
    { kind = "hello", addonVersion = "0.2", level = 11, race = "NightElf", class = "DRUID", autoShareOn = true }
)
check(#Sent("questList") == 2, "a hello gets my list again")
check(
    #Sent("completedList") == 1 and Sent("completedList")[1].completedQuestIDsPacked == Comm.PackIDs({ 60, 61 }),
    "and my finished list, once"
)
Receive(
    "Lark Fennwick",
    { kind = "hello", addonVersion = "0.2", level = 11, race = "NightElf", class = "DRUID", autoShareOn = true }
)
check(#Sent("completedList") == 1, "the finished list is sent once per member")
check(table.concat(Party.Checking(), ",") == "Bram", "Lark is heard from")
local lark = Find(Party.Members(), "Lark")
check(lark and lark.unknown and lark.unknown[65], "Lark shows as checking until her list lands")

Receive(
    "Lark Fennwick",
    { kind = "questList", quests = { { questID = 65, cannotShare = false, readyToTurnIn = false } } }
)
Receive("Lark Fennwick", { kind = "completedList", completedQuestIDsPacked = Comm.PackIDs({ 20, 30 }) })
lark = Find(Party.Members(), "Lark")
check(
    lark.unknown == nil and lark.quests[65] and lark.done[30] and lark.auto == true,
    "Lark's list, finished quests and auto-share"
)
check(db.party.members.Lark.level == 11 and db.party.members.Lark.lastSeenAt == clock, "saved with when she was seen")

-- Bram has no addon: judged after the grace, once the game says he is on something.
check(Find(Party.Members(), "Bram") == nil, "Bram is not judged during the grace")
now = now + 9
units.party2.on = { [83] = true }
local bram = Find(Party.Members(), "Bram")
check(bram and bram.plain and bram.quests[83] and not bram.quests[65], "Bram read through the game")
check(#Party.Checking() == 0, "nobody left to read")

local rows = Party.Rows()
check(#rows == 2, "two quests someone lacks")
check(rows[1].questID == 65 and table.concat(rows[1].lacks, ",") == "Bram", "Bram lacks 65")
check(
    rows[2].questID == 83 and table.concat(rows[2].lacks, ",") == "Lark" and rows[2].status == "noshare",
    "Lark lacks 83, which the game will not share"
)

Receive("Lark Fennwick", { kind = "completedOne", questID = 83 })
rows = Party.Rows()
check(#rows == 1, "Lark turned 83 in, so she no longer lacks it")
check(db.party.members.Lark.completedQuestIDsPacked == Comm.PackIDs({ 20, 30, 83 }), "her finished list is saved")

db.party.uncheckedQuests[65] = 1
check(Party.Rows()[1].held, "a Don't share quest is held")
db.party.uncheckedQuests[65] = nil

Fire("QUEST_TURNED_IN", 65)
check(#Sent("completedOne") == 1 and Sent("completedOne")[1].questID == 65, "turning in tells the party")

-- Lark leaves and comes back: her remembered list shows at once, as checking.
units.party1 = nil
Fire("GROUP_ROSTER_UPDATE")
check(Find(Party.Members(), "Lark") == nil, "gone after leaving")
Join("party1", { name = "Lark", level = 11, race = "NightElf", class = "DRUID" })
Fire("GROUP_ROSTER_UPDATE")
lark = Find(Party.Members(), "Lark")
check(lark and lark.quests[65] and lark.unknown[65], "remembered list at once, marked checking")
now = now + 61
check(Find(Party.Members(), "Lark").plain, "silent past the read limit: read through the game instead")

units.party2.offline = true
check(Find(Party.Members(), "Bram") == nil, "an offline member without the addon is not judged")

local printed = {}
Party.Debug(function(...)
    printed[#printed + 1] = table.concat({ ... }, " ")
end)
local report = table.concat(printed, "\n")
check(report:find("Lark: addon, here, 1 quests, 3 finished", 1, true), "debug lists Lark")
check(
    report:find("Wren: addon, away", 1, true) and report:find("Bram: no addon, here", 1, true),
    "debug lists the others"
)
check(changes > 0, "listeners told of changes")

print("party smoke passed")
