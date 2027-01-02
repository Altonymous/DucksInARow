local ns = {}
assert(loadfile("Groups.lua"))("DucksInARow", ns)
local G = ns.Groups
local tags = { elite = 1, dungeon = 81, raid = 62 }
local failed = 0
local function eq(got, want, name)
    local a, b = table.concat(got, ","), table.concat(want, ",")
    if a ~= b then
        failed = failed + 1
        print("FAIL " .. name .. ": got " .. a .. " want " .. b)
    end
end

eq(G.Of({ difficulty = 2 }, tags), { "yellow" }, "plain yellow quest")
eq(
    G.Of({ difficulty = 3, isElite = true, tagID = 1 }, tags),
    { "orange", "elite" },
    "elite by flag and tag counts once"
)
eq(G.Of({ difficulty = 4, tagID = 81 }, tags), { "red", "dungeon" }, "dungeon tag")
eq(
    G.Of({ difficulty = 0, tagID = 62, suggestedGroup = 5, repeatable = true }, tags),
    { "grey", "raid", "group", "repeatable" },
    "raid, group, repeatable"
)
eq(
    G.Of({ difficulty = 1, suggestedGroup = 1 }, {}),
    { "green" },
    "a group of one is no group; missing tag IDs match nothing"
)

local by = G.Collect({
    { questID = 1, difficulty = 2 },
    { questID = 2, difficulty = 2, isElite = true },
    { questID = 3, difficulty = 1 },
}, tags)
local ids = function(l)
    local t = {}
    for i, q in ipairs(l) do
        t[i] = q.questID
    end
    return t
end
eq(ids(by.yellow), { 1, 2 }, "collect keeps log order")
eq(ids(by.elite), { 2 }, "collect elite")
eq(ids(by.dungeon), {}, "empty group exists")

local fit, left = G.Fit({ 1, 2, 3, 4 }, 23, 25)
eq(fit, { 1, 2 }, "fit under the cap")
eq({ left }, { 2 }, "left over counted")
fit, left = G.Fit({ 1 }, 30, 25)
eq(fit, {}, "over the cap already")

if failed > 0 then
    print(failed .. " failed")
    os.exit(1)
end
print("all group tests passed")
