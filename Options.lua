local _, ns = ...

local PAD, INSET, CONTROL_X, BOX_GAP = 16, 12, 240, 22
local ORDER_LIST = { "steady", "alpha", "game" }
local WHERE_LIST = { "both", "tracker", "log" }
local WHERE_NAMES = { both = "Tracker and quest log", tracker = "Quest tracker", log = "Quest log" }
local ORDER_NOTES = {
    steady = "Zones and quests keep the place they had when you logged in. A new quest joins its own zone.",
    alpha = "Zones A to Z, and quests A to Z inside each zone.",
    game = "The game's order, which moves with the map you view and where you stand.",
}

local function Line(box, a, b, horizontal)
    local t = box:CreateTexture(nil, "BORDER")
    t:SetColorTexture(0.45, 0.45, 0.45, 0.8)
    t:SetPoint(unpack(a))
    t:SetPoint(unpack(b))
    if horizontal then
        t:SetHeight(1)
    else
        t:SetWidth(1)
    end
    return t
end

-- The title sits in a gap in the top border, so the box needs no mask
-- over the settings panel's own background.
local function NewBox(panel, title, top)
    local box = CreateFrame("Frame", nil, panel)
    box:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, top)
    box:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD, top)
    local bg = box:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.03)
    local label = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("LEFT", box, "TOPLEFT", 16, 0)
    label:SetText(title)
    Line(box, { "TOPLEFT", box, "TOPLEFT" }, { "BOTTOMLEFT", box, "BOTTOMLEFT" })
    Line(box, { "TOPRIGHT", box, "TOPRIGHT" }, { "BOTTOMRIGHT", box, "BOTTOMRIGHT" })
    Line(box, { "BOTTOMLEFT", box, "BOTTOMLEFT" }, { "BOTTOMRIGHT", box, "BOTTOMRIGHT" }, true)
    Line(box, { "LEFT", box, "TOPLEFT" }, { "RIGHT", label, "LEFT", -6, 0 }, true)
    Line(box, { "LEFT", label, "RIGHT", 6, 0 }, { "RIGHT", box, "TOPRIGHT" }, true)
    box.top, box.y = top, -18
    return box
end

local function CloseBox(box)
    local h = -box.y + 8
    box:SetHeight(h)
    return box.top - h - BOX_GAP
end

local function Note(box, x, text, lines)
    local n = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    n:SetPoint("TOPLEFT", box, "TOPLEFT", x, box.y)
    n:SetPoint("RIGHT", box, "RIGHT", -INSET, 0)
    n:SetJustifyH("LEFT")
    n:SetJustifyV("TOP")
    n:SetTextColor(0.7, 0.7, 0.7)
    -- A fixed height, so a longer note never pushes the boxes below it.
    n:SetHeight(14 * lines)
    n:SetText(text)
    box.y = box.y - 14 * lines - 8
    return n
end

local refresh = {}

local INDENT = 24

