--!strict
-- Leonida Menu (PC) - input: menu actions from the controller and the keyboard, the
-- open/close combo, key repeat, blocking the game's own controls while the menu is
-- open, and raw key reads for text entry.
--
-- Sources (VISE 0.9.0, docs/luau-cookbook.md "Gamepad" and scripts/lib/ui_kit_input.luau):
--   * vise.input.pad_is_down(name): the controller through SDL3 (DualSense included) or
--     XInput; names "A","B","DPAD_UP",...,"RS" (= R3). No native call, any thread.
--   * vise.input.is_down(key): the keyboard while the game window has focus.
--   * PAD::IS_CONTROL_PRESSED: the game's own menu actions, read only when VISE sees no
--     pad (hash lists from scripts/lib/ui_kit_game.luau, VISE's UI kit).
-- Blocking: PAD::DISABLE_CONTROL_ACTION on pad 0, every tick while open, for the
-- gameplay actions VISE's UI kit switches off (ui_kit_game.luau BLOCK list) minus
-- walking, so the player can still walk with the left stick like on PS5.
--
-- The keyboard is read first: VODKA's keyboard-to-pad mapper (bindings.ini) also
-- presses pad buttons for keys (arrows = D-pad, Enter/Shift = A, Backspace/R = B),
-- so while a mapped key is held the pad is ignored and one key press is one action.

local I = {}

-- The keyboard key that opens / closes the menu. F9 is free on this setup: VISE Menu
-- uses Insert/F4, Protagonist Swap F2, VODKA F10 (and F5/F6/F8/[ ] in its mapper),
-- ViceHook Scroll Lock, Custom Radio F8/PgUp/PgDn/Home/End.
I.OPEN_KEY = "F9"
-- Controller combo, as on PS5: R3 + D-pad Right (R3 = "RS" in VISE's names).
-- { modifier, button }: while the modifier is held the menu ignores its own buttons,
-- so opening / closing never changes a value (PS5: "the D-pad button waits 0.1 s").
-- Protagonist Swap uses RB + D-pad Right: ours always needs R3, never RB.
I.OPEN_PAD = { "RS", "DPAD_RIGHT" }

-- up/down/left/right: D-pad / arrows; accept: A (Cross) / Enter; back: B (Circle) /
-- Backspace; alt: X (Square) / Space; lb, rb: LB / RB (L1 / R1) / Q, E.
local ACTIONS = { "up", "down", "left", "right", "accept", "back", "alt", "lb", "rb" }

local KEYS: { [string]: { string } } = {
    up = { "UP" },
    down = { "DOWN" },
    left = { "LEFT" },
    right = { "RIGHT" },
    accept = { "RETURN" },
    back = { "BACK" },
    alt = { "SPACE" },
    lb = { "Q" },
    rb = { "E" },
}

local PAD: { [string]: string } = {
    up = "DPAD_UP",
    down = "DPAD_DOWN",
    left = "DPAD_LEFT",
    right = "DPAD_RIGHT",
    accept = "A",
    back = "B",
    alt = "X",
    lb = "LB",
    rb = "RB",
}

-- Game menu actions (GAME_MENU_*, SCRIPT_PAD_*, FRONTEND_* families) from
-- scripts/lib/ui_kit_game.luau READ table, used only when no pad is seen by VISE.
local GAME_READ: { [string]: { number } } = {
    -- In a car (live 2026-12-19) the GAME_MENU up/down actions fire once the phone action is
    -- not disabled (see BLOCK); D-pad Right there also reads as headlight / context.
    up = { 0x911CB09E, 0x0DC15ADD, 0x6319DB71 },
    down = { 0x4403F97F, 0xB1DA5574, 0x05CA7C52 },
    left = { 0xAD7FCC5B, 0x1AF81D9E, 0xA65EBAB4 },
    right = { 0x65F9EC5B, 0x82A9B758, 0xDEB34313, 0xF1301666, 0xB73BCA77 },
    accept = { 0x43DBF61F, 0x37933367, 0xC7B5340A },
    back = { 0x308588E6, 0x22A3B800, 0x156F7119 },
    alt = { 0xFBD7B3E6, 0xA4DB0458, 0x6DB8C62F },
    lb = { 0xCBD5B26E, 0xE624C062, 0xE885EF16 },
    rb = { 0x110AD1D2, 0x91E9231C, 0x17BEC168 },
}

-- Gameplay actions switched off while the menu is open (ui_kit_game.luau BLOCK list,
-- without the two "move" actions).
-- Left on while the menu is open: walking, looking, aiming, shooting, and steering / gas / brake.
local KEEP: { [number]: boolean } = {
    [0x07CE1E61] = true, -- attack
    [0xF84FA74F] = true, -- aim
}
local BLOCK: { number } = {
    0x0F39B3D4, -- radar mode
    0xE8342FF2, -- multiplayer info
    0xAC4BD4F1, -- wheel menu
    0xD9D0E1C0, -- jump
    0x8FFC75D6, -- sprint
    0xCEFD9220, -- enter vehicle
    0xB2F377E8, -- melee
    0xE30CD707, -- reload
    0xDE794E3E, -- cover
    0xDB096B85, -- duck
    0x06052D11, -- dive
    0x7DCA9C75, -- talk
    0xB73BCA77, -- context
    0xF19BE385, -- context secondary
    0x9469BE68, -- draw weapon
    0xCEE12B50, -- special ability
    0x7F8D09B8, -- next camera
    0xF63A17F9,
    0x26A18F47,
    0x09A92B8B, -- lock-on options
    0xF6BB7378,
    0x424BD2D2, -- interact
    0xFEFAB9B4, -- vehicle exit
    0x63A0D258, -- horn
    0x65D24C98, -- handbrake
    0x22E0F7E7,
    0xC870B7ED, -- veh indicator right
    0x1036A436, -- veh indicator left
    0xE3238029, -- veh fly vertical flight mode
    0x889A626F, -- vehicle weapon
    0x733901F3, -- weapon special (D-pad Up held opens a game menu, live 2026-12-20)
    0x50BA1A77, -- weapon special two
    0xC1989F95, -- quick use item (D-pad Right)
    0x73846677, -- detonate (D-pad Right)
    0xE6360A8E, -- pickup
    0x7ABC6A66, -- sniper zoom
    0xB5EEEFB7, -- melee block
    0xCDC4E4E9, -- skip cutscene (Cross)
    0x27D1C284, -- loot
    0xCF8A4ECA, -- reveal HUD (a D-pad Down tap flashes the health / status display, live 2026-12-20)
    0x7DBCD016, -- drop weapon (D-pad Down held)
    0x7A9093DE, -- cinematic slowmo (hold D-pad Down: the game's cinematic camera menu, live 2026-12-20)
    0xF1F9CD26, -- veh slowmo ud
    0x2B981F4F, -- veh slowmo up only
    0x642DE054, -- veh slowmo down only
    0x1ECA87D4, -- special ability action
    0xE72B43F4, -- focus cam
    0xE2B557A3, -- open emote wheel
    0x1DFC62AF, -- hud quick select next item
    0x038AC8CF, -- hud quick select prev item
    0x2BECBDEC, -- quick throw aim
    0xF2B5002A, -- scoped detonate
    0x827E9EE8, -- switch shoulder
    0xEED15F18, -- switch firing mode
    0x4E42696E, -- drop ammo
    0xDE54E22B, -- veh headlight next
    0x3E7CF9A4, -- veh roof
    0xAA56B926, -- veh jump
    0x5B3690F2, -- veh duck
    0xB985AA5E, -- veh grappling hook
    0xC7083798, -- veh shuffle
    0x24E94299, -- veh fly select next weapon
    0xC61611E6, -- veh drop projectile
    0x215BD5F2, -- melee attack light
    0x72C288E6, -- melee attack heavy
    0x2277FAE9, -- melee grapple
    0xEBF53058, -- parachute deploy
    0xFFBFF139, -- parachute detach
    0xDB8D69B8, -- surrender
    0xB238FE0B, -- toggle holster
    0x760A9C6F, -- interact option1
    0x84543902, -- interact option2
    0x41AC83D1, -- loot
    0x399C6619, -- loot2
    0x80F28E95, -- player menu
    0xBD38566B, -- phone camera
    0xE31C6A41, -- map
    0xD596CFB0, -- game menu extra option
    0x26E9DC00, -- game menu tab left secondary
    0x8CC9CD42, -- game menu tab right secondary
    0x89EA3FA5, -- game menu rs
    0xA8F6DE66, -- game menu ls
    0x771D6E13, -- script rup
    0xAADDC975, -- script ls
    0xD04E9FE2, -- script rs
    0xC8722109, -- script select
    0x7C0162C0, -- frontend y
    0x7DA48D2A, -- frontend rs
    0x43CDA5B0, -- frontend ls
    0x5734A944, -- frontend rdown
    0x5B48F938, -- frontend rright
    0x39336A4F, -- frontend rleft
    0xD7DE6B1E, -- frontend rup
}

-- Keys that VODKA's mapper turns into pad presses (bindings.ini); while one is held
-- the pad is not read, so a key never counts twice.
local MAPPED_KEYS = {
    "UP", "DOWN", "LEFT", "RIGHT", "RETURN", "BACK", "SHIFT", "R", "SPACE", "X", "E",
    "C", "TAB", "Q", "F", "V", "CTRL", "W", "A", "S", "D",
}

local REPEAT_FIRST = 0.38
local REPEAT_NEXT = 0.085
local REPEAT_FAST = 0.045
local FAST_AFTER = 1.6
local REPEATS = { up = true, down = true, left = true, right = true }
local KEY_GRACE = 0.3

local held_time: { [string]: number } = {}
local next_repeat: { [string]: number } = {}
local pressed: { [string]: boolean } = {}
local from_key: { [string]: boolean } = {}
local since_key = math.huge
local combo_was = false
I.device = "pad" -- "pad" or "keyboard": last used, for hints

local function key_down(k: string): boolean
    local ok, d = pcall(vise.input.is_down, k)
    return ok and d == true
end

local function pad_connected(): boolean
    local ok, c = pcall(vise.input.pad_connected)
    return ok and c == true
end

-- VODKA reads the DualSense itself (LARP_DUALSENSE=1), so VISE sees no XInput pad and
-- vise.input.pad_is_down is always false. Then the combo buttons are read from the
-- game's own control actions (live-traced 2026-12-19: D-pad Right fires the GAME_MENU
-- and FRONTEND right actions, R3 fires "look behind").
local GAME_PAD: { [string]: { number } } = {
    -- in a car D-pad Right fires headlight (0xF1301666) and context, not the menu-right actions
    DPAD_RIGHT = { 0x65F9EC5B, 0x82A9B758, 0xDEB34313, 0xF1301666, 0xB73BCA77 },
    DPAD_LEFT = { 0xAD7FCC5B, 0x1AF81D9E, 0xA65EBAB4 },
    DPAD_UP = { 0x911CB09E, 0x0DC15ADD, 0x6319DB71 },
    DPAD_DOWN = { 0x4403F97F, 0xB1DA5574, 0x05CA7C52 },
    RS = { 0x9959A6F0 },
    LB = { 0xCBD5B26E, 0xE624C062, 0xE885EF16 },
    RB = { 0x110AD1D2, 0x91E9231C, 0x17BEC168 },
    X = { 0xFBD7B3E6, 0xA4DB0458, 0x6DB8C62F },
    LT = { 0xF84FA74F },
}

-- Controller reads with the helper as a fallback (leonida/pad.luau): when VISE sees no controller and the
-- helper plugin publishes the DualSense, the menu reads the real buttons, so every game control (the phone
-- too) can be switched off while the menu is open.
local PADM = require("leonida/pad")
local helper_live = PADM.helper_live

local function pad_down(b: string): boolean
    if PADM.is_down(b) then
        return true
    end
    if pad_connected() or helper_live() then
        return false
    end
    local list = GAME_PAD[b]
    if list == nil then
        return false
    end
    for _, h in ipairs(list) do
        local okn, r = pcall(vise.native.call, "PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, h)
        if okn and r == true then
            return true
        end
    end
    return false
end

local function game_down(action: string): boolean
    local list = GAME_READ[action]
    if list == nil then
        return false
    end
    for _, h in ipairs(list) do
        local ok, r = pcall(vise.native.call, "PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, h)
        if ok and r == true then
            return true
        end
    end
    return false
end

-- True while a key that VODKA maps to a pad button is held (or was, < 0.3 s ago).
function I.keyboard_busy(): boolean
    if since_key < KEY_GRACE then
        return true
    end
    for _, k in ipairs(MAPPED_KEYS) do
        if key_down(k) then
            return true
        end
    end
    return false
end

-- Reads every menu action once per tick. `use_game` = may call PAD natives (script
-- tick with natives available).
function I.poll(dt: number, use_game: boolean)
    table.clear(pressed)
    table.clear(from_key)
    since_key += dt
    local kb_busy = I.keyboard_busy()
    local have_pad = pad_connected() or helper_live()
    local any_key = false
    for _, action in ipairs(ACTIONS) do
        local down = false
        for _, k in ipairs(KEYS[action]) do
            if key_down(k) then
                down = true
                any_key = true
                from_key[action] = true
                I.device = "keyboard"
            end
        end
        if not down and not kb_busy then
            if have_pad then
                down = pad_down(PAD[action])
            elseif use_game then
                down = game_down(action)
            end
            if down then
                I.device = "pad"
            end
        end
        if down then
            local t = held_time[action]
            if t == nil then
                held_time[action] = 0
                pressed[action] = true
                next_repeat[action] = REPEAT_FIRST
            else
                t += dt
                held_time[action] = t
                if REPEATS[action] and t >= next_repeat[action] then
                    pressed[action] = true
                    next_repeat[action] = t + (if t > FAST_AFTER then REPEAT_FAST else REPEAT_NEXT)
                end
            end
        else
            held_time[action] = nil
            next_repeat[action] = nil
        end
    end
    if any_key then
        since_key = 0
    end
end

-- What is held now counts as already pressed (the menu that just opened must not see
-- the press that opened it; a closed text box must not hand its Enter to the menu).
function I.settle()
    table.clear(pressed)
    for action in pairs(held_time) do
        next_repeat[action] = math.huge
    end
end

function I.pressed(action: string): boolean
    return pressed[action] == true
end

-- Pressed this tick by the controller (not by a key): text boxes read keys themselves.
function I.pressed_pad(action: string): boolean
    return pressed[action] == true and from_key[action] ~= true
end

function I.held(action: string): boolean
    return held_time[action] ~= nil
end

-- Seconds an action has been held (0 when not held).
function I.held_for(action: string): number
    return held_time[action] or 0
end

function I.any_held(): boolean
    return next(held_time) ~= nil
end

-- Rising edge of the open/close combo (F9, or R3 + D-pad Right).
function I.combo(): boolean
    local down = key_down(I.OPEN_KEY)
    if down then
        I.device = "keyboard"
    else
        local all = #I.OPEN_PAD > 0
        for _, b in ipairs(I.OPEN_PAD) do
            if not pad_down(b) then
                all = false
                break
            end
        end
        if all then
            down = true
            I.device = "pad"
        end
    end
    local rising = down and not combo_was
    combo_was = down
    return rising
end

-- True while the combo's modifier (R3 by default) is held on the pad.
function I.combo_mod_held(): boolean
    local m = I.OPEN_PAD[1]
    return m ~= nil and pad_down(m)
end

-- Changes the controller combo: modifier first ("RS", "RB", "RT", "X"), then the
-- button ("DPAD_RIGHT", "DPAD_LEFT", "DPAD_UP", "DPAD_DOWN", "LB", "LT").
function I.set_open_pad(modifier: string, button: string)
    I.OPEN_PAD = { modifier, button }
end

-- The controller combo as PS5 button names ("R3 + D-pad Right"), for notices and About.
local PAD_NAME: { [string]: string } = {
    RS = "R3", RB = "R1", RT = "R2", X = "Square", LB = "L1", LT = "L2",
    DPAD_RIGHT = "D-pad Right", DPAD_LEFT = "D-pad Left", DPAD_UP = "D-pad Up", DPAD_DOWN = "D-pad Down",
}
-- Which device was touched last while the menu is closed (the "how to open" pop-up shows its
-- buttons). While the menu is open I.poll keeps I.device current.
local WATCH_KEYS = { "W", "A", "S", "D", "SPACE", "SHIFT", "CTRL", "E", "F", "R", "Q", "TAB", "V", "C", "UP", "DOWN", "LEFT", "RIGHT", "RETURN", "BACK" }
local WATCH_PAD = { "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "LS", "RS", "DPAD_UP", "DPAD_DOWN", "DPAD_LEFT", "DPAD_RIGHT" }
local WATCH_AXES = { "LX", "LY", "RX", "RY" }
function I.watch_device()
    for _, k in ipairs(WATCH_KEYS) do
        if key_down(k) then
            I.device = "keyboard"
            return
        end
    end
    for vk = 1, 2 do -- the two main mouse buttons
        local ok, d = pcall(vise.input.is_key_down, vk)
        if ok and d == true then
            I.device = "keyboard"
            return
        end
    end
    for _, a in ipairs(WATCH_AXES) do
        if math.abs(PADM.axis(a)) > 0.3 then
            I.device = "pad"
            return
        end
    end
    for _, b in ipairs(WATCH_PAD) do
        if PADM.is_down(b) then
            I.device = "pad"
            return
        end
    end
end

function I.open_pad_text(): string
    local parts = {}
    for _, b in ipairs(I.OPEN_PAD) do
        table.insert(parts, PAD_NAME[b] or tostring(b))
    end
    return table.concat(parts, " + ")
end

-- True while any button of the combo is still held (after a close).
function I.combo_held(): boolean
    if key_down(I.OPEN_KEY) then
        return true
    end
    for _, b in ipairs(I.OPEN_PAD) do
        if pad_down(b) then
            return true
        end
    end
    return false
end

-- Switches the game's own use of the menu buttons off for this frame (pad 0).
-- Script tick only. Call every tick while the menu is open.
-- Actions the menu itself has to read when VISE sees no pad (VODKA reading a DualSense
-- directly): disabling phone stops the GAME_MENU up/down actions in a car, look behind is
-- R3, headlight is D-pad Right in a car, lock-on is D-pad Down in a car (live 2026-12-19).
-- With a pad VISE can read, or on the keyboard, the menu reads the buttons / keys itself,
-- so these are switched off too and the game does not react behind the menu.
local BLOCK_SHARED: { number } = {
    0x4CF871D0, -- phone
    0x9959A6F0, -- look behind
    0xF1301666, -- vehicle headlight
    0xF8982F00, -- lock-on
}

-- Every other control the game has on the menu's own buttons (read from the game's control table, 1.0.2.1):
-- the Jason / Lucia switch and the radio are among those of D-pad Left and Right. Controls that sit on a
-- second button as well are left alone.
local BUTTON_CONTROLS: { number } = {
    -- D-pad Up
    0x6BE9C207, 0x360F061B, 0x5641487B, 0x3076E97C, 0x914F6EDD, 0xCB73EFB9, 0x125A70E5, 0x468911EE,
    0x9352939D, 0xF3B879F1, 0x59E9DC49, 0x8F87BFD6,
    -- D-pad Down
    0x8A7B8833, 0xF8480EED, 0x57260F88, 0x29502FE5, 0x0A1E5701, 0x548B5C3F,
    -- D-pad Left
    0x532DC05E, 0x73AE2036, 0x1C698089, 0xB67162ED, 0xD0910414, 0x9046260A, 0xE4FBA92E, 0x3C99CA5C,
    0xFCCCCBD8, 0x540B2C5C, 0x9EDC8D65, 0xCD5E4FF4, 0xCBBCB0CB, 0x1C69712E, 0xB727B129, 0xC97792B7,
    0x3A87B2D8, 0x7D7CF35A, 0x1560354B, 0xE0D75B00, 0x7851FB31, 0xA5FB9DC0,
    -- D-pad Right
    0x35FE20E3, 0x8E0362ED, 0x41E80497, 0x619669D1, 0x20190AB4, 0xCD8E8A8E, 0x83A3CD53, 0xF72F6DE8,
    0x9E9C0EE4, 0x52BE9169, 0x4CE9B3CB, 0x5909B64B, 0x390937FC, 0x51B5B887, 0x6D1319BE, 0x5D1BFA76,
    0x953B1C10, 0x69723D06, 0x23B3BDBA, 0x28725E5D,
    -- Cross
    0x750C8010, 0xD2928083, 0x8DDDC16E, 0xEF3A81B7, 0x5482C195, 0x739D6261, 0x1A0D4342, 0x0A59034E,
    0x52C5C34A, 0xEB2AC491, 0x413686D7, 0x61490738, 0x33B2A8CC, 0x1257E930, 0x1007C9C5, 0x72E56985,
    0xCA856CEC, 0x4E6DCD13, 0x3E3510F9, 0x5737D14A, 0x5181713D, 0x832D9210, 0x6B4B1347, 0xBE8593AF,
    0x60D39471, 0x37CDD50F, 0x4DADD5C3, 0x43F2959C, 0x9D7E7661, 0x79767699, 0x661857B3, 0xAABDB7DE,
    0xB0141808, 0x11263883, 0x841EF93B, 0x9B995AE2, 0x085E9AC1, 0x2574FAB0, 0x4989FC43, 0xD2C95F49,
    -- Circle
    0xBD4D8186, 0x470DC190, 0x9F64627B, 0xEA422238, 0x904922CB, 0x3B24C470, 0x3D028483, 0xB28245D7,
    0xB872A5B8, 0x8E90C7BB, 0x1708C8B9, 0x2C66CA1F, 0x1BC42A84, 0xE9094BA0, 0x702C0B91, 0xF1142FE4,
    0x74DBAFDD, 0xA5EC10D8, 0xED3BB0FF, 0x20A15217, 0x0522B243, 0xB006F331, 0xF14FD435, 0x12AFF52C,
    0x31CBD5FD, 0x0AE69619, 0xD3ECF82F, 0xB28318C0, 0xD10A3A36, 0x6340FADA, 0xB40A9BDB, 0xE2473BF0,
    0x0907DC75, 0xCFD5FC77, 0xB2869D28, 0xE7D49E21, 0x514CDF47,
    -- Square
    0x65678015, 0x98F5E04C, 0xD5D78128, 0x0DFBE25B, 0xCC3E622D, 0xCBCF42DA, 0xD4506299, 0xE7172434,
    0xC2B9058A, 0x207C4592, 0x28CA46BF, 0x74E9074B, 0x8A97C7EF, 0x71D60860, 0xEADF6A33, 0x9FB6CB2D,
    0x6C1D0DCA, 0xEA150E72, 0xFF9D2E42, 0x18D32FBE, 0x83809060, 0x44CD301B, 0xAB8C1145, 0x3E99917E,
    0xA3C6D24E, 0xEA6052C6, 0x3117B2C4, 0xFFD753FB, 0x2401939B, 0x4AF4D473, 0xA9F2F468, 0xA303F462,
    0x4FA794DF, 0xE66974E6, 0xADEAF48C, 0xE3BF959B, 0x72BAD5AA, 0x7B247722, 0xFEDBB790, 0x378D778F,
    0x264C5A8E, 0x5E38BAEB, 0x4D437B2C, 0xC70BFBB8, 0xE3B41DAE,
}

-- Full block: BLOCK_SHARED plus every game menu / D-pad action the menu would otherwise read
-- (GAME_READ, GAME_PAD), so a held D-pad or a press does nothing in the game behind the menu.
local BLOCK_FULL: { number } = {}
do
    local seen: { [number]: boolean } = {}
    local function add(h: number)
        if not seen[h] and not KEEP[h] then
            seen[h] = true
            table.insert(BLOCK_FULL, h)
        end
    end
    for _, h in ipairs(BLOCK) do
        seen[h] = true
    end
    for _, h in ipairs(BLOCK_SHARED) do
        add(h)
    end
    for _, h in ipairs(BUTTON_CONTROLS) do
        add(h)
    end
    for _, list in pairs(GAME_READ) do
        for _, h in ipairs(list) do
            add(h)
        end
    end
    for _, list in pairs(GAME_PAD) do
        for _, h in ipairs(list) do
            add(h)
        end
    end
end

-- FRONTEND up, down, left, right, accept, cancel, X, LB, RB
local EXCLUSIVE: { number } = { 0x6319DB71, 0x05CA7C52, 0xA65EBAB4, 0xDEB34313, 0xC7B5340A, 0x156F7119, 0x6DB8C62F, 0xE885EF16, 0x17BEC168 }
local EXCLUSIVE_SET: { [number]: boolean } = {}
for _, h in ipairs(EXCLUSIVE) do
    EXCLUSIVE_SET[h] = true
end

-- Blocked controls that still read as pressed (one log line each): shows what a menu button still does.
local leaked: { [number]: boolean } = {}
local function log_leaks()
    for _, h in ipairs(BLOCK) do
        if not leaked[h] then
            local ok, r = pcall(vise.native.call, "PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, h)
            if ok and r == true then
                leaked[h] = true
                pcall(vise.log, string.format("leonida: control %08X still reads pressed while blocked", h))
            end
        end
    end
end

local function block_list(list: { number }, skip: { [number]: boolean }?)
    local call = vise.native.call
    for _, h in ipairs(list) do
        if skip == nil or not skip[h] then
            call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, h, false)
        end
    end
end

function I.block_game()
    pcall(block_list, BLOCK)
    if next(held_time) ~= nil then
        log_leaks()
    end
    if pad_connected() or helper_live() or I.device == "keyboard" then
        pcall(block_list, BLOCK_FULL, EXCLUSIVE_SET)
        -- the FRONTEND actions of the menu's buttons are made exclusive: whatever else the game
        -- has on the same button (hold D-pad Up = a phone app shortcut, ...) is ignored this frame
        for _, h in ipairs(EXCLUSIVE) do
            pcall(vise.native.call, "PAD::SET_INPUT_EXCLUSIVE", "i32,u32->", 0, h)
        end
    end
end

----------------------------------------------------------------------------- text entry

local TYPE_KEYS = {
    "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O", "P", "Q", "R",
    "S", "T", "U", "V", "W", "X", "Y", "Z", "0", "1", "2", "3", "4", "5", "6", "7", "8", "9",
    "SPACE", "MINUS", "PERIOD", "COMMA",
    "NUMPAD0", "NUMPAD1", "NUMPAD2", "NUMPAD3", "NUMPAD4", "NUMPAD5", "NUMPAD6", "NUMPAD7",
    "NUMPAD8", "NUMPAD9",
}
local TYPE_CHAR: { [string]: string } = {
    SPACE = " ", MINUS = "-", PERIOD = ".", COMMA = ",",
    NUMPAD0 = "0", NUMPAD1 = "1", NUMPAD2 = "2", NUMPAD3 = "3", NUMPAD4 = "4",
    NUMPAD5 = "5", NUMPAD6 = "6", NUMPAD7 = "7", NUMPAD8 = "8", NUMPAD9 = "9",
}
local SHIFTED: { [string]: string } = { MINUS = "_" }

local text_prev: { [string]: boolean } = {}

-- Keyboard typing for a text box, once per tick: returns the characters typed this
-- tick ("" when none), and whether Backspace / Enter went down this tick.
function I.read_typing(): (string, boolean, boolean)
    local out = ""
    local shift = key_down("SHIFT")
    for _, k in ipairs(TYPE_KEYS) do
        local d = key_down(k)
        if d and not text_prev[k] then
            local ch = TYPE_CHAR[k]
            if shift and SHIFTED[k] ~= nil then
                ch = SHIFTED[k]
            end
            if ch == nil then
                ch = if shift then k else string.lower(k)
            end
            out ..= ch
            since_key = 0
            I.device = "keyboard"
        end
        text_prev[k] = d
    end
    local bk = key_down("BACK")
    local back = bk and not text_prev.BACK
    text_prev.BACK = bk
    local en = key_down("RETURN")
    local enter = en and not text_prev.RETURN
    text_prev.RETURN = en
    if back or enter then
        since_key = 0
        I.device = "keyboard"
    end
    return out, back, enter
end

-- Takes what is held now as already seen by read_typing.
function I.settle_typing()
    for _, k in ipairs(TYPE_KEYS) do
        text_prev[k] = key_down(k)
    end
    text_prev.BACK = key_down("BACK")
    text_prev.RETURN = key_down("RETURN")
end

-- Button names for hints, for the device used last.
function I.name(action: string): string
    if I.device == "keyboard" then
        local k = {
            accept = "Enter", back = "Backspace", up = "Up", down = "Down", left = "Left",
            right = "Right", alt = "Space", lb = "Q", rb = "E", open = I.OPEN_KEY,
        }
        return k[action] or action
    end
    local p = {
        accept = "Cross", back = "Circle", up = "Up", down = "Down", left = "Left",
        right = "Right", alt = "Square", lb = "L1", rb = "R1", open = "R3 + Right",
    }
    return p[action] or action
end

return I
