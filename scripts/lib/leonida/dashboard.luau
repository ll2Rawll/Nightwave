-- Nightwave's directory uses real Main Menu row objects. No extra handlers
-- for actions, game state or save data. Only the pinned row IDs are stored.
local D = { tab = 1, recent = {}, pins = {}, columns = 3, size = 6 }
local loaded = false
function D.rows(L, source)
    if not loaded then
        loaded = true
        local saved = L.store_get("nightwavePins")
        if type(saved) == "table" then
            for _, uid in ipairs(saved) do
                if #D.pins >= 32 then break end
                if type(uid) == "string" and not table.find(D.pins, uid) then
                    table.insert(D.pins, uid)
                end
            end
        end
    end
    local rows = {}
    if D.tab == 1 then
        for _, row in ipairs(source) do
            if row.kind ~= "separator" then table.insert(rows, row) end
        end
    else
        for _, uid in ipairs(if D.tab == 2 then D.pins else D.recent) do
            for _, row in ipairs(source) do
                if row.uid == uid then
                    table.insert(rows, row)
                    break
                end
            end
        end
    end
    return rows
end

function D.pin(L, row)
    local i = table.find(D.pins, row.uid)
    if i then
        table.remove(D.pins, i)
    else
        table.insert(D.pins, row.uid)
    end
    if not L.store_set("nightwavePins", table.clone(D.pins)) then
        L.menu_notice("Favorites changed for this session only")
    end
end

function D.visit(row)
    local i = table.find(D.recent, row.uid)
    if i then table.remove(D.recent, i) end
    table.insert(D.recent, 1, row.uid)
    if #D.recent > D.size then table.remove(D.recent) end
end

function D.navigate(input, frame, rows)
    local step = if input.pressed("lb") then -1 elseif input.pressed("rb") then 1 else 0
    if step ~= 0 then
        D.tab = (D.tab + step - 1) % 3 + 1
        frame.sel, frame.first, frame.sel_row = 1, 1, nil
        return true
    end
    local n, i = #rows, frame.sel - 1
    if n == 0 then return false end
    if input.pressed("right") then
        i = (i + 1) % n
    elseif input.pressed("left") then
        i = (i - 1) % n
    elseif input.pressed("up") or input.pressed("down") then
        local line = (i // D.columns + (if input.pressed("up") then -1 else 1)) % math.ceil(n / D.columns)
        i = math.min(n - 1, line * D.columns + i % D.columns)
    end
    frame.sel, frame.sel_row = i + 1, rows[i + 1]
    return false
end

return D
