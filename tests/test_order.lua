local ns = {}
assert(loadfile("Order.lua"))("DucksInARow", ns)
local Order = ns.Order

local failed = 0
local function eq(got, want, name)
    local a, b = table.concat(got, ","), table.concat(want, ",")
    if a ~= b then
        failed = failed + 1
        print("FAIL " .. name .. ": got " .. a .. " want " .. b)
    end
end

eq(Order.Hold({}, { "a", "b", "c" }), { "a", "b", "c" }, "first pass takes the game's order")
eq(Order.Hold({ "a", "b", "c" }, { "c", "a", "b" }), { "a", "b", "c" }, "a re-sort changes nothing")
eq(Order.Hold({ "a", "b", "c" }, { "c", "b" }), { "b", "c" }, "a gone key drops out")
eq(Order.Hold({ "a", "c" }, { "c", "a", "b" }), { "a", "b", "c" }, "a new key goes after its game neighbour above")
eq(
    Order.Hold({ "a", "c" }, { "b", "c", "a" }),
    { "a", "b", "c" },
    "a new key at the top goes before its neighbour below"
)
eq(Order.Hold({ "a" }, { "x", "y", "a" }), { "x", "y", "a" }, "a run of new keys keeps the game's order")
eq(Order.Hold({}, {}), {}, "empty log")

local function H(t)
    return { isHeader = true, title = t }
end
local function Q(id)
    return { questID = id }
end

local state = Order.NewState()
Order.Observe(state, { H("Elwynn"), Q(1), Q(2), H("Westfall"), Q(3) })
eq(state.headers, { "Elwynn", "Westfall" }, "headers seen at login")
Order.Observe(state, { H("Westfall"), Q(3), Q(4), H("Elwynn"), Q(2), Q(1) })
eq(state.headers, { "Elwynn", "Westfall" }, "headers hold after a map re-sort")
eq(state.quests.Elwynn, { 1, 2 }, "quests hold inside a zone")
eq(state.quests.Westfall, { 3, 4 }, "a new quest joins its zone")

local function block(title, ids, titles)
    local b = { title = title, header = "h:" .. title, quests = {} }
    for i, id in ipairs(ids) do
        b.quests[i] = { questID = id, title = titles and titles[i], row = "q" .. id }
    end
    return b
end
local shown = { block("Westfall", { 4, 3 }, { "Zeta", "Alpha" }), block("Elwynn", { 2, 1 }, { "Beta", "Apple" }) }
eq(Order.Arrange(state, "steady", shown), { "h:Elwynn", "q1", "q2", "h:Westfall", "q3", "q4" }, "steady arranges rows")
eq(Order.Arrange(state, "alpha", shown), { "h:Elwynn", "q1", "q2", "h:Westfall", "q3", "q4" }, "alpha arranges rows")
eq(Order.Arrange(state, "game", shown), { "h:Westfall", "q4", "q3", "h:Elwynn", "q2", "q1" }, "game order untouched")
local tracked = { [2] = true, [4] = true }
eq(
    Order.Arrange(state, "steady", shown, tracked),
    { "h:Elwynn", "q2", "q1", "h:Westfall", "q4", "q3" },
    "tracked quests lead their zone"
)
eq(
    Order.Arrange(state, "game", shown, { [3] = true }),
    { "h:Westfall", "q3", "q4", "h:Elwynn", "q2", "q1" },
    "tracked first works on the game's order"
)
local three = { block("Elwynn", { 1, 2, 5 }) }
Order.Observe(state, { H("Elwynn"), Q(1), Q(2), Q(5), H("Westfall"), Q(3), Q(4) })
eq(
    Order.Arrange(state, "steady", three, { [5] = true, [2] = true }),
    { "h:Elwynn", "q2", "q5", "q1" },
    "tracked keep steady order among themselves"
)
eq(
    Order.Arrange(state, "steady", three, {}),
    { "h:Elwynn", "q1", "q2", "q5" },
    "untracked quests return to their place"
)
local unseen = { block("Duskwood", { 9 }), block("Elwynn", { 1 }) }
eq(
    Order.Arrange(state, "steady", unseen),
    { "h:Elwynn", "q1", "h:Duskwood", "q9" },
    "an unseen zone goes after the held ones"
)

local fixes = Order.HeaderFixes(
    { Elwynn = false, Westfall = true },
    {
        { title = "Elwynn", isCollapsed = true },
        { title = "Westfall", isCollapsed = true },
        { title = "Duskwood", isCollapsed = true },
    }
)
local got = {}
for _, f in ipairs(fixes) do
    got[#got + 1] = f.title .. "=" .. tostring(f.collapse)
end
eq(got, { "Elwynn=false", "Duskwood=false" }, "header fixes reopen what the game closed")

if failed > 0 then
    print(failed .. " failed")
    os.exit(1)
end
print("all order tests passed")
