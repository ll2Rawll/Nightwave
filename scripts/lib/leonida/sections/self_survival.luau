-- Leonida Menu (PC) - section "self": Survival (new in v0.7.1), at the end of Self Menu > Health & body.
-- Hunger and thirst fall over time; food and drinks fill them; at 0 you lose health.
-- Built by self.luau (M.build). Limits and default values are the PS5 menu's own.
-- PC: food and drinks can't be put in the inventory yet, so picking one in Consumables counts as
-- eating / drinking it. Food you already carry counts when its amount in the inventory goes down.
-- No natives at load time or in build (CORE_API.md section 9 rule 2).

local C = require("leonida/sections/self_core")
local CO = require("leonida/sections/self_cons")

local M = {}

local L: any = nil
local rows = C.rows

local bars = { food = 100.0, drink = 100.0 }
local watch = { ped = nil :: string?, inv = nil :: number?, at = 0, i = 0, seen = {} :: { [number]: number } }
local warned = { food = false, drink = false, zero = false }
local hurt = 0.0 -- health points owed (whole points are taken)
local shown: any = nil -- what the overlay draws ({ food, drink, warn }), nil: nothing

-- { hash, is_drink }: what counts, in one list for the inventory watch
local ITEMS: { any } = {}
local BY_HASH: { [number]: any } = {}

-- Things on the Food / Drinks pages that are no meal
local NOT_A_MEAL = { ["Coffee Grounds"] = true }

local function fill(is_drink: boolean, n: number)
    if is_drink then
        bars.drink = math.min(100, bars.drink + C.val(rows.sv_drink, 40) * n)
    else
        bars.food = math.min(100, bars.food + C.val(rows.sv_food, 40) * n)
    end
end

-- A food / drink row was pressed for you and the game did not add the item: it counts as eaten.
-- Returns the text to show, nil when Survival is off or the item is no food / drink.
function C.survival_use(hash: number, name: string, amount: number): string?
    local it = BY_HASH[hash]
    if it == nil or not C.on(rows.survival) then
        return nil
    end
    fill(it.drink, amount)
    if it.drink then
        C.survival_text = string.format("%s: thirst %d %%", name, math.floor(bars.drink + 0.5))
    else
        C.survival_text = string.format("%s: hunger %d %%", name, math.floor(bars.food + 0.5))
    end
    return C.survival_text
end

local function watch_reset()
    watch.ped, watch.inv, watch.i = nil, nil, 0
    table.clear(watch.seen)
end

-- A few items at a time (all of them in about 2 s): a smaller amount than last time = eaten / drunk.
local function watch_tick(ped: string)
    if watch.ped ~= ped then
        watch_reset()
        watch.ped = ped
        watch.inv = CO.inventory_id(ped)
    end
    if watch.inv == nil then
        if C.every("survival.inv", 5.0) then
            watch.inv = CO.inventory_id(ped)
        end
        return
    end
    for _ = 1, 6 do
        watch.i = watch.i % #ITEMS + 1
        local it = ITEMS[watch.i]
        local q = CO.quantity(watch.inv, it.hash)
        if q >= 0 then
            local before = watch.seen[it.hash]
            if before ~= nil and q < before then
                fill(it.drink, before - q)
                L.log(string.format("survival: item %x %d -> %d, hunger %d thirst %d", it.hash, before, q, bars.food, bars.drink))
            end
            watch.seen[it.hash] = q
        end
    end
end

local function warn_tick()
    local limit = C.val(rows.sv_warn, 20)
    if bars.food > limit then
        warned.food = false
    elseif not warned.food and limit > 0 then
        warned.food = true
        L.notify("You are hungry: eat something.")
    end
    if bars.drink > limit then
        warned.drink = false
    elseif not warned.drink and limit > 0 then
        warned.drink = true
        L.notify("You are thirsty: drink something.")
    end
end

local function hurt_tick(ped: string, dt: number)
    if bars.food > 0 and bars.drink > 0 then
        warned.zero = false
        hurt = 0
        return
    end
    local rate = C.val(rows.sv_damage, 2)
    if rate <= 0 or C.wants_invincible() or C.on(rows.inf_health) then
        hurt = 0
        return
    end
    if not warned.zero then
        warned.zero = true
        L.notify("Starving or dying of thirst: you lose health. Eat or drink.")
    end
    if not C.every("survival.hurt", 0.5) then
        hurt += dt
        return
    end
    hurt += dt
    local mx, hp = C.max_health(ped), C.health(ped)
    if mx == nil or hp == nil or hp <= 0 then
        return
    end
    local points = math.floor(mx * rate / 100 * hurt)
    if points >= 1 then
        hurt = 0
        C.set_health(ped, math.max(0, hp - points))
    end
end

local function survival_tick(dt: number)
    local ped = L.ped()
    if ped == nil or C.st.possess ~= nil then
        shown = nil
        return
    end
    if C.is_dead(ped) then
        -- a new life starts full
        bars.food, bars.drink = 100, 100
        hurt = 0
        shown = nil
        watch_reset()
        return
    end
    local step = C.clamp(dt, 0, 0.5)
    bars.food = math.max(0, bars.food - step * 100 / (C.val(rows.sv_hunger_min, 60) * 60))
    bars.drink = math.max(0, bars.drink - step * 100 / (C.val(rows.sv_thirst_min, 45) * 60))
    if C.every("survival.watch", 0.25) then
        watch_tick(ped)
    end
    warn_tick()
    hurt_tick(ped, step)
    if C.on(rows.sv_bars) then
        shown = { food = bars.food, drink = bars.drink, warn = C.val(rows.sv_warn, 20) }
    else
        shown = nil
    end
