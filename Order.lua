local _, ns = ...
ns = ns or {}

local Order = {}
ns.Order = Order

-- known: keys in the held order. current: keys in the game's order now.
-- Keys gone from current drop out; a new key goes after the nearest key
-- above it in current that is already held, else before the nearest one
-- below it, else last. New keys are met in current's order, so a run of them
-- keeps the game's order, and the first pass takes current whole.
function Order.Hold(known, current)
    local present = {}
    for _, key in ipairs(current) do
        present[key] = true
    end
    local held, rank = {}, {}
    for _, key in ipairs(known) do
        if present[key] and not rank[key] then
            held[#held + 1] = key
            rank[key] = #held
        end
    end
    if #held == #current then
        return held
    end
    for i, key in ipairs(current) do
        if not rank[key] then
            local at
            for j = i - 1, 1, -1 do
                local r = rank[current[j]]
                if r then
                    at = r + 1
                    break
                end
            end
            if not at then
                for j = i + 1, #current do
                    local r = rank[current[j]]
                    if r then
                        at = r
                        break
                    end
                end
            end
            at = at or #held + 1
            table.insert(held, at, key)
            for k = at, #held do
                rank[held[k]] = k
            end
        end
    end
    return held
end

function Order.NewState()
    return { headers = {}, quests = {} }
end

-- entries: the whole quest log in the game's order, each
-- { isHeader = bool, title = string, questID = number }. Quests before any
-- header sit under the "" header.
function Order.Observe(state, entries)
    local titles, ids, current = {}, {}, ""
    ids[current] = {}
    for _, e in ipairs(entries) do
        if e.isHeader then
            current = e.title or ""
            if not ids[current] then
                ids[current] = {}
                titles[#titles + 1] = current
            end
        elseif e.questID then
            local list = ids[current]
            list[#list + 1] = e.questID
        end
    end
    if #ids[""] > 0 then
        table.insert(titles, 1, "")
    end
    state.headers = Order.Hold(state.headers, titles)
    local quests = {}
    for _, title in ipairs(state.headers) do
        quests[title] = Order.Hold(state.quests[title] or {}, ids[title])
    end
    state.quests = quests
end

local function RankOf(list)
    local rank = {}
    for i, key in ipairs(list or {}) do
        rank[key] = i
    end
    return rank
end

local function Lower(s)
    return string.lower(s or "")
end

-- blocks: shown rows in the game's order, each
-- { title = string, header = row or nil, quests = { { questID, title, row } } }.
-- Returns the rows in the order to show: each block's header, then its
-- quests. A block or quest the state has not seen keeps its place after the
-- ones it has. first: questID -> true for quests that lead their zone, each
-- part still in the mode's order.
function Order.Arrange(state, mode, blocks, first)
    local sorted = {}
    for i, b in ipairs(blocks) do
        sorted[i] = { block = b, at = i }
    end
    if mode == "steady" then
        local hrank = RankOf(state.headers)
        local huge = #blocks + #state.headers + 1
        table.sort(sorted, function(a, b)
            local ra = hrank[a.block.title or ""] or huge + a.at
            local rb = hrank[b.block.title or ""] or huge + b.at
            if ra ~= rb then
                return ra < rb
            end
            return a.at < b.at
        end)
    elseif mode == "alpha" then
        table.sort(sorted, function(a, b)
            local ta, tb = Lower(a.block.title), Lower(b.block.title)
            if ta ~= tb then
                return ta < tb
            end
            return a.at < b.at
        end)
    end
    local rows = {}
    for _, s in ipairs(sorted) do
        local b = s.block
        if b.header then
            rows[#rows + 1] = b.header
        end
        local qs = {}
        for i, q in ipairs(b.quests) do
            qs[i] = { q = q, at = i }
        end
        if mode == "steady" then
            local qrank = RankOf(state.quests[b.title or ""])
            local huge = #b.quests + 1000
            table.sort(qs, function(x, y)
                local rx = qrank[x.q.questID] or huge + x.at
                local ry = qrank[y.q.questID] or huge + y.at
                if rx ~= ry then
                    return rx < ry
                end
                return x.at < y.at
            end)
        elseif mode == "alpha" then
            table.sort(qs, function(x, y)
                local tx, ty = Lower(x.q.title), Lower(y.q.title)
                if tx ~= ty then
                    return tx < ty
                end
                return x.at < y.at
            end)
        end
        if first then
            local lead, rest = {}, {}
            for _, item in ipairs(qs) do
                local into = first[item.q.questID] and lead or rest
                into[#into + 1] = item
            end
            for _, item in ipairs(rest) do
                lead[#lead + 1] = item
            end
            qs = lead
        end
        for _, item in ipairs(qs) do
            rows[#rows + 1] = item.q.row
        end
    end
    return rows
end

-- Collapsed state per header title, held against the game's reset when the
-- map opens. saved: title -> true (collapsed) / false (open). Returns the
-- headers whose state must change, as { title, collapse } pairs. A header
-- never seen is left open, the game's own state for a new zone.
function Order.HeaderFixes(saved, headers)
    local fixes = {}
    for _, h in ipairs(headers) do
        local want = saved[h.title]
        if want == nil then
            want = false
        end
        if want ~= h.isCollapsed then
            fixes[#fixes + 1] = { title = h.title, collapse = want }
        end
    end
    return fixes
end

return Order
