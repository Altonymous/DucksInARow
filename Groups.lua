local _, ns = ...
ns = ns or {}

local Groups = {}
ns.Groups = Groups

-- Order and names of the gear menu's groups; false marks a divider.
Groups.LIST = {
    { key = "grey", name = "Grey" },
    { key = "green", name = "Green" },
    { key = "yellow", name = "Yellow" },
    { key = "orange", name = "Orange" },
    { key = "red", name = "Red" },
    false,
    { key = "elite", name = "Elite" },
    { key = "dungeon", name = "Dungeon" },
    { key = "raid", name = "Raid" },
    { key = "group", name = "Group" },
    { key = "repeatable", name = "Repeatable" },
}

-- Enum.RelativeContentDifficulty: Trivial, Easy, Fair, Difficult, Impossible,
-- the colours GetDifficultyColor gives the log's titles.
local BY_DIFFICULTY = { [0] = "grey", [1] = "green", [2] = "yellow", [3] = "orange", [4] = "red" }

-- q: { difficulty, tagID, isElite, suggestedGroup, repeatable }.
-- tags: { elite, dungeon, raid } tag IDs (Constants.QuestConsts), the ones
-- Forever's log prints as "(Elite)", "(Dungeon)", "(Raid)".
function Groups.Of(q, tags)
    local keys = {}
    local colour = BY_DIFFICULTY[q.difficulty]
    if colour then
        keys[#keys + 1] = colour
    end
    if q.isElite or (q.tagID ~= nil and q.tagID == tags.elite) then
        keys[#keys + 1] = "elite"
    end
    if q.tagID ~= nil and q.tagID == tags.dungeon then
        keys[#keys + 1] = "dungeon"
    end
    if q.tagID ~= nil and q.tagID == tags.raid then
        keys[#keys + 1] = "raid"
    end
    if (q.suggestedGroup or 0) > 1 then
        keys[#keys + 1] = "group"
    end
    if q.repeatable then
        keys[#keys + 1] = "repeatable"
    end
    return keys
end

-- quests: in log order. Returns key -> list of quests, in log order.
function Groups.Collect(quests, tags)
    local by = {}
    for _, g in ipairs(Groups.LIST) do
        if g then
            by[g.key] = {}
        end
    end
    for _, q in ipairs(quests) do
        for _, key in ipairs(Groups.Of(q, tags)) do
            local list = by[key]
            list[#list + 1] = q
        end
    end
    return by
end

-- How many of wanted (quest IDs not yet tracked) fit under the cap.
function Groups.Fit(wanted, tracking, cap)
    local room = math.max(0, cap - tracking)
    if #wanted <= room then
        return wanted, 0
    end
    local fit = {}
    for i = 1, room do
        fit[i] = wanted[i]
    end
    return fit, #wanted - room
end

return Groups