end

----------------------------------------------------------------------------- bars (overlay)

local function draw_bar(x: number, y: number, w: number, h: number, s: number, label: string, v: number, warn: number, r: number, g: number, b: number)
    if v <= warn then
        r, g, b = 0.93, 0.22, 0.18
    end
    pcall(vise.ui.draw_text, x, y, string.format("%s %d%%", label, math.floor(v + 0.5)), 1, 1, 1, 0.95)
    local by = y + 20 * s
    pcall(vise.ui.draw_rect, x, by, w, h, 0, 0, 0, 0.55, 3 * s)
    if v > 0 then
        pcall(vise.ui.draw_rect, x, by, math.max(2, w * v / 100), h, r, g, b, 0.95, 3 * s)
    end
end

-- Render thread (inside the menu's HUD callback): no natives here.
local function draw_bars()
    local d = shown
    if d == nil then
        return
    end
    local ok, vw, vh = pcall(vise.ui.viewport_size)
    if not ok or type(vw) ~= "number" or type(vh) ~= "number" or vw < 100 or vh < 100 or vw ~= vw then
        return
    end
    local s = vh / 1080
    local x, y, w, h = vw * 0.02, vh * 0.62, 190 * s, 9 * s
    pcall(vise.ui.draw_rect, x - 8 * s, y - 6 * s, w + 16 * s, 80 * s, 0, 0, 0, 0.45, 5 * s)
    draw_bar(x, y, w, h, s, "Hunger", d.food, d.warn, 0.96, 0.62, 0.20)
    draw_bar(x, y + 37 * s, w, h, s, "Thirst", d.drink, d.warn, 0.25, 0.65, 0.98)
end

local wrapper: any = nil

function M.install()
    local UI = L.ui
    if type(UI) ~= "table" or type(UI.draw) ~= "function" or UI.__survival_draw ~= nil then
        return
    end
    local orig = UI.draw
    UI.__survival_draw = orig
    wrapper = function(view: any, toasts: any)
        pcall(draw_bars)
        return orig(view, toasts)
    end
    UI.draw = wrapper
end

function M.unload(_reason: string)
    shown = nil
    local UI = L.ui
    if type(UI) == "table" and wrapper ~= nil and UI.draw == wrapper then
        UI.draw = UI.__survival_draw
        UI.__survival_draw = nil
    end
    wrapper = nil
end

----------------------------------------------------------------------------- rows

function M.build(Lapi: any, page: any)
    L = Lapi
    for _, set in ipairs({ { CO.FOOD, false }, { CO.DRINKS, true } }) do
        for _, item in ipairs(set[1] :: any) do
            if not NOT_A_MEAL[item[1]] then
                local it = { hash = item[2], drink = set[2] }
                table.insert(ITEMS, it)
                BY_HASH[item[2]] = it
            end
        end
    end

    page:separator("Survival")
    rows.survival = page:toggle({
        label = "Hunger & thirst",
        icon_hash = "0x881d1193",
        help = "You get hungry and thirsty over time. Eat and drink (Self Menu > Consumables, or food you carry) or you lose health.",
        on_enable = function(_row)
            bars.food, bars.drink = 100, 100
            warned.food, warned.drink, warned.zero = false, false, false
            hurt = 0
            watch_reset()
        end,
        on_tick = function(dt, _row)
            survival_tick(dt)
        end,
        on_disable = function(_row)
            shown = nil
        end,
    })
    rows.sv_bars = page:toggle({
        label = "Show bars",
        default = true,
        icon_hash = "0x9705a34b",
        help = "Shows the hunger and thirst bars on the left of the screen.",
    })
    local function num(label: string, min: number, max: number, step: number, default: number, icon_hash: string, help: string): any
        return page:slider({
            label = label,
            min = min,
            max = max,
            step = step,
            default = default,
            icon_hash = icon_hash,
            help = help,
        })
    end
    rows.sv_hunger_min = num("Hunger empty (min)", 5, 240, 5, 60, "0xfcb21626", "Minutes until a full hunger bar is empty.")
    rows.sv_thirst_min = num("Thirst empty (min)", 5, 240, 5, 45, "0xfcb21626", "Minutes until a full thirst bar is empty.")
    rows.sv_food = num("Food restores (%)", 5, 100, 5, 40, "0x881d1193", "How much one food item fills the hunger bar.")
    rows.sv_drink = num("Drink restores (%)", 5, 100, 5, 40, "0xc2e82c2c", "How much one drink fills the thirst bar.")
    rows.sv_damage = num("Damage at 0 (%/s)", 0, 20, 1, 2, "0x4f4d22fa", "Health lost each second while a bar is empty (0 = none).")
    rows.sv_warn = num("Warning at (%)", 0, 50, 5, 20, "0x8b2c8eaf", "A message is shown and the bar turns red at this value (0 = no message).")
end

return M
