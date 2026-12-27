--!nonstrict
-- The clips inside an animation dictionary. The game has no native that lists them, so their names are read
-- from its loaded clip store (game build 1.0.2.1, the only one VISE runs on). Reads only.
-- A catalogue name is a dictionary; the clips in it have names of their own ("base", "idle_a", ...).

local M = {}

local STORE_POOL, STORE_ENTRIES, STORE_BUCKETS, STORE_COUNT = 0x0AB3CE30, 0x0AB3CE78, 0x0AB3CE88, 0x0AB3CE90
local base: number? = nil

local function u32(a: number): number?
    local r = vise.memory.read(a, 4)
    return if r ~= nil then buffer.readu32(r, 0) else nil
end

local function u64(a: number): number?
    local r = vise.memory.read(a, 8)
    return if r ~= nil then buffer.readu32(r, 4) * 4294967296 + buffer.readu32(r, 0) else nil
end

local function read(dict: string): { string }?
    if base == nil then
        base = tonumber(tostring(vise.native.call("VISE::_GAME_IMAGE_BASE", "->u64")))
    end
    local b = base
    if b == nil then
        return nil
    end
    local h = vise.joaat(dict)
    local buckets, count, entries, pool = u64(b + STORE_BUCKETS), u32(b + STORE_COUNT), u64(b + STORE_ENTRIES), u64(b + STORE_POOL)
    if buckets == nil or entries == nil or pool == nil or count == nil or count == 0 or count > 1000000 then
        return nil
    end
    local i, slot, steps = u32(buckets + (h % count) * 4), nil, 0
    while i ~= nil and i ~= 0xFFFFFFFF and steps < 64 do
        steps += 1
        local e = entries + i * 12
        if u32(e) == h then
            slot = u32(e + 4)
            break
        end
        i = u32(e + 8)
    end
    if slot == nil then
        return nil
    end
    local d = u64(pool + (slot % 4194304) * 16)
    if d == nil or d < 65536 or u32(d + 0x68) ~= h then
        return nil -- not loaded
    end
    local list, n = u64(d + 0x48), u32(d + 0x50)
    if list == nil or list < 65536 or n == nil then
        return nil
    end
    local out: { string } = {}
    for k = 0, math.min(n, 512) - 1 do
        local node, guard = u64(list + k * 8), 0
        while node ~= nil and node > 65536 and guard < 32 and #out < 400 do
            guard += 1
            local clip = u64(node + 8)
            local at = if clip ~= nil and clip > 65536 then u64(clip + 0x28) else nil
            local s = if at ~= nil and at > 65536 then vise.memory.read_string(at) else nil
            if s ~= nil and string.find(s, "^[%w_@/:%.%-%^]+$") then
                s = string.gsub(s, "^pack:/", "")
                s = string.gsub(s, "%.clip$", "")
                table.insert(out, s)
            end
            node = u64(node + 0x18)
        end
    end
    table.sort(out)
    return out
end

-- Clips made for something other than a body: camera, props, the helper the props hang on.
local function for_body(name: string): boolean
    return string.find(name, "_cam$") == nil and string.find(name, "camera", 1, true) == nil and string.find(name, "object", 1, true) == nil
        and string.find(name, "helper", 1, true) == nil and string.find(name, "_prop", 1, true) == nil
end

-- Names of the clips a person can play in a LOADED dictionary, sorted; nil when they cannot be read.
function M.list(dict: string): { string }?
    local ok, all = pcall(read, dict)
    if not ok or all == nil then
        return nil
    end
    local out: { string } = {}
    for _, s in ipairs(all) do
        if for_body(s) then
            table.insert(out, s)
        end
    end
    return if #out > 0 then out else all
end

-- The clip to start with: the steady one of the dictionary, not a way into or out of it.
function M.first(list: { string }): number
    local best, score = 1, -1
    for i, s in ipairs(list) do
        local v = 1
        if s == "base" then
            v = 9
        elseif string.find(s, "base", 1, true) then
            v = 7
        elseif string.find(s, "loop", 1, true) then
            v = 6
        elseif string.find(s, "idle", 1, true) then
            v = 5
        elseif string.find(s, "action", 1, true) then
            v = 4
        elseif string.find(s, "enter", 1, true) or string.find(s, "exit", 1, true) or string.find(s, "trans", 1, true) or string.find(s, "outro", 1, true) then
            v = 0
        end
        if v > score then
            best, score = i, v
        end
    end
    return best
end

return M
