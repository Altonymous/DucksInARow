local addonName, ns = ...
local TurnIn = ns.TurnIn
local stats = ns.stats

-- The quest tracker's turn-in line. The tracker draws its own rows; its
-- public row hook only says a render ran. After each render the line under a
-- completed quest gets the turn-in text and height through the row's own
-- fields, then one more render lays the rows out at that height. Anything
-- unexpected leaves the tracker's own line.
local INDENT = "   "
local touched = {}
local queued, list = false, nil

-- What the tracker writes under a completed quest, so only that row is changed.
local function TrackerLine(questID)
    local index = C_QuestLog.GetLogIndexForQuestID(questID)
    local text = index and GetQuestLogCompletionText(index)
        or C_QuestLog.GetNextWaypointText(questID)
        or QUEST_WATCH_QUEST_READY
    return "- " .. tostring(text)
end

local function Hit(row)
    local h = row.ducksHit
    if h then
        return h
    end
    h = CreateFrame("Button", nil, row)
    h:RegisterForClicks("LeftButtonUp")
    h:SetFrameLevel(row:GetFrameLevel() + 6)
    h:SetScript("OnClick", function(self)
        TurnIn.SetWaypoint(self.found, self.title)
    end)
    h:SetScript("OnEnter", function(self)
        TurnIn.Tooltip(self, self.found, self.title, self.questID)
    end)
    h:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    row.ducksHit = h
    return h
end

local function Rows()
    if not list then
        return {}
    end
    return { list:GetChildren() }
end

-- row.lastText is the text the tracker last gave the row; it stays the
-- tracker's own line while Ducks in a Row shows its text there.
local function Fixup()
    queued = false
    local changed = false
    local on = TurnIn.Shows("tracker")
    for _, row in ipairs(Rows()) do
        local id = row.kind == "obj" and row.id
        local fits = id
            and row:IsShown()
            and row.text
            and row.lastH
            and C_QuestLog.IsComplete(id)
            and row.lastText == TrackerLine(id)
        local found = fits and on and TurnIn.Find(id)
        if found then
            local text = "- " .. TurnIn.Text(found, INDENT)
            if row.text:GetText() ~= text then
                row.text:SetText(text)
                local h = math.ceil(row.text:GetStringHeight())
                if h > 0 and h ~= row.lastH then
                    -- The tracker skips measuring a row whose text it gave
                    -- last time, so the next render keeps this height.
                    row.lastH = h
                    row:SetHeight(h)
                    changed = true
                end
            end
            touched[row] = true
            local hit = Hit(row)
            local head = row.head
            hit.found, hit.questID = found, id
            hit.title = head and head.text and head.text:GetText() or nil
            TurnIn.PlaceOnLastLine(hit, row.text)
            hit:Show()
        else
            if touched[row] then
                touched[row] = nil
                if fits then
                    -- Still the tracker's turn-in row: make it draw its own line again.
                    row.lastText = nil
                    changed = true
                end
            end
            if row.ducksHit then
                row.ducksHit:Hide()
            end
        end
    end
    if changed and EllesmereUI.RefreshQuestTrackerRows then
        stats.trackerPasses = (stats.trackerPasses or 0) + 1
        EllesmereUI.RefreshQuestTrackerRows()
    end
end

local function OnRow(slot)
    if not list then
        list = slot:GetParent() and slot:GetParent():GetParent()
    end
    if queued then
        return
    end
    queued = true
    C_Timer.After(0, Fixup)
end

function ns.InstallTracker()
    if ns.trackerHooked or not (EllesmereUI and EllesmereUI.RegisterQuestTrackerRow) then
        return
    end
    ns.trackerHooked = EllesmereUI.RegisterQuestTrackerRow(addonName, OnRow, 0) and true or false
end

function ns.OnSettingChanged(key)
    if (key == "showTurnIn" or key == "turnInWhere") and ns.trackerHooked and EllesmereUI.RefreshQuestTrackerRows then
        EllesmereUI.RefreshQuestTrackerRows()
    end
end

ns.TrackerTest = {
    Fixup = Fixup,
    SetList = function(f)
        list = f
    end,
}
