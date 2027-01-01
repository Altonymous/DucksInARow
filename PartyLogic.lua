local _, ns = ...
local PartyLogic = {}
ns.PartyLogic = PartyLogic

-- No game calls in this file, so every rule is tested outside the game.
--
-- A member: { name, quests = { [questID] = { cannotShare, readyToTurnIn } },
--   done = { [questID] = true } or nil when not known, plain = true when the
--   member has no addon, auto = true when their auto-share is on for this
--   party, unknown = { [questID] = true } while the game has not answered,
--   level }.

-- A member who already finished a quest never counts as lacking it.
function PartyLogic.Diff(members)
    local seen, order = {}, {}
    for _, m in ipairs(members) do
        for id in pairs(m.quests) do
            if not seen[id] then
                seen[id] = true
                order[#order + 1] = id
            end
        end
    end
    table.sort(order)
    local rows = {}
    for _, id in ipairs(order) do
        local has, lacks = {}, {}
        for _, m in ipairs(members) do
            if m.quests[id] then
                has[#has + 1] = m.name
            elseif not (m.done and m.done[id]) then
                lacks[#lacks + 1] = m.name
            end
        end
        if #lacks > 0 then
            rows[#rows + 1] = { questID = id, has = has, lacks = lacks }
        end
    end
    return rows
end

-- prereq(questID) returns the quests of which any one (single) or all (group)
-- must be done first. Returns the ones the member still has to finish; none
-- when they are free to take it or nothing is known.
local function MissingPrereqs(member, questID, prereq)
    local missing = {}
    if not prereq or not member.done then
        return missing
    end
    local single, group = prereq(questID)
    for _, id in ipairs(group or {}) do
        if id > 0 and not member.done[id] then
            missing[#missing + 1] = id
        end
    end
    if single and #single > 0 then
        local listed, any = {}, false
        for _, id in ipairs(single) do
            if id > 0 then
                listed[#listed + 1] = id
                if member.done[id] then
                    any = true
                end
            end
        end
        if #listed > 0 and not any then
            for _, id in ipairs(listed) do
                missing[#missing + 1] = id
            end
        end
    end
    return missing
end

-- "A", "one of: A, B" or "all of: A, B"; nil when the quest needs none first.
function PartyLogic.PrereqText(single, group, title)
    local function Names(ids)
        local out = {}
        for _, id in ipairs(ids or {}) do
            if id > 0 then
                out[#out + 1] = title(id)
            end
        end
        return out
    end
    local g, s = Names(group), Names(single)
    local parts = {}
    if #g == 1 then
        parts[#parts + 1] = g[1]
    elseif #g > 1 then
        parts[#parts + 1] = "all of: " .. table.concat(g, ", ")
    end
    if #s == 1 then
        parts[#parts + 1] = s[1]
    elseif #s > 1 then
        parts[#parts + 1] = "one of: " .. table.concat(s, ", ")
    end
    if #parts == 0 then
        return nil
    end
    return table.concat(parts, "; ")
end

local WHY = {
    done = "has already completed it",
    invalid = "cannot take it yet",
    declined = "declined it",
    full = "has a full quest log",
    busy = "was busy",
    dead = "is dead",
    refused = "turned it down",
}

-- Why a share did not land. kind is what the game said, or nil when it said
-- nothing; needs is PrereqText or nil.
function PartyLogic.WhyNot(kind, needs)
    local why = WHY[kind]
    if why then
        if kind == "invalid" and needs then
            why = "needs " .. needs .. " first"
        end
        return why
    end
    return "did not take it (declined or full log)" .. (needs and (", or it needs " .. needs .. " first") or "")
end

local function Find(members, name)
    for _, m in ipairs(members) do
        if m.name == name then
            return m
        end
    end
end

-- Every quest someone lacks, with what can be done about it: "share" (a
-- holder with the addon can send it), "chain" (everyone lacking it needs an
-- earlier quest first) or "noshare". held: quests marked "Don't share".
function PartyLogic.Review(members, held, prereq)
    local rows = PartyLogic.Diff(members)
    for _, row in ipairs(rows) do
        row.held = held and held[row.questID] and true or false
        for _, name in ipairs(row.has) do
            local m = Find(members, name)
            local entry = m and m.quests[row.questID]
            if m and not m.plain and not (type(entry) == "table" and entry.cannotShare) then
                row.sharer = name
                break
            end
        end
        row.to, row.blocked, row.needs = {}, {}, {}
        for _, name in ipairs(row.lacks) do
            local m = Find(members, name)
            local missing = m and MissingPrereqs(m, row.questID, prereq) or {}
            if m and #missing == 0 then
                row.to[#row.to + 1] = name
            else
                row.blocked[#row.blocked + 1] = name
                row.needs[name] = missing
            end
        end
        if not row.sharer then
            row.status = "noshare"
        elseif #row.to == 0 then
            row.status = "chain"
        else
            row.status = "share"
        end
    end
    return rows
end

-- Changes whenever who-lacks-what changes, so the screen redraws only then.
function PartyLogic.Signature(rows)
    local parts = {}
    for _, row in ipairs(rows) do
        parts[#parts + 1] = row.questID .. (row.held and "h" or "") .. ":" .. table.concat(row.lacks, "+")
    end
    return table.concat(parts, ",")
end

-- The quests this member sends, lowest ID first so the early steps of a
-- chain arrive first.
function PartyLogic.MyShares(rows, me)
    local list = {}
    for _, row in ipairs(rows) do
        if not row.held and row.status == "share" and row.sharer == me then
            list[#list + 1] = { questID = row.questID, to = row.to }
        end
    end
    return list
end

-- The Hold Hands button's number: quests someone lacks that can be sent now.
function PartyLogic.ShareCount(rows)
    local n = 0
    for _, row in ipairs(rows) do
        if not row.held and row.status == "share" then
            n = n + 1
        end
    end
    return n
end

-- Members without the addon never take a turn: they cannot answer one.
function PartyLogic.TurnOrder(members)
    local names = {}
    for _, m in ipairs(members) do
        if not m.plain then
            names[#names + 1] = m.name
        end
    end
    table.sort(names)
    return names
end

-- Who starts an automatic session: the first member by name whose auto-share
-- is on for this party and who has a quest to send. Every member's addon works
-- this out the same way, so only one starts it.
function PartyLogic.AutoStarter(rows, members)
    local auto = {}
    for _, m in ipairs(members) do
        auto[m.name] = m.auto and not m.plain
    end
    local first
    for _, row in ipairs(rows) do
        local name = row.sharer
        if not row.held and row.status == "share" and name and auto[name] and (not first or name < first) then
            first = name
        end
    end
    return first
end

-- Auto-share is on for this party when one of the listed characters is in it.
function PartyLogic.AutoApplies(enabled, listed, present)
    if not enabled then
        return false
    end
    for _, name in ipairs(listed or {}) do
        if present[name] then
            return true
        end
    end
    return false
end

local function Count(n, one, many)
    return n .. " " .. (n == 1 and one or many)
end

function PartyLogic.ResultLine(r)
    local parts = {}
    if r.shared > 0 then
        parts[#parts + 1] = "Shared " .. Count(r.shared, "quest.", "quests.")
    end
    if r.failed > 0 then
        parts[#parts + 1] = r.failed .. " could not be shared."
    end
    if r.skipped > 0 then
        parts[#parts + 1] = Count(r.skipped, "member", "members") .. " did not answer."
    end
    if #parts == 0 then
        return "Nothing to share."
    end
    return table.concat(parts, " ")
end

-- A quest this many levels under the member is a hint only.
PartyLogic.FAR_BELOW = 8
function PartyLogic.FarBelow(questLevel, memberLevel)
    return questLevel and memberLevel and questLevel > 0 and memberLevel - questLevel > PartyLogic.FAR_BELOW or false
end

-- The overlay on a lacking member's face, most urgent first. live holds the
-- quest being shared right now: { sharing = name, waiting = { [name] = true },
-- accepted = { [name] = true } }. info: { fromItem, level }.
function PartyLogic.Face(m, row, live, info)
    live, info = live or {}, info or {}
    local name = m.name
    if live.sharing == name then
        return "now"
    end
    if live.accepted and live.accepted[name] then
        return "got"
    end
    if live.waiting and live.waiting[name] then
        return "wait"
    end
    if row.held then
        return "held"
    end
    if m.unknown and m.unknown[row.questID] then
        return "check"
    end
    if row.status ~= "noshare" and row.needs[name] then
        return "lock"
    end
    if row.status == "noshare" then
        return info.fromItem and "item" or "noshare"
    end
    if PartyLogic.FarBelow(info.level, m.level) then
        return "low"
    end
    return "miss"
end

-- Quests others hold that you lack, for the "From your party" rows: one entry
-- per quest, the holder who can send it first, else any holder.
function PartyLogic.Offers(members, me)
    local mine = Find(members, me)
    if not mine then
        return {}
    end
    local list = {}
    for _, row in ipairs(PartyLogic.Diff(members)) do
        local lacking = false
        for _, name in ipairs(row.lacks) do
            if name == me then
                lacking = true
            end
        end
        if lacking then
            local from, plain
            for _, name in ipairs(row.has) do
                local m = Find(members, name)
                local entry = m.quests[row.questID]
                if not (type(entry) == "table" and entry.cannotShare) and (not from or plain and not m.plain) then
                    from, plain = name, m.plain
                end
            end
            if from then
                list[#list + 1] = { questID = row.questID, from = from, plain = plain or false }
            end
        end
    end
    return list
end
