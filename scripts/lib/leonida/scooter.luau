--!nonstrict
-- Leonida Menu (PC) - cars at Scooter Bros.
--
-- The game keeps every owned car as an inventory item (vehiclespec_<model>_base_spec_item) on a parking spot
-- of an owned garage, linked to a stored vehicle record (paint, parts, rims, plate) by its save key. The Scooter
-- Bros app lists those items. store() makes the record of the car you sit in with the game's own call and adds
-- the item on a free spot, so the car is part of the save the next time the game saves.
-- Script ticks only (natives).

local M = {}

local C = vise.native.call
local function L_wait(ms: number)
    (M :: any).wait(ms) -- set by the garage section: the menu's job wait
end
local LUCIA = 0xD058819F -- both characters' cars are kept in this inventory
local PROPERTY_ROOT = 8 -- index of the property storage in the inventory
local ITEM_ROOT = 0xBAD2E902
local STORAGE_ROOT = 7 -- index of the vehicle storage: cars that are yours without standing in a garage
local ITEM_STORAGE = 0x87C367A9
local ITEM_POOL = 0xD74179C5 -- its pool: numbered slots, no garage needed, listed by the app (the game uses it itself)
local POOL_SLOTS = 40
local SLOT_GARAGE = 0x8D67A626 -- a garage's own spots (the other containers are street parking)
local CAPACITY: { [number]: number } = {
    [vise.joaat("garage_01")] = 1,
    [vise.joaat("garage_02")] = 2,
    [vise.joaat("garage_03")] = 3,
}
local SPOT = {}
for k = 0, POOL_SLOTS - 1 do
    SPOT[k + 1] = vise.joaat("slotid_vehicle_" .. k)
end
-- garages the game has not opened for sale: a car there could not be reached. 1D285CDB is in the game's data only:
-- it has no door in the world, so nothing new is put there.
local CLOSED: { [number]: boolean } = { [0x1D285CDB] = true, [0x54B80379] = true, [0x5F5294A6] = true, [0x01C675FB] = true }
local BONUS: { [number]: boolean } = { [0xA5E222D4] = true, [0x3A65E599] = true, [0x6B73F22B] = true }
M.APP_LIMIT = 40 -- the Scooter Bros app lists at most this many cars

-- type descriptors of the two script objects the add call takes: [descriptor + 0x10] is the type's hash.
-- Both sit in one read-only module, so the distance between them is fixed for this game build.
local TYPE_CAR_LO, TYPE_CAR_HI = 0xCBEDE33A, 0x97D4E296
local TYPE_ADD_LO, TYPE_ADD_HI = 0xDF027728, 0xD21B3990
local CAR_TO_ADD = 0x1FA7208228 - 0x1FA71EA5A0
local REASON_GIVEN = vise.joaat("given")

local function num(v: any): number?
    if type(v) == "number" then
        return v
    end
    if type(v) == "string" then
        return tonumber((string.gsub(v, "^0[xX]", "")), 16)
    end
    return nil
end

local function call(name: string, sig: string, ...: any): any
    local ok, r = pcall(C, name, sig, ...)
    return if ok then r else nil
end

local function inventory(): number?
    local id = call("INVENTORY::_INVENTORY_GET_INVENTORY_OF_CHARACTER", "u32->i32", LUCIA)
    return if type(id) == "number" and id ~= 0 and id ~= -1 then id else nil
end

local function child(id: number, parent: buffer, i: number): buffer?
    local c = buffer.create(256)
    return if call("INVENTORY::_INVENTORY_GET_INVENTORY_ITEM_CHILD", "i32,buf,i32,buf->b", id, parent, i, c) == true then c else nil
end

local function kids(b: buffer): number
    return math.min(buffer.readu32(b, 0x38), 64)
end

