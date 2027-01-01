local addonName, ns = ...
local Comm, PartyLogic = ns.Comm, ns.PartyLogic

local Party = {}
ns.Party = Party

-- A member who has said nothing this long after joining is taken to have no addon.
Party.PLAIN_GRACE = 8
-- After a reload or a join the game answers "not on it" for every quest until
-- the party's quest data arrives, so a member without the addon is still being
-- read until it says yes once, or this long passes.
Party.READ_MAX = 60
Party.FORGET_DAYS = 30

local SETTINGS = {
    acceptPartyShares = true,
    shareMineOnHoldHands = true,
    autoShareWithListed = true,
    sayWhyInPartyChat = true,
    oneClickSharing = false,
}

local saved
-- Members heard from this session; saved members not yet heard are stale.
local fresh, heard, completed = {}, {}, {}
local firstSeen, answered, lastGood, blankSince = {}, {}, {}, {}
local completedSentTo = {}
local myCompleted = {}
local listeners = {}
local stats = { hellos = 0, lists = 0 }
Party.stats = stats

local function Me()
    return Comm.Key(UnitName("player"))
end

local function Units()
    local units = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            units[#units + 1] = "raid" .. i
        end
    else
        for i = 1, GetNumSubgroupMembers() do
            units[#units + 1] = "party" .. i
        end
    end
    return units
end

function Party.Present()
    local names, me = {}, Me()
    for _, unit in ipairs(Units()) do
        local name = Comm.Key(UnitName(unit))
        if name and name ~= me then
            names[name] = unit
        end
    end
    return names
end

function Party.UnitFor(name)
    return Party.Present()[name]
end

function Party.InGroup()
    return IsInGroup()
end

local function Connected(unit)
    if not UnitIsConnected then
        return true
    end
    local ok, on = pcall(UnitIsConnected, unit)
    if not ok or (issecretvalue and issecretvalue(on)) then
        return true
    end
    return on and true or false
end

-- The game tells every client which quests the party is on, so this works
-- without the other player's addon. nil when the game will not say.
local function UnitOnQuest(unit, questID)
    if not (C_QuestLog and C_QuestLog.IsUnitOnQuest) then
        return nil
    end
    local ok, on = pcall(C_QuestLog.IsUnitOnQuest, unit, questID)
    if not ok or (issecretvalue and issecretvalue(on)) then
        return nil
    end
    return on and true or false
end

function Party.Settings()
    return saved.settings
end

function Party.AutoShareOn()
    local present = Party.Present()
    return PartyLogic.AutoApplies(saved.settings.autoShareWithListed, saved.autoShareCharacters, present)
end

function Party.Held()
    return saved.uncheckedQuests
end

-- This player's own log, in the shape of a party member.
function Party.Mine()
    local quests, list = {}, {}
    local pushable = C_QuestLog.IsPushableQuest
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader and not info.isHidden and info.questID then
            local id = info.questID
            local entry = {
                questID = id,
                cannotShare = pushable and not pushable(id) or false,
                readyToTurnIn = C_QuestLog.IsComplete and C_QuestLog.IsComplete(id) or false,
            }
            quests[id] = entry
            list[#list + 1] = entry
        end
    end
    local _, race = UnitRace("player")
    local _, class = UnitClass("player")
    return {
        name = Me(),
        quests = quests,
        done = myCompleted,
        auto = Party.AutoShareOn(),
        level = UnitLevel("player"),
        race = race,
        class = class,
        list = list,
    }
end

local function PlainMember(unit, name, mine)
    local quests, unknown, any = {}, {}, false
    for id in pairs(mine) do
        local on = UnitOnQuest(unit, id)
        if on then
            quests[id] = { cannotShare = false, readyToTurnIn = false }
            any = true
        elseif on == nil or not answered[name] then
            unknown[id] = true
        end
    end
    -- The game's party quest data also goes blank for a while, such as right
    -- after a share: every answer is "no". A blank read keeps the last good one
    -- for up to READ_MAX, then shows as checking.
    if any then
        lastGood[name], blankSince[name] = quests, nil
    elseif answered[name] and lastGood[name] then
        blankSince[name] = blankSince[name] or GetTime()
        if GetTime() - blankSince[name] < Party.READ_MAX then
            quests = {}
            for id, entry in pairs(lastGood[name]) do
                if mine[id] then
                    quests[id] = entry
                end
            end
        else
            for id in pairs(mine) do
                unknown[id] = true
            end
        end
    end
    local _, race = UnitRace(unit)
    local _, class = UnitClass(unit)
    return {
        name = name,
        plain = true,
        quests = quests,
        unknown = unknown,
        level = UnitLevel(unit),
        race = race,
        class = class,
    }
end

local function GameAnswered(unit, name, mine)
    if answered[name] then
        return true
    end
    for id in pairs(mine) do
        if UnitOnQuest(unit, id) then
            answered[name] = true
            Comm.Log(
                ("%s: quest log read %ds after joining"):format(
                    name,
                    math.floor(GetTime() - (firstSeen[name] or GetTime()))
                )
            )
            return true
        end
    end
    return false
end

local function PlainReady(unit, name, mine, now)
    local seen = firstSeen[name]
    if not seen or now - seen < Party.PLAIN_GRACE then
        return false
    end
    return GameAnswered(unit, name, mine) or now - seen >= Party.READ_MAX
end

local function SavedMember(name, mine)
    local s = saved.members[name]
    if not (s and s.hasAddon) then
        return nil
    end
    completed[name] = completed[name] or Comm.UnpackIDs(s.completedQuestIDsPacked) or {}
    local done = {}
    for _, id in ipairs(completed[name]) do
        done[id] = true
    end
    local m = {
        name = name,
        quests = s.quests,
        done = done,
        level = s.level,
        race = s.race,
        class = s.class,
        auto = s.autoShareOn,
        lastSeenAt = s.lastSeenAt,
    }
    -- A remembered list shows as checking until this session's list lands.
    if not fresh[name] then
        m.unknown = {}
        for id in pairs(mine) do
            m.unknown[id] = true
        end
    end
    return m
end

-- Me first, then everyone present, by name: from their addon's list, their
-- remembered list, or the game's reading when they have no addon.
function Party.Members()
    local mine = Party.Mine()
    local list = { mine }
    local present, names = Party.Present(), {}
    for name in pairs(present) do
        names[#names + 1] = name
    end
    table.sort(names)
    local now = GetTime()
    for _, name in ipairs(names) do
        local unit = present[name]
        -- A remembered member who stays silent may have dropped the addon,
        -- so after READ_MAX the game's reading takes over.
        local waited = now - (firstSeen[name] or now)
        local m = (heard[name] or waited < Party.READ_MAX) and SavedMember(name, mine.quests)
        if m then
            m.offline = not Connected(unit)
            list[#list + 1] = m
        elseif Connected(unit) and PlainReady(unit, name, mine.quests, now) then
            list[#list + 1] = PlainMember(unit, name, mine.quests)
        end
    end
    return list
end

-- Members still being read: no addon heard yet, and not yet judged without one.
function Party.Checking()
    local out, now, mine = {}, GetTime(), nil
    for name, unit in pairs(Party.Present()) do
        local s = saved.members[name]
        if not (s and s.hasAddon) and firstSeen[name] and Connected(unit) then
            mine = mine or Party.Mine().quests
            if not PlainReady(unit, name, mine, now) then
                out[#out + 1] = name
            end
        end
    end
    table.sort(out)
    return out
end

function Party.Rows(members)
    return PartyLogic.Review(members or Party.Members(), saved.uncheckedQuests, ns.Where and ns.Where.Prereq)
end

function Party.OnChange(fn)
    listeners[#listeners + 1] = fn
end

local pending
function Party.Changed()
    if pending then
        return
    end
    pending = true
    C_Timer.After(0.2, function()
        pending = false
        for _, fn in ipairs(listeners) do
            fn()
        end
    end)
end

local function Remember(name, fields)
    local s = saved.members[name] or { quests = {}, completedQuestIDsPacked = "" }
    saved.members[name] = s
    for k, v in pairs(fields) do
        s[k] = v
    end
    s.lastSeenAt = time()
    return s
end

-- QUEST_LOG_UPDATE fires constantly, so an unchanged list is not sent again
-- unless someone new needs it.
local lastSent
local function SendQuests(force)
    local list = Party.Mine().list
    local parts = {}
    for i, e in ipairs(list) do
        parts[i] = e.questID .. (e.cannotShare and "!" or "") .. (e.readyToTurnIn and "*" or "")
    end
    table.sort(parts)
    local signature = table.concat(parts, ",")
    if signature == lastSent and not force then
        return
    end
    if Comm.Send("questList", { quests = list }) then
        lastSent = signature
    end
end

local pendingQuests
local function ScheduleQuests()
    if pendingQuests then
        return
    end
    pendingQuests = true
    C_Timer.After(2, function()
        pendingQuests = false
        SendQuests()
        Party.Changed()
    end)
end

local function SayHello()
    local _, race = UnitRace("player")
    local _, class = UnitClass("player")
    Comm.Send(
        "hello",
        {
            addonVersion = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")
                or "?",
            level = UnitLevel("player"),
            race = race or "",
            class = class or "",
            autoShareOn = Party.AutoShareOn(),
        }
    )
    ScheduleQuests()
end

function Party.AutoChanged()
    if IsInGroup() then
        SayHello()
    end
    Party.Changed()
end

local function OnHello(name, msg)
    stats.hellos = stats.hellos + 1
    heard[name] = true
    Remember(
        name,
        {
            hasAddon = true,
            protocolVersion = msg.protocol,
            level = msg.level,
            race = msg.race,
            class = msg.class,
            autoShareOn = msg.autoShareOn,
        }
    )
    SendQuests(true)
    if not completedSentTo[name] then
        completedSentTo[name] = true
        local ids = {}
        for id in pairs(myCompleted) do
            ids[#ids + 1] = id
        end
        Comm.Send("completedList", { completedQuestIDsPacked = Comm.PackIDs(ids) })
    end
    Party.Changed()
end

local function OnQuestList(name, msg)
    stats.lists = stats.lists + 1
    local quests = {}
    for _, e in ipairs(msg.quests) do
        quests[e.questID] = { cannotShare = e.cannotShare, readyToTurnIn = e.readyToTurnIn }
    end
    Remember(name, { hasAddon = true, quests = quests })
    fresh[name] = true
    Party.Changed()
end

local function OnCompletedList(name, msg)
    local ids = Comm.UnpackIDs(msg.completedQuestIDsPacked)
    if not ids then
        return Comm.Log("Unreadable finished list from " .. name)
    end
    Remember(name, { hasAddon = true, completedQuestIDsPacked = msg.completedQuestIDsPacked })
    completed[name] = ids
    Party.Changed()
end

local function OnCompletedOne(name, msg)
    local ids = completed[name]
        or Comm.UnpackIDs(saved.members[name] and saved.members[name].completedQuestIDsPacked)
        or {}
    ids[#ids + 1] = msg.questID
    completed[name] = ids
    Remember(name, { completedQuestIDsPacked = Comm.PackIDs(ids) })
    Party.Changed()
end

-- Starts each newcomer's grace clock, so a quiet member is only taken to have
-- no addon once their addon has had time to answer.
local function TrackArrivals(present)
    local now = GetTime()
    for name in pairs(present) do
        if not firstSeen[name] then
            firstSeen[name] = now
            C_Timer.After(Party.PLAIN_GRACE + 0.5, Party.Changed)
            C_Timer.After(Party.READ_MAX + 0.5, Party.Changed)
            local s = saved.members[name]
            if s then
                s.lastSeenAt = time()
            end
        end
    end
    for name in pairs(firstSeen) do
        if not present[name] then
            firstSeen[name], answered[name], lastGood[name], blankSince[name] = nil, nil, nil, nil
            fresh[name], heard[name], completedSentTo[name] = nil, nil, nil
        end
    end
end

local function OnRoster()
    local present = Party.Present()
    TrackArrivals(present)
    for name, unit in pairs(present) do
        if not saved.members[name] then
            local _, race = UnitRace(unit)
            local _, class = UnitClass(unit)
            Remember(name, { hasAddon = false, level = UnitLevel(unit), race = race, class = class })
        end
    end
    if IsInGroup() then
        SayHello()
    end
    Party.Changed()
end

function Party.Forget(now)
    local cutoff = (now or time()) - Party.FORGET_DAYS * 86400
    for name, s in pairs(saved.members) do
        if (s.lastSeenAt or 0) < cutoff then
            saved.members[name] = nil
            completed[name] = nil
        end
    end
end

local function LoadCompleted()
    myCompleted = {}
    local ids = C_QuestLog.GetAllCompletedQuestIDs and C_QuestLog.GetAllCompletedQuestIDs() or {}
    for _, id in ipairs(ids) do
        myCompleted[id] = true
    end
end

function Party.Init(db)
    db.party = db.party or {}
    saved = db.party
    saved.settings = saved.settings or {}
    for k, v in pairs(SETTINGS) do
        if saved.settings[k] == nil then
            saved.settings[k] = v
        end
    end
    saved.autoShareCharacters = saved.autoShareCharacters or {}
    saved.uncheckedQuests = saved.uncheckedQuests or {}
    saved.whisperNotices = saved.whisperNotices or {}
    saved.members = saved.members or {}
    Party.Forget()
    LoadCompleted()
    TrackArrivals(Party.Present())
    if IsInGroup() then
        SayHello()
    end
end

function Party.Debug(p)
    local present = Party.Present()
    local names = {}
    for name in pairs(saved.members) do
        names[#names + 1] = name
    end
    table.sort(names)
    p(
        "in group:",
        tostring(IsInGroup()),
        " remembered:",
        #names,
        " hellos heard:",
        stats.hellos,
        " lists heard:",
        stats.lists
    )
    for _, name in ipairs(names) do
        local s = saved.members[name]
        local count = 0
        for _ in pairs(s.quests or {}) do
            count = count + 1
        end
        p(
            ("%s: %s, %s, %d quests, %d finished, last seen %s%s"):format(
                name,
                s.hasAddon and "addon" or "no addon",
                present[name] and "here" or "away",
                count,
                #(completed[name] or Comm.UnpackIDs(s.completedQuestIDsPacked) or {}),
                date("%Y-%m-%d", s.lastSeenAt or 0),
                fresh[name] and ", list fresh" or ""
            )
        )
    end
    local rows = Party.Rows()
    p("quests someone lacks:", #rows, " can be sent now:", ns.PartyLogic.ShareCount(rows))
    local checking = Party.Checking()
    if #checking > 0 then
        p("still reading:", table.concat(checking, ", "))
    end
    Comm.Debug(p)
end

Comm.On("hello", OnHello)
Comm.On("questList", OnQuestList)
Comm.On("completedList", OnCompletedList)
Comm.On("completedOne", OnCompletedOne)

local events = CreateFrame("Frame")
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "UNIT_QUEST_LOG_CHANGED" }) do
    events:RegisterEvent(e)
end
events:SetScript("OnEvent", function(_, event, arg1)
    if not saved then
        return
    end
    if event == "GROUP_ROSTER_UPDATE" then
        OnRoster()
    elseif event == "QUEST_LOG_UPDATE" then
        if IsInGroup() then
            ScheduleQuests()
        end
    elseif event == "QUEST_TURNED_IN" then
        if arg1 then
            myCompleted[arg1] = true
            Comm.Send("completedOne", { questID = arg1 })
        end
        if IsInGroup() then
            ScheduleQuests()
        end
    elseif event == "UNIT_QUEST_LOG_CHANGED" then
        Party.Changed()
    end
end)

-- The game may fill in the party's quest data without an event this addon
-- hears, so look again while anyone is still being read.
C_Timer.NewTicker(2, function()
    if saved and IsInGroup() and #Party.Checking() > 0 then
        Party.Changed()
    end
end)
