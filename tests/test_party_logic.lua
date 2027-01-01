local ns = {}
assert(loadfile("PartyLogic.lua"))("DucksInARow", ns)
local L = ns.PartyLogic
local fails = 0
local function eq(a, b, msg)
    if a ~= b then
        fails = fails + 1
        print("FAIL " .. msg .. ": got " .. tostring(a) .. " want " .. tostring(b))
    end
end

local function m(name, quests, done, extra)
    local q, d = {}, {}
    for _, id in ipairs(quests) do
        q[id] = { cannotShare = false, readyToTurnIn = false }
    end
    for _, id in ipairs(done or {}) do
        d[id] = true
    end
    local r = { name = name, quests = q, done = d }
    for k, v in pairs(extra or {}) do
        r[k] = v
    end
    return r
end

eq(#L.Diff({}), 0, "empty party has no rows")
eq(#L.Diff({ m("Rowan", { 1, 2 }) }), 0, "one member is always in step")
eq(#L.Diff({ m("A", { 1, 2 }), m("B", { 2, 1 }) }), 0, "same quests are in step")

local rows = L.Diff({ m("Rowan", { 1, 2, 3 }), m("Lark", { 2 }), m("Bram", { 2, 3 }) })
eq(#rows, 2, "two quests differ")
eq(rows[1].questID, 1, "rows are sorted by quest ID")
eq(table.concat(rows[1].has, ","), "Rowan", "quest 1 is held by Rowan")
eq(table.concat(rows[1].lacks, ","), "Lark,Bram", "quest 1 is lacked by Lark and Bram, in party order")
eq(table.concat(rows[2].lacks, ","), "Lark", "quest 3 is lacked by Lark")
eq(#L.Diff({ m("Rowan", { 5 }), m("Lark", {}, { 5 }) }), 0, "a member who finished the quest does not lack it")

local rowan = m("Rowan", { 1, 2, 3 })
rowan.quests[3].cannotShare = true
local lark = m("Lark", { 2 })
local bram = m("Bram", { 2 }, { 10 })
local prereq = function(id)
    if id == 1 then
        return { 10, 11 }
    end
end
lark.done = nil
local review = L.Review({ rowan, lark, bram }, { [2] = true }, prereq)
eq(#review, 2, "quest 2 is held by everyone so only 1 and 3 differ")
eq(review[1].status, "share", "quest 1 can be sent")
eq(table.concat(review[1].to, ","), "Lark,Bram", "no finished list for Lark, so she is eligible")
lark.done = {}
review = L.Review({ rowan, lark, bram }, nil, prereq)
eq(table.concat(review[1].to, ","), "Bram", "Lark has not done an earlier quest, Bram has")
eq(table.concat(review[1].blocked, ","), "Lark", "Lark is blocked by the chain")
eq(review[2].status, "noshare", "quest 3 cannot be shared by its only holder")
eq(review[1].held, false, "quests are shared unless marked")
local heldReview = L.Review({ rowan, lark, bram }, { [1] = true })
eq(heldReview[1].held, true, "a Don't share quest is held")
eq(#L.MyShares(heldReview, "Rowan"), 0, "held and unshareable quests are not sent")
eq(L.ShareCount(heldReview), 0, "held quests do not count on the button")
eq(L.ShareCount(review), 1, "the button counts quests that can be sent now")
eq(#L.MyShares(review, "Rowan"), 1, "Rowan sends quest 1 only")
eq(L.MyShares(review, "Rowan")[1].questID, 1, "the quest to send is 1")
eq(L.Signature(review), "1:Lark+Bram,3:Lark+Bram", "signature lists who lacks what")
eq(L.Signature(heldReview), "1h:Lark+Bram,3:Lark+Bram", "signature changes when a quest is held")
eq(table.concat(L.TurnOrder({ lark, bram, rowan }), ","), "Bram,Lark,Rowan", "turn order is by name")

eq(L.ResultLine({ shared = 2, failed = 1, skipped = 0 }), "Shared 2 quests. 1 could not be shared.", "result line")
eq(
    L.ResultLine({ shared = 1, failed = 0, skipped = 2 }),
    "Shared 1 quest. 2 members did not answer.",
    "result line with skips"
)
eq(L.ResultLine({ shared = 0, failed = 0, skipped = 0 }), "Nothing to share.", "empty result line")
eq(L.WhyNot("invalid", "Lost Necklace"), "needs Lost Necklace first", "an invalid share names the earlier quest")
eq(L.WhyNot("invalid", nil), "cannot take it yet", "an invalid share without known earlier quests")
eq(L.WhyNot(nil, "A"), "did not take it (declined or full log), or it needs A first", "no answer from the game")
local titles = { [10] = "A", [11] = "B", [12] = "C" }
local title = function(id)
    return titles[id]
end
eq(L.PrereqText({ 10, 11 }, nil, title), "one of: A, B", "any one of")
eq(L.PrereqText(nil, { 10, 11 }, title), "all of: A, B", "all of")
eq(L.PrereqText({ 12 }, { 10 }, title), "A; C", "both kinds")
eq(L.PrereqText({}, {}, title), nil, "none")

-- Faces: overlays on members who lack the quest.
eq(L.Face(lark, review[1]), "lock", "Lark needs the earlier quest")
eq(L.Face(bram, review[1]), "miss", "Bram can be sent it")
eq(L.Face(lark, review[2]), "noshare", "the game will not share quest 3")
eq(L.Face(lark, review[2], nil, { fromItem = true }), "item", "an unshareable quest started by an item")
eq(L.Face(bram, review[1], { sharing = "Bram" }), "now", "the member sharing now")
eq(L.Face(bram, review[1], { waiting = { Bram = true } }), "wait", "waiting to accept")
eq(L.Face(bram, review[1], { accepted = { Bram = true } }), "got", "accepted")
eq(L.Face(bram, heldReview[1]), "held", "marked Don't share")
eq(L.Face(m("Bram", {}, {}, { unknown = { [1] = true } }), review[1]), "check", "the game has not answered yet")
eq(L.Face(m("Bram", {}, {}, { level = 30 }), review[1], nil, { level = 10 }), "low", "far below their level")
eq(L.Face(m("Bram", {}, {}, { level = 15 }), review[1], nil, { level = 10 }), "miss", "not far below")

eq(L.AutoApplies(true, { "Lark" }, { Lark = true }), true, "a listed character in the party turns auto-share on")
eq(L.AutoApplies(true, { "Lark" }, { Stranger = true }), false, "strangers do not")
eq(L.AutoApplies(false, { "Lark" }, { Lark = true }), false, "the option off wins")
eq(L.AutoApplies(true, {}, { Lark = true }), false, "an empty list never starts")
eq(L.FarBelow(10, 30), true, "far below")
eq(L.FarBelow(25, 30), false, "not far below")
eq(L.FarBelow(nil, 30), false, "unknown level is never far below")

do
    local me = m("Rowan", { 1, 2 }, nil, { auto = true })
    local plain = m("Bram", {}, nil, { plain = true })
    plain.done = nil
    local other = m("Lark", { 2 })
    local members = { me, plain, other }
    eq(table.concat(L.TurnOrder(members), ","), "Lark,Rowan", "a member without the addon takes no turn")
    local rs = L.Review(members)
    eq(rs[1].sharer, "Rowan", "quest 1 is sent by the member with the addon")
    eq(table.concat(rs[1].to, ","), "Bram,Lark", "quest 1 goes to both who lack it")
    eq(L.AutoStarter(rs, members), "Rowan", "the only sender starts an automatic session")
    me.auto = false
    eq(L.AutoStarter(rs, members), nil, "nobody starts when the sender's auto-share is off")

    local zed, amy = m("Zed", { 5 }, nil, { auto = true }), m("Amy", { 6 }, nil, { auto = true })
    local both = { zed, amy, plain }
    eq(L.AutoStarter(L.Review(both), both), "Amy", "the first name starts when several can send")
    local same = { m("Rowan", { 1 }), m("Lark", { 1 }) }
    eq(L.AutoStarter(L.Review(same), same), nil, "nothing to share, nobody starts")

    local onlyPlain = { m("Bram", { 9 }, nil, { plain = true }), m("Rowan", {}) }
    local r2 = L.Review(onlyPlain)
    eq(r2[1].sharer, nil, "a member without the addon never counts as the sender")
    eq(r2[1].status, "noshare", "so a quest only they hold cannot be shared by Hold Hands")
end

do
    local me = m("Rowan", { 1 })
    local withAddon = m("Lark", { 4, 5 })
    local plain = m("Bram", { 4, 6, 7 }, nil, { plain = true })
    plain.quests[7].cannotShare = true
    local offers = L.Offers({ me, withAddon, plain }, "Rowan")
    eq(#offers, 3, "three quests others hold that Rowan lacks; the unshareable one is left out")
    eq(
        offers[1].questID .. offers[1].from .. tostring(offers[1].plain),
        "4Larkfalse",
        "a holder with the addon is asked first"
    )
    eq(offers[2].from .. tostring(offers[2].plain), "Larkfalse", "quest 5 from Lark")
    eq(offers[3].from .. tostring(offers[3].plain), "Bramtrue", "quest 6 only from Bram, by whisper")
    eq(#L.Offers({ withAddon }, "Rowan"), 0, "no offers when you are not in the list")
    local finished = m("Rowan", {}, { 5 })
    eq(#L.Offers({ finished, withAddon }, "Rowan"), 1, "a quest you finished is not offered")
end

if fails > 0 then
    error(fails .. " failures")
end
print("all party logic tests passed")