-- The stored record id of a car item, or nil; then its home garage and spot (0 = none).
local function record_of(id: number, item: buffer): (number?, number, number)
    local obj = num(call("INVENTORY::_INVENTORY_GET_ITEM_DATA_WITH_GUID", "i32,buf->u64", id, item))
    local d = if obj ~= nil and obj > 65536 then vise.memory.read(obj + 8, 0x24) else nil
    if d == nil then
        return nil, 0, 0
    end
    return buffer.readu32(d, 0x18), buffer.readu32(d, 0x20), buffer.readu32(d, 4)
end

-- The cars outside the garages: counted once each (a car in use is listed here and in its garage).
local function read_storage(id: number, out: any)
    local g = buffer.create(32)
    if call("INVENTORY::_INVENTORY_FIND_GUID_AT_SLOT", "i32,i32,buf->b", id, STORAGE_ROOT, g) ~= true then
        return
    end
    local root = buffer.create(256)
    call("INVENTORY::INVENTORY_GET_INVENTORY_ITEM", "i32,buf,buf,b->b", id, g, root, false)
    if buffer.readu32(root, 0x10) ~= ITEM_STORAGE then
        return
    end
    for i = 0, kids(root) - 1 do
        local s = child(id, root, i)
        if s ~= nil then
            local is_pool = buffer.readu32(s, 0x10) == ITEM_POOL
            local used: { [number]: number } = {}
            for v = 0, kids(s) - 1 do
                local car = child(id, s, v)
                if car ~= nil then
                    used[buffer.readu32(car, 0x24)] = buffer.readu32(car, 0x10)
                    local key, home, spot = record_of(id, car)
                    for _, ga in ipairs(out.garages) do -- the home of a car that is out stays reserved for it
                        if home ~= 0 and ga.usable and ga.property == home and spot ~= 0 and ga.cars[spot] == nil then
                            ga.cars[spot] = buffer.readu32(car, 0x10)
                            out.free = math.max(0, out.free - 1)
                        end
                    end
                    if key == nil or key == 0 or not out.keys[key] then
                        out.total += 1
                    end
                    if key ~= nil then
                        out.keys[key] = true
                    end
                end
            end
            if is_pool then
                out.pool = { property = 0, item = s, cars = used, pool = true }
            end
        end
    end
end

-- { garages = { { property, capacity, guid, cars = { [slot hash] = item } } }, stored, free, spots } or nil.
function M.read(): any?
    local id = inventory()
    if id == nil then
        return nil
    end
    local g = buffer.create(32)
    if call("INVENTORY::_INVENTORY_FIND_GUID_AT_SLOT", "i32,i32,buf->b", id, PROPERTY_ROOT, g) ~= true then
        return nil
    end
    local root = buffer.create(256)
    call("INVENTORY::INVENTORY_GET_INVENTORY_ITEM", "i32,buf,buf,b->b", id, g, root, false)
    if buffer.readu32(root, 0x10) ~= ITEM_ROOT then
        return nil
    end
    local out = { id = id, garages = {}, stored = 0, free = 0, spots = 0, sample = nil :: buffer?, total = 0, keys = {} :: { [number]: boolean }, pool = nil :: any }
    for i = 0, kids(root) - 1 do
        local p = child(id, root, i)
        for a = 0, (if p then kids(p) else 0) - 1 do
            local cont = child(id, p :: buffer, a)
            for d = 0, (if cont then kids(cont) else 0) - 1 do
                local ga = child(id, cont :: buffer, d)
                local cap = ga and CAPACITY[buffer.readu32(ga, 0x10)]
                if ga ~= nil and cap ~= nil then
                    local prop = buffer.readu32(p :: buffer, 0x10)
                    local own = buffer.readu32(cont :: buffer, 0x24) == SLOT_GARAGE and not CLOSED[prop]
                    local rec = { property = prop, capacity = cap, item = ga, cars = {} :: { [number]: number }, n = 0, usable = own }
                    for v = 0, kids(ga) - 1 do
                        local car = child(id, ga, v)
                        if car ~= nil then
                            rec.cars[buffer.readu32(car, 0x24)] = buffer.readu32(car, 0x10)
                            rec.n += 1
                            out.sample = out.sample or car
                            local key = record_of(id, car)
                            if key ~= nil and key ~= 0 then
                                out.keys[key] = true
                            end
                        end
                    end
                    out.stored += rec.n
                    if own then
                        out.spots += cap
                        out.free += math.max(0, cap - rec.n)
                    end
                    table.insert(out.garages, rec)
                end
            end
        end
    end
    out.total = out.stored
    read_storage(id, out)
    return out
