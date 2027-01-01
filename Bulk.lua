local _, ns = ...
local Groups = ns.Groups

local stats = ns.stats
local menus = { gear = false, header = false }
ns.bulkMenus = menus

local function Tags()
    local c = Constants and Constants.QuestConsts or {}
    return { elite = c.QUEST_INFO_ELITE_ID, dungeon = c.QUEST_INFO_DUNGEON_ID, raid = c.QUEST_INFO_RAID_ID }
end

local function Quest(info, header)
    local id = info.questID
    local tag = C_QuestLog.GetQuestTagInfo(id)
    return {
        questID = id,
        title = info.title,
        level = info.difficultyLevel or info.level,
        header = header,
        difficulty = C_PlayerInfo
            and C_PlayerInfo.GetContentDifficultyQuestForPlayer
            and C_PlayerInfo.GetContentDifficultyQuestForPlayer(id),
        tagID = tag and tag.tagID,
        isElite = C_QuestLog.IsEliteQuest and C_QuestLog.IsEliteQuest(id) or false,
        suggestedGroup = info.suggestedGroup,
        repeatable = (C_QuestLog.IsRepeatableQuest and C_QuestLog.IsRepeatableQuest(id)) or (info.frequency or 0) > 0,
    }
end

-- The quests the log lists (not tasks, not hidden ones), in log order. With
-- headerIndex, only the quests under that header.
local function LogQuests(headerIndex)
    local list, header = {}, ""
    local first = headerIndex and headerIndex + 1 or 1
    if headerIndex then
        local h = C_QuestLog.GetInfo(headerIndex)
        header = h and h.title or ""
    end
    for i = first, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info then
            if info.isHeader then
                if headerIndex then
                    break
                end
                header = info.title or ""
            elseif info.questID and not info.isHidden and not info.isTask then
                list[#list + 1] = Quest(info, header)
            end
        end
    end
    return list
end

local function Watched(questID)
    return C_QuestLog.GetQuestWatchType(questID) ~= nil
end

local function Track(list, label)
    local wanted = {}
    for _, q in ipairs(list) do
        if not Watched(q.questID) then
            wanted[#wanted + 1] = q.questID
        end
    end
    local cap = Constants.QuestWatchConsts.MAX_QUEST_WATCHES
    local fit, left = Groups.Fit(wanted, C_QuestLog.GetNumQuestWatches(), cap)
    for _, id in ipairs(fit) do
        C_QuestLog.AddQuestWatch(id)
    end
    stats.tracked = stats.tracked + #fit
    if left > 0 then
        stats.capped = stats.capped + left
        UIErrorsFrame:AddMessage(
            ("Tracked %d of %d %squests: the game tracks %d at most."):format(
                #fit,
                #wanted,
                label ~= "" and label .. " " or "",
                cap
            ),
            1,
            0.82,
            0
        )
    end
end

local function Untrack(list)
    if QuestUtil and QuestUtil.CanRemoveQuestWatch and not QuestUtil.CanRemoveQuestWatch() then
        return
    end
    for _, q in ipairs(list) do
        if Watched(q.questID) then
            C_QuestLog.RemoveQuestWatch(q.questID)
            stats.untracked = stats.untracked + 1
        end
    end
end

-- Highlights: frames of our own over the log's rows, so nothing is written
-- on the game's pooled rows.
local marks = {}
local function Highlight(list)
    for _, m in ipairs(marks) do
        m:Hide()
    end
    local scroll = QuestScrollFrame
    if not (list and scroll and scroll.titleFramePool) then
        return
    end
    local want = {}
    for _, q in ipairs(list) do
        want[q.questID] = true
    end
    local n = 0
    for row in scroll.titleFramePool:EnumerateActive() do
        if row:IsShown() and want[row.questID] then
            n = n + 1
            local m = marks[n]
            if not m then
                m = CreateFrame("Frame", nil, scroll.Contents)
                local glow = m:CreateTexture(nil, "OVERLAY")
                glow:SetAllPoints()
                glow:SetColorTexture(1, 0.82, 0, 0.14)
                local bar = m:CreateTexture(nil, "OVERLAY")
                bar:SetPoint("TOPLEFT")
                bar:SetPoint("BOTTOMLEFT")
                bar:SetWidth(2)
                bar:SetColorTexture(1, 0.82, 0, 0.9)
                marks[n] = m
            end
            m:ClearAllPoints()
            m:SetPoint("TOPLEFT", row, "TOPLEFT")
            m:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT")
            m:SetFrameLevel(row:GetFrameLevel() + 5)
            m:Show()
        end
    end
end

local ROWS, ROW_H = 14, 20
local dlg
local pending = {}

local function DropTicked()
    local ids = {}
    for _, row in ipairs(dlg.rows) do
        if row:IsShown() and row:GetChecked() then
            ids[#ids + 1] = row.questID
        end
    end
    dlg:Hide()
    if #ids == 0 then
        return
    end
    for _, id in ipairs(ids) do
        C_QuestLog.SetSelectedQuest(id)
        C_QuestLog.SetAbandonQuest()
        C_QuestLog.AbandonQuest()
    end
    stats.dropAsked = stats.dropAsked + #ids
    local batch = { asked = #ids, gone = 0 }
    for _, id in ipairs(ids) do
        pending[id] = batch
    end
    stats.lastDrop = ("0 of %d dropped, waiting on the game"):format(#ids)
    -- Drops are counted as the game removes each quest (QUEST_REMOVED); this
    -- only reports the ones it still has after a while.
    C_Timer.After(5, function()
        for _, id in ipairs(ids) do
            if pending[id] == batch then
                pending[id] = nil
            end
        end
        if batch.gone < batch.asked then
            print(
                ("|cffe6b85cDucks in a Row|r dropped %d of %d quests; the game kept the rest."):format(
                    batch.gone,
                    batch.asked
                )
            )
        end
    end)
end

local removed = CreateFrame("Frame")
removed:RegisterEvent("QUEST_REMOVED")
removed:SetScript("OnEvent", function(_, _, questID)
    local batch = questID and pending[questID]
    if not batch then
        return
    end
    pending[questID] = nil
    batch.gone = batch.gone + 1
    stats.dropped = stats.dropped + 1
    stats.lastDrop = ("%d of %d dropped"):format(batch.gone, batch.asked)
end)

local function Recount()
    local n = 0
    for _, row in ipairs(dlg.rows) do
        if row:IsShown() and row:GetChecked() then
            n = n + 1
        end
    end
    dlg.drop:SetText(("Drop %d"):format(n))
    dlg.drop:SetEnabled(n > 0)
end

local function Dialog()
    if dlg then
        return dlg
    end
    dlg = CreateFrame("Frame", "DucksInARowDropFrame", UIParent, "BackdropTemplate")
    dlg:SetSize(400, 120)
    dlg:SetPoint("CENTER", 0, 60)
    dlg:SetFrameStrata("DIALOG")
    dlg:EnableMouse(true)
    dlg:SetMovable(true)
    dlg:RegisterForDrag("LeftButton")
    dlg:SetScript("OnDragStart", dlg.StartMoving)
    dlg:SetScript("OnDragStop", dlg.StopMovingOrSizing)
    dlg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    dlg:SetBackdropColor(0.07, 0.07, 0.07, 0.96)
    dlg:SetBackdropBorderColor(0.45, 0.45, 0.45, 1)

    dlg.title = dlg:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    dlg.title:SetPoint("TOP", 0, -12)

    dlg.scroll = CreateFrame("ScrollFrame", nil, dlg, "UIPanelScrollFrameTemplate")
    dlg.scroll:SetPoint("TOPLEFT", 14, -38)
    dlg.scroll:SetPoint("TOPRIGHT", -32, -38)
    dlg.list = CreateFrame("Frame", nil, dlg.scroll)
    dlg.list:SetWidth(350)
    dlg.scroll:SetScrollChild(dlg.list)
    dlg.rows = {}

    dlg.note = dlg:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    dlg.note:SetTextColor(1, 0.5, 0.5)
    dlg.note:SetText("This can't be undone. Items these quests gave you are removed too.")

    dlg.drop = CreateFrame("Button", nil, dlg, "UIPanelButtonTemplate")
    dlg.drop:SetSize(110, 24)
    dlg.drop:SetScript("OnClick", DropTicked)
    dlg.cancel = CreateFrame("Button", nil, dlg, "UIPanelButtonTemplate")
    dlg.cancel:SetSize(110, 24)
    dlg.cancel:SetText(CANCEL or "Cancel")
    dlg.cancel:SetScript("OnClick", function()
        dlg:Hide()
    end)
    dlg.drop:SetPoint("BOTTOMRIGHT", dlg, "BOTTOM", -6, 12)
    dlg.cancel:SetPoint("BOTTOMLEFT", dlg, "BOTTOM", 6, 12)
    dlg.note:SetPoint("BOTTOM", 0, 44)
    dlg:Hide()
    return dlg
end

local function Row(i)
    local row = dlg.rows[i]
    if row then
        return row
    end
    row = CreateFrame("CheckButton", nil, dlg.list, "UICheckButtonTemplate")
    row:SetSize(20, 20)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    row.zone = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.zone:SetPoint("RIGHT", dlg.list, "LEFT", 350, 0)
    row.zone:SetPoint("TOP", row, "TOP", 0, -4)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("LEFT", row, "RIGHT", 4, 0)
    row.name:SetPoint("RIGHT", row.zone, "LEFT", -8, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row:SetScript("OnClick", Recount)
    dlg.rows[i] = row
    return row
end

local function AskDrop(list)
    local can = {}
    for _, q in ipairs(list) do
        if C_QuestLog.CanAbandonQuest(q.questID) then
            can[#can + 1] = q
        end
    end
    if #can == 0 then
        UIErrorsFrame:AddMessage("None of these quests can be dropped.", 1, 0.1, 0.1)
        return
    end
    Dialog()
    for i, q in ipairs(can) do
        local row = Row(i)
        row.questID = q.questID
        local color = GetDifficultyColor and q.difficulty and GetDifficultyColor(q.difficulty)
        row.name:SetText(("[%s%s] %s"):format(tostring(q.level or "?"), q.isElite and "+" or "", q.title or ""))
        if color then
            row.name:SetTextColor(color.r, color.g, color.b)
        else
            row.name:SetTextColor(1, 1, 1)
        end
        row.zone:SetText(q.header or "")
        row:SetChecked(true)
        row:Show()
    end
    for i = #can + 1, #dlg.rows do
        dlg.rows[i]:Hide()
    end
    local shown = math.min(#can, ROWS)
    dlg.list:SetHeight(#can * ROW_H)
    dlg.scroll:SetHeight(shown * ROW_H)
    dlg:SetHeight(38 + shown * ROW_H + 70)
    dlg.title:SetText(("Drop %d quest%s?"):format(#can, #can == 1 and "" or "s"))
    stats.lastDrop = "confirm shown"
    Recount()
    dlg:Show()
end

local function AddActions(sub, list, label, dropText)
    sub:CreateButton("Track all", function()
        Track(list, label)
    end)
    sub:CreateButton("Untrack all", function()
        Untrack(list)
    end)
    sub:CreateDivider()
    sub:CreateButton("|cffff5050" .. dropText .. "|r", function()
        AskDrop(list)
    end)
end

-- One button per quest group, each opening Track all / Untrack all / Drop
-- all for the group's quests in list.
local function AddGroups(root, list, menuRoot)
    menuRoot = menuRoot or root
    local released = menuRoot.AddMenuReleasedCallback
    local by = Groups.Collect(list, Tags())
    if released then
        menuRoot:AddMenuReleasedCallback(function()
            Highlight(nil)
        end)
    end
    for _, g in ipairs(Groups.LIST) do
        if not g then
            root:CreateDivider()
        else
            local group = by[g.key]
            local sub = root:CreateButton(("%s |cff999999%d|r"):format(g.name, #group))
            if #group == 0 then
                sub:SetEnabled(false)
            else
                sub:CreateTitle(("%s (%d)"):format(g.name, #group))
                AddActions(sub, group, g.name:lower(), "Drop all...")
                if sub.SetOnEnter then
                    sub:SetOnEnter(function()
                        Highlight(group)
                    end)
                    -- Moving into the group's own submenu leaves its row, so the
                    -- glow is cleared when the menu closes, where the menu says so.
                    if not released then
                        sub:SetOnLeave(function()
                            Highlight(nil)
                        end)
                    end
                end
            end
        end
    end
end

local function GearMenu(_, root)
    local all = LogQuests()
    local tracked = 0
    for _, q in ipairs(all) do
        if Watched(q.questID) then
            tracked = tracked + 1
        end
    end
    root:CreateDivider()
    local track = root:CreateButton(("Track all quests |cff999999%d|r"):format(#all - tracked), function()
        Track(all, "")
    end)
    track:SetEnabled(#all - tracked > 0)
    local untrack = root:CreateButton(("Untrack all quests |cff999999%d|r"):format(tracked), function()
        Untrack(all)
    end)
    untrack:SetEnabled(tracked > 0)
    root:CreateDivider()
    root:CreateTitle("Quest groups")
    AddGroups(root, all)
end

local function HeaderMenu(owner, root)
    local index = owner and owner.questLogIndex
    local info = index and C_QuestLog.GetInfo(index)
    if not (info and info.isHeader) then
        return
    end
    local list = LogQuests(index)
    if #list == 0 then
        return
    end
    root:CreateDivider()
    local groups = root:CreateButton("Quest groups")
    groups:CreateTitle(("Quest groups in %s"):format(info.title or "this zone"))
    AddGroups(groups, list, root)
    root:CreateButton(("|cffff5050Drop all %d quest%s...|r"):format(#list, #list == 1 and "" or "s"), function()
        AskDrop(list)
    end)
end

function ns.InstallBulk()
    if not (Menu and Menu.ModifyMenu) then
        return
    end
    if not menus.gear then
        Menu.ModifyMenu("MENU_QUEST_MAP_FRAME_SETTINGS", GearMenu)
        menus.gear = true
    end
    if not menus.header then
        Menu.ModifyMenu("MENU_QUEST_MAP_FRAME", HeaderMenu)
        menus.header = true
    end
end

ns.BulkTest = {
    Dialog = function()
        return dlg
    end,
}