-- parent: the key this setting depends on. A dependent setting sits indented
-- under it and greys out, never hides, while the parent is off.
local function Check(box, key, text, note, onChange, parent)
    local x = INSET + (parent and INDENT or 0)
    local cb = CreateFrame("CheckButton", nil, box, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    cb:SetPoint("TOPLEFT", box, "TOPLEFT", x - 4, box.y + 4)
    local label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    label:SetText(text)
    box.y = box.y - 24
    local n = Note(box, x + 26, note, 1)
    local function Shade()
        local live = not parent or ns.db[parent]
        cb:SetEnabled(live and true or false)
        label:SetFontObject(live and "GameFontHighlight" or "GameFontDisable")
        n:SetAlpha(live and 1 or 0.5)
    end
    cb:SetScript("OnClick", function(self)
        local on = self:GetChecked() and true or false
        ns.db[key] = on
        if onChange then
            onChange(on)
        end
        if ns.OnSettingChanged then
            ns.OnSettingChanged(key)
        end
        for _, f in ipairs(refresh) do
            f()
        end
    end)
    refresh[#refresh + 1] = function()
        cb:SetChecked(ns.db[key])
        Shade()
    end
end

-- notes: value -> text shown under the dropdown, or nil for none.
-- parent: as for Check.
local function Dropdown(box, key, text, list, names, notes, parent)
    local x = INSET + (parent and INDENT or 0)
    local label = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("TOPLEFT", box, "TOPLEFT", x, box.y - 5)
    label:SetText(text)
    local note
    local function Set(value)
        ns.db[key] = value
        if note then
            note:SetText(notes[value] or "")
        end
        if ns.OnSettingChanged then
            ns.OnSettingChanged(key)
        end
    end
    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, box, "WowStyle1DropdownTemplate")
    if ok and dd and dd.SetupMenu then
        dd:SetWidth(200)
        dd:SetupMenu(function(_, root)
            for _, value in ipairs(list) do
                root:CreateRadio(names[value], function()
                    return ns.db[key] == value
                end, function()
                    Set(value)
                end)
            end
        end)
        refresh[#refresh + 1] = function()
            dd:GenerateMenu()
        end
    else
        dd = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
        dd:SetSize(200, 22)
        dd:SetScript("OnClick", function(self)
            local at = 1
            for i, value in ipairs(list) do
                if value == ns.db[key] then
                    at = i
                end
            end
            Set(list[at % #list + 1])
            self:SetText(names[ns.db[key]])
        end)
        refresh[#refresh + 1] = function()
            dd:SetText(names[ns.db[key]])
        end
    end
    dd:SetPoint("TOPLEFT", box, "TOPLEFT", CONTROL_X, box.y)
    refresh[#refresh + 1] = function()
        local live = not parent or ns.db[parent]
        if dd.SetEnabled then
            dd:SetEnabled(live and true or false)
        end
        label:SetFontObject(live and "GameFontHighlight" or "GameFontDisable")
    end
    box.y = box.y - 30
    if notes then
        note = Note(box, x, "", 2)
        refresh[#refresh + 1] = function()
            note:SetText(notes[ns.db[key]] or "")
        end
    else
        box.y = box.y - 4
    end
end

function ns.BuildOptions()
    if ns.optionsCategory or not (Settings and Settings.RegisterCanvasLayoutCategory) then
        return
    end
    local panel = CreateFrame("Frame")
    panel.name = "Ducks in a Row"
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", PAD, -16)
    title:SetText("Ducks in a Row")
    local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("LEFT", title, "RIGHT", 12, 0)
    hint:SetTextColor(0.7, 0.7, 0.7)
    hint:SetText("Changes show the next time the quest log redraws. /ducks opens this page.")

    local top = -56
    local box = NewBox(panel, "Order", top)
    Dropdown(box, "order", "Quest log order", ORDER_LIST, ns.ORDER_NAMES, ORDER_NOTES)
    top = CloseBox(box)

    box = NewBox(panel, "Zone headers", top)
    Check(
        box,
        "holdHeaders",
        "Keep zone headers as I left them",
        "The game closes every zone not on the map you open. With this on, zones stay open or closed the way you left them.",
        function(on)
            if on and ns.SaveHeaders then
                ns.SaveHeaders()
            end
        end
    )
    top = CloseBox(box)

    box = NewBox(panel, "Tracked quests", top)
    Check(
        box,
        "expandTracked",
        "Expand zones with tracked quests",
        "Opens a zone when you track one of its quests. A zone you close stays closed until you track another quest in it."
    )
    Check(
        box,
        "trackedFirst",
        "Sort tracked quests to the top of each zone",
        "Inside each zone, tracked quests come first, then the rest. Moves the moment you track or untrack a quest."
    )
    top = CloseBox(box)

    box = NewBox(panel, "Completed quests", top)
    Check(
        box,
        "showTurnIn",
        "Show where to turn in completed quests",
        "The line under a completed quest shows who to see and where. Click it to set a waypoint."
    )
    Dropdown(box, "turnInWhere", "Show it in", WHERE_LIST, WHERE_NAMES, nil, "showTurnIn")
    Check(
        box,
        "shareTurnIn",
        "Share turn-in waypoints with my group",
        "Group members running the addon get your waypoint. Starts working once the group messaging library is installed.",
        nil,
        "showTurnIn"
    )
    CloseBox(box)

    panel:SetScript("OnShow", function()
        for _, f in ipairs(refresh) do
            f()
        end
    end)
    local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(category)
    ns.optionsCategory = category
end