end

function M.free_spot(st: any): (any, number?)
    for pass = 1, 2 do -- normal garages first, bonus (edition) garages last
        for _, g in ipairs(st.garages) do
            if g.usable and g.n < g.capacity and (BONUS[g.property] == true) == (pass == 2) then
                for k = 1, g.capacity do
                    if g.cars[SPOT[k]] == nil then
                        return g, SPOT[k]
                    end
                end
            end
        end
    end
    local pool = st.pool -- no garage spot left: the storage that needs none
    if pool ~= nil then
        for k = 1, POOL_SLOTS do
            if pool.cars[SPOT[k]] == nil then
                return pool, SPOT[k]
            end
        end
    end
    return nil, nil
end

local function has_type(desc: number, lo: number, hi: number): boolean
    local m = vise.memory.read(desc, 24)
    return m ~= nil and buffer.readu32(m, 16) == lo and buffer.readu32(m, 20) == hi
end

local function write_ptr(b: buffer, at: number, v: number)
    buffer.writeu32(b, at, v % 0x100000000)
    buffer.writeu32(b, at + 4, v // 0x100000000)
end

-- The address of a buffer's bytes, checked by reading them back.
local function address(b: buffer): number?
    local h = string.match(tostring(b), "0x(%x+)")
    local a = h and tonumber(h, 16)
    if a == nil then
        return nil
    end
    a += 8
    local m = vise.memory.read(a, 64)
    if m == nil then
        return nil
    end
    for i = 0, 60, 4 do
        if buffer.readu32(m, i) ~= buffer.readu32(b, i) then
            return nil
        end
    end
    return a
end

-- The two type descriptors, or nil and why (another game build, no parked car to learn from).
function M.types(st: any): (number?, any)
    if st.sample == nil then
        return nil, "no stored car to learn from"
    end
    local obj = num(call("INVENTORY::_INVENTORY_GET_ITEM_DATA_WITH_GUID", "i32,buf->u64", st.id, st.sample))
    local head = if obj ~= nil and obj > 65536 then vise.memory.read(obj, 8) else nil
    if head == nil then
        return nil, "no car data"
    end
    local car = buffer.readu32(head, 0) + buffer.readu32(head, 4) * 0x100000000
    if not has_type(car, TYPE_CAR_LO, TYPE_CAR_HI) then
        return nil, "car type not found"
    end
    if not has_type(car + CAR_TO_ADD, TYPE_ADD_LO, TYPE_ADD_HI) then
        return nil, "add type not found"
    end
    return car, car + CAR_TO_ADD
end

-- Everything store() needs, without changing anything: { garage, spot, item, car_type, add_type } or nil, why.
function M.plan(model_name: string): (any?, string?)
    local st = M.read()
    if st == nil then
        return nil, "The garages cannot be read right now"
    end
    if st.total >= M.APP_LIMIT then
        return nil, string.format("Scooter Bros is full (%d cars)", M.APP_LIMIT)
    end
    local g, spot = M.free_spot(st)
    if g == nil then
        return nil, "No free spot left in your garages"
    end
    local item = vise.joaat("vehiclespec_" .. string.lower(model_name) .. "_base_spec_item")
    if call("ITEMDATABASE::_ITEMDATABASE_IS_KEY_VALID", "u32,u32->b", item, 0) ~= true then
        return nil, "The game has no storable version of this vehicle"
    end
    local car_type, add_type = M.types(st)
    if car_type == nil then
        return nil, "Not possible on this game version (" .. tostring(add_type) .. ")"
    end
    return { state = st, garage = g, spot = spot, item = item, car_type = car_type, add_type = add_type }, nil
end

-- Makes the stored vehicle record (paint, parts, rims, plate) of vehicle `v`; its id, or nil. The first call
-- refuses some cars (mission and personal ones), the second makes the same record without that check.
function M.record(v: any): number?
    local key = call("VEHICLE::_ADD_VEHICLE_TO_STORED_VEHICLES", "h->u32", v)
    if type(key) ~= "number" or key == 0 then
        key = call("VEHICLE::_ADD_VEHICLE_TO_STORED_STATES", "h,b->u32", v, true)
    end
    return if type(key) == "number" and key ~= 0 then key else nil
end

-- Is mod item `item` in the parts list of stored vehicle record `key`? nil: could not be read.
-- GTA VI 1.0.2.1: image + 0xA4B9C2C = record count, + 0xA4B9C30 = array of record pointers;
-- record + 0x10 = key, + 0x20 = number of parts, + 0x28 = parts (4 bytes each). Only reads.
function M.record_has(key: number, item: number): boolean?
    local ok, found = pcall(function(): boolean?
        local base = tonumber(tostring(vise.native.call("VISE::_GAME_IMAGE_BASE", "->u64")))
        if base == nil then
            return nil
        end
        local function ptr(b: buffer, at: number): number
            return buffer.readu32(b, at + 4) * 4294967296 + buffer.readu32(b, at)
        end
        local head = vise.memory.read(base + 0xA4B9C2C, 16) :: buffer
        local n = buffer.readu32(head, 0)
        if n < 1 or n > 400 then
            return nil
        end
        local list = vise.memory.read(ptr(head, 4), n * 8) :: buffer
        for i = n - 1, 0, -1 do
            local r = vise.memory.read(ptr(list, i * 8), 0x40) :: buffer
            if buffer.readu32(r, 0x10) == key then
                local parts = buffer.readu32(r, 0x20)
                if parts < 1 or parts > 400 then
                    return nil
                end
                local d = vise.memory.read(ptr(r, 0x28), parts * 4) :: buffer
                for k = 0, parts - 1 do
                    if buffer.readu32(d, k * 4) == item then
                        return true
                    end
                end
                return false
            end
        end
        return nil
    end)
    return if ok then found else nil
end

-- Adds the item for stored vehicle record `key` where plan `p` says. Returns the game's answer.
function M.add(p: any, key: number): (any, string?)
    local extra = buffer.create(64)
    write_ptr(extra, 0, p.car_type)
    buffer.writeu32(extra, 8 + 0x04, if p.garage.pool then 0 else p.spot)
    buffer.writeu32(extra, 8 + 0x0C, math.random(0x10000000, 0x7FFFFFFF)) -- serial number: any new value
    buffer.writeu32(extra, 8 + 0x18, key)
    buffer.writeu32(extra, 8 + 0x1C, 32) -- parked, with a record
    buffer.writeu32(extra, 8 + 0x20, p.garage.property)
    buffer.writeu8(extra, 8 + 0x2C, 1)
    local ea = address(extra)
    if ea == nil then
        return nil, "no address"
    end
    local req = buffer.create(128)
    write_ptr(req, 0, p.add_type)
    buffer.writeu32(req, 8, REASON_GIVEN)
    buffer.writeu32(req, 8 + 0x1C, p.item)
    buffer.writei32(req, 8 + 0x20, 1)
    buffer.copy(req, 8 + 0x24, p.garage.item, 0, 16)
    buffer.writeu32(req, 8 + 0x34, p.spot)
    write_ptr(req, 8 + 0x40, ea)
    return call("INVENTORY::_INVENTORY_ADD_ITEM_BY_GUID", "i32,buf->i32", p.state.id, req), nil
end

-- Every stored car: { hash = item, key = record, item = buffer, where = "garage" | "pool" | "out", property }.
-- "out": in the world or the last car driven. Such a car is also in its garage list; it is returned once.
function M.list(): { any }?
    local id = inventory()
    if id == nil then
        return nil
    end
    local out: { any } = {}
    local by_key: { [number]: any } = {}
    local function add(car: buffer, where: string, property: number)
        local key = record_of(id, car)
        local e = { hash = buffer.readu32(car, 0x10), key = key or 0, item = car, where = where, property = property }
        local old = if e.key ~= 0 then by_key[e.key] else nil
        if old ~= nil then
            if where == "out" then
                old.where = "out"
            end
            return
        end
        if e.key ~= 0 then
            by_key[e.key] = e
        end
        table.insert(out, e)
    end
    local function root_at(slot: number, item: number): buffer?
        local g = buffer.create(32)
        if call("INVENTORY::_INVENTORY_FIND_GUID_AT_SLOT", "i32,i32,buf->b", id, slot, g) ~= true then
            return nil
        end
        local root = buffer.create(256)
        call("INVENTORY::INVENTORY_GET_INVENTORY_ITEM", "i32,buf,buf,b->b", id, g, root, false)
        return if buffer.readu32(root, 0x10) == item then root else nil
    end
    local root = root_at(PROPERTY_ROOT, ITEM_ROOT)
    if root == nil then
        return nil
    end
    for i = 0, kids(root) - 1 do
        local p = child(id, root, i)
        for a = 0, (if p then kids(p) else 0) - 1 do
            local cont = child(id, p :: buffer, a)
            for d = 0, (if cont then kids(cont) else 0) - 1 do
                local ga = child(id, cont :: buffer, d)
                if ga ~= nil and CAPACITY[buffer.readu32(ga, 0x10)] ~= nil then
                    for v = 0, kids(ga) - 1 do
                        local car = child(id, ga, v)
                        if car ~= nil then
                            add(car, "garage", buffer.readu32(p :: buffer, 0x10))
                        end
                    end
                end
            end
        end
    end
    local store = root_at(STORAGE_ROOT, ITEM_STORAGE)
    for i = 0, (if store then kids(store) else 0) - 1 do
        local s = child(id, store :: buffer, i)
        for v = 0, (if s then kids(s) else 0) - 1 do
            local car = child(id, s :: buffer, v)
            if car ~= nil then
                add(car, if buffer.readu32(s :: buffer, 0x10) == ITEM_POOL then "pool" else "out", 0)
            end
        end
    end
    return out
end

-- Takes one stored car (record `key`, item `hash`) out of the list for good, then its record. A car that is
-- out is refused. The item is looked up again by its key, so a list that is out of date cannot hit another
-- car. The removal call takes the item's guid (its first 16 bytes). A job (waits). True, or false and why.
function M.delete(key: number, hash: number): (boolean, string?)
    if key == 0 then
        return false, "This car has no record, so it can't be told apart"
    end
    local id = inventory()
    local list = M.list()
    if id == nil or list == nil then
        return false, "The garages cannot be read right now"
    end
    local hit: any = nil
    for _, e in ipairs(list) do
        if e.key == key and e.hash == hash then
            hit = e
        end
    end
    if hit == nil then
        return false, "This car is not in the list any more"
    end
    if hit.where == "out" then
        return false, "This car is out. Send it back first"
    end
    local guid = buffer.create(32)
    buffer.copy(guid, 0, hit.item, 0, 16)
    call("INVENTORY::_REMOVE_INVENTORY_ITEM_BY_GUID", "i32,buf->i32", id, guid)
    for _ = 1, 8 do
        L_wait(150)
        local now = M.list()
        local there = now == nil
        for _, e in ipairs(now or {}) do
            if e.key == key then
                there = true
            end
        end
        if not there then
            if M.record_has(key, 1) ~= nil then -- the record is still there: nothing points to it now
                call("VEHICLE::_REMOVE_VEHICLE_CACHED_STATE", "u32->", key)
            end
            return true, nil
        end
    end
    return false, "The game did not delete this car"
end

return M
