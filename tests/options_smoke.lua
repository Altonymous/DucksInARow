-- Stubbed frames: enough to build the options page and click its controls.
local made = {}
local function Obj(kind)
    local o = { kind = kind, scripts = {} }
    setmetatable(o, {
        __index = function(_, k)
            if k == "SetScript" then
                return function(s, n, f)
                    s.scripts[n] = f
                end
            end
            if k == "SetChecked" then
                return function(s, v)
                    s.checked = v
                end
            end
            if k == "GetChecked" then
                return function(s)
                    return s.checked
                end
            end
            if k == "SetText" then
                return function(s, v)
                    s.text = v
                end
            end
            if k == "SetupMenu" then
                return function(s, f)
                    s.menu = f
                end
            end
            if k == "SetEnabled" then
                return function(s, v)
                    s.enabled = v
                end
            end
            if k == "CreateFontString" or k == "CreateTexture" then
                return function()
                    local f = Obj("text")
                    made[#made + 1] = f
                    return f
                end
            end
            return function() end
        end,
    })
    return o
end
CreateFrame = function(kind)
    local f = Obj(kind)
    made[#made + 1] = f
    return f
end
local registered
Settings = {
    RegisterCanvasLayoutCategory = function(panel, name)
        registered = { panel = panel, name = name }
        return registered
    end,
    RegisterAddOnCategory = function() end,
}

local ns = {
    db = {
        order = "steady",
        holdHeaders = true,
        expandTracked = true,
        trackedFirst = true,
        showTurnIn = true,
        turnInWhere = "both",
        shareTurnIn = true,
    },
    ORDER_NAMES = { steady = "Steady", alpha = "Alphabetical", game = "Game's own" },
}
assert(loadfile("Options.lua"))("DucksInARow", ns)
ns.BuildOptions()

local failed = 0
local function check(c, name)
    if not c then
        failed = failed + 1
        io.write("FAIL " .. name .. "\n")
    end
end
check(registered and registered.name == "Ducks in a Row" and ns.optionsCategory == registered, "canvas page registered")

local titles, checks, dropdowns = {}, {}, {}
for _, f in ipairs(made) do
    if f.kind == "text" and f.text then
        titles[f.text] = true
    end
    if f.kind == "CheckButton" then
        checks[#checks + 1] = f
    end
    if f.kind == "DropdownButton" then
        dropdowns[#dropdowns + 1] = f
    end
end
check(titles.Order and titles["Zone headers"] and titles["Tracked quests"] and titles["Completed quests"], "four boxes")
check(#checks == 5, "five toggles")
registered.panel.scripts.OnShow()
check(checks[1].checked and checks[2].checked and checks[3].checked, "toggles show saved values")
checks[3].checked = false
checks[3].scripts.OnClick(checks[3])
check(ns.db.trackedFirst == false, "unticking saves")

local radios = {}
dropdowns[1].menu(nil, {
    CreateRadio = function(_, text, _, set)
        radios[text] = set
    end,
})
radios.Alphabetical()
check(ns.db.order == "alpha", "dropdown saves the order")
check(#dropdowns == 2, "order and where dropdowns")
radios = {}
dropdowns[2].menu(nil, {
    CreateRadio = function(_, text, _, set)
        radios[text] = set
    end,
})
radios["Quest tracker"]()
check(ns.db.turnInWhere == "tracker", "where dropdown saves")

check(checks[5].enabled == true, "share live while turn-in lines are on")
checks[4].checked = false
checks[4].scripts.OnClick(checks[4])
check(
    ns.db.showTurnIn == false and checks[5].enabled == false and dropdowns[2].enabled == false,
    "dependents grey out under their parent"
)
check(ns.db.shareTurnIn == true, "greyed setting keeps its value")

if failed > 0 then
    io.write(failed .. " failed\n")
    os.exit(1)
end
io.write("options smoke passed\n")
