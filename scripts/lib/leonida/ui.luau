--!strict
-- Leonida Menu (PC) - drawing, in the look of Leonida v0.7 (AlexZero's PS5 menu).
-- Runs on the render thread inside vise.ui.on_hud (VISE 0.9.0 DX12 ImGui overlay:
-- draw_rect / draw_line / draw_text / draw_image / measure_text / viewport_size /
-- load_font). Natives are NOT allowed here: core.luau builds a plain `view` table on
-- the script tick and this module only paints it. Every vise.ui call that can fail is
-- wrapped, and core calls UI.draw inside pcall as well.
--
-- Look and numbers: docs/v07/LAYOUT_v07.md (measured on the v0.7 screenshots) and
-- docs/LOOK.md. All sizes below are in 1080p pixels; the menu scales with screen height.
-- Pictures come from scripts\lib\leonida\art\ (docs/INSTALL.md "Fonts and art"); a
-- missing picture is skipped or replaced by plain shapes, never an error.
--
-- Frame cost: VISE decodes a picture the first time it is drawn and builds the font atlas after
-- a new font is loaded, both inside the frame. So the fonts are loaded once soon after the start
-- and the pictures (art + row icons) are preloaded one every other frame in the background
-- (preload_step), never all in the frame the menu first opens. Text widths and "..." cuts are
-- cached per font (measure / fit), and only the rows on screen are ever drawn (core builds them).

local UI = {}
local Afterglow = require("leonida/afterglow")
local Deck = require("leonida/deck")
UI.afterglow = false
UI.scene = {} :: any
UI.picture = nil :: any
UI.probe_pictures = nil :: any

UI.VERSION_TEXT = "8.2.1 PC"
UI.TITLE_TEXT = "Nightwave"
UI.LINK_TEXT = "-Glockyespresso on Discord-" -- a line in dashes gets hearts (Purp Drank: crowns) in their place
UI.FOOTER_TEXT = "Ported By MurdaMan"

-- Fonts (TTF under scripts\). "@art" (title and link only) draws the picture from
-- ART_DIR instead of text; when the picture is missing the *_FALLBACK font is used.
local FONT_DIR = "lib/leonida/fonts/"
UI.FONT_TITLE = "@art"
UI.FONT_LINK = "@art"
UI.FONT_SECOND = "" -- "" = the overlay's own typeface (Segoe UI)
UI.FONT_BODY = ""
UI.FONT_FOOTER = ""
UI.FONT_TITLE_FALLBACK = FONT_DIR .. "seguibli.ttf"
UI.FONT_LINK_FALLBACK = FONT_DIR .. "segoesc.ttf"
UI.ART_DIR = "lib/leonida/art/"

-- Row icon pictures (leonida/icons.luau: hash -> name, preload order); optional.
local icons_ok, icons_mod = pcall(require, "leonida/icons")
local ICONS: any = if icons_ok and type(icons_mod) == "table" then icons_mod else {}
local ICON_DIR: string = if type(ICONS.DIR) == "string" then ICONS.DIR else "icons/"
local icon_paths: { [string]: string } = {} -- name -> "icons/<name>.png" (no string building per frame)

-- What made the last frame slow (core logs it with "slow draw"); nil when nothing special.
UI.last_slow = nil :: string?

local function rgb(r: number, g: number, b: number, a: number?): { number }
    return { r / 255, g / 255, b / 255, a or 1 }
end

-- "Leonida (default)": the v0.7 colours (LAYOUT_v07.md). Header, 2nd header, selection
-- bar and footer share one left-to-right gradient #2756F3 -> #0E185C.
local T = {
    header_a = rgb(39, 86, 243), -- Header background (start)
    header_b = rgb(27, 55, 168), -- mid point (presets set it; not drawn)
    header_c = rgb(14, 24, 92), -- Header background (end)
    title = rgb(255, 255, 255), -- Title Leonida
    link = rgb(255, 255, 255), -- Link
    croc = rgb(10, 24, 88), -- Crocodile image
    palms = rgb(44, 84, 236), -- Palms image
    subheader_bg = rgb(39, 86, 243), -- 2nd header background (start)
    subheader_bg_end = rgb(14, 24, 92),
    version_text = rgb(255, 255, 255),
    subheader_text = rgb(255, 255, 255), -- Page title
    position_text = rgb(255, 255, 255), -- Position 1/9
    list_bg = rgb(0, 0, 0, 0.70),
    option = rgb(255, 255, 255),
    value = rgb(255, 255, 255),
    disabled = rgb(128, 130, 142),
    bar = rgb(39, 86, 243, 0.90), -- Selection bar (start)
    bar_end = rgb(14, 24, 92, 0.90),
    selected = rgb(255, 255, 255),
    selected_value = rgb(255, 255, 255),
    sep_text = rgb(255, 255, 255),
    sep_line = rgb(120, 130, 255, 0.40), -- periwinkle (v0.6 shots), fades to 0 next to the text
    row_icon = rgb(255, 255, 255),
    scroll_thumb = rgb(0, 0, 0, 0.35), -- v0.6 shows no bright scrollbar on a long page
    scroll_track = rgb(0, 0, 0, 0.10),
    slider_fill = rgb(38, 78, 216),
    slider_track = rgb(95, 102, 156),
    slider_track_sel = rgb(95, 102, 156),
    slider_frame = rgb(114, 122, 172),
    slider_knob = rgb(255, 255, 255, 0), -- v0.7 shows no knob; raise the opacity to get one
    toggle_on = rgb(56, 44, 196), -- indigo pill (v0.6 shot lc_813241)
    toggle_off = rgb(128, 128, 128, 0.80), -- neutral grey on dark rows, bluish on the selection bar
    list_arrows = rgb(255, 255, 255),
    list_slash = rgb(118, 116, 116),
    menu_arrows = rgb(255, 255, 255), -- Menu arrows & tick
    footer_bg = rgb(39, 86, 243), -- Footer background (start)
    footer_bg_end = rgb(14, 24, 92),
    footer_text = rgb(255, 255, 255),
    footer_left = rgb(10, 24, 88), -- Footer left image
    footer_right = rgb(44, 84, 236), -- Footer right image
    heart = rgb(255, 105, 180), -- pink tint of the heart picture
    heart_shape = rgb(255, 105, 180), -- heart drawn with shapes when the picture is missing
    help_bg = rgb(0, 0, 0, 0.70),
    help_text = rgb(235, 238, 248),
    hint_text = rgb(170, 178, 205),
    toast_bg = rgb(8, 12, 40, 0.88),
    toast_accent = rgb(46, 91, 255),
    toast_text = rgb(255, 255, 255),
    box_bg = rgb(8, 12, 40, 0.94),
    box_field = rgb(0, 0, 0, 0.55),
    banner_bg = rgb(150, 24, 44, 0.92),
    banner_text = rgb(255, 255, 255),
}
UI.theme = T

-- "Vice Nights" extras (PC, v0.7.1): set by Settings > Theme > GUI for looks with modern = true.
UI.modern = false
-- "No Limits" (the default look): the same controls on the plain v0.7.1 layout.
UI.clean = false
-- "Christmas": snowy trees with lights in the header, falling snow.
UI.xmas = false
-- "Purp Drank": double cups in the header, purple smoke and sparks, crowns in the footer.
UI.purp = false
-- "Hood Mode": a masked cook stirring his pot on the header, which is his counter.
UI.hood = false
-- "Weed Mode": a girl smoking a blunt at her table (bong, dab rig, pen), leaves falling, plants swaying.
UI.weed = false
-- Each picture gets its own colour while the "Row icons" colour was not edited by hand.
UI.icon_tints = false
local PINK, CYAN, GOLD, GREEN, VIOLET, ORANGE, RED, SKY =
    rgb(255, 105, 180), rgb(94, 234, 255), rgb(255, 205, 80), rgb(90, 235, 150), rgb(190, 145, 255), rgb(255, 155, 70), rgb(255, 95, 95), rgb(120, 175, 255)
local TINTS: { [string]: { number } } = {
    star = GOLD, star_o = GOLD, bolt = GOLD, sun = GOLD, key = GOLD, lock = GOLD, chest = GOLD, warning = GOLD,
    heart = PINK, lipstick = PINK, spray = PINK, note = PINK, hanger = PINK, shirt = PINK, cocktail = PINK,
    health = RED, skull = RED, bomb = RED, pistol = RED, crosshair = RED, target = RED, bullets = RED, mag = RED, no = RED, trash = RED, cross_box = RED,
    flame = ORANGE, burger = ORANGE, meteor = ORANGE, paw = ORANGE, wrench = ORANGE, toolbox = ORANGE, boxes = ORANGE, trailer = ORANGE,
    droplet = SKY, plane = SKY, boat = SKY, shield = SKY, umbrella = SKY, snowflake = SKY, gear = SKY, computer = SKY, tv = SKY,
    leaf = GREEN, pin = GREEN, map = GREEN, person = GREEN, two_people = GREEN, shoe = GREEN, dumbbell = GREEN, barbell = GREEN, house = GREEN, garage = GREEN,
    moon = VIOLET, eye = VIOLET, focus = VIOLET, joystick = VIOLET, clock = VIOLET, book = VIOLET, meditate = VIOLET,
}

local function clock_now(): number
    local vt = (vise :: any).time
    if type(vt) == "table" and type(vt.clock) == "function" then
        local ok, c = pcall(vt.clock)
        if ok and type(c) == "number" then
            return c
        end
    end
    return 0
end

-- Gradient direction per gradient (key = its start colour key): 1 left-right, 2 top-bottom.
UI.grad_dir = {} :: { [string]: number }

-- Layout in 1080p pixels (LAYOUT_v07.md "at 1080p"); misc_settings' Layout page
-- changes w, header_h, row_h, max_rows, radius, anchor, offsets and the show_* flags.
UI.layout = {
    scale = 1,
    w = 402,
    header_h = 87,
    sub_h = 32,
    row_h = 32,
    footer_h = 38,
    pad = 11.25,
    max_rows = 11,
    radius = 8, -- Layout "Corner radius" units (PS5 scale): 8 -> 6 px at 1080p
    anchor = 1, -- 1 right, 2 centre, 3 left
    margin_x = 116, -- 1920 - 1402 - 402
    top = 182,
    offset_x = 0,
    offset_y = 0,
    toast_w = 380,
    show_header_images = true,
    show_link = true,
    show_footer = true,
    show_scrollbar = true,
    show_row_icons = true,
    show_version = true,
    fade_title = true, -- title and the line under it slowly change colour
    show_hint = true, -- the "how to open" pop-up, top right, while the menu is closed
    animations = true,
}

----------------------------------------------------------------------------- fonts

-- ImGui sizes a font by ascent - descent; Barlow's em is 1000 of 1200 units, so 21.6 px
-- gives the 18 px em that matches the v0.7 text widths.
local BODY_PX = 21.6
local SMALL_PX = 19.2
local TITLE_PX = 55
local LINK_PX = 15.6

-- Where the cap-height centre sits in the ImGui line box (hhea ascent/descent, OS/2 cap).
local CAP_MID: { [string]: number } = {
    ["BarlowCondensed-Bold.ttf"] = 0.5417,
    ["Barlow-SemiBold.ttf"] = 0.5417,
    ["seguibli.ttf"] = 0.548,
    ["segoesc.ttf"] = 0.475,
}

-- The outline version of each font file.
local VEC_OF: { [string]: string } = {
    ["BarlowCondensed-Bold.ttf"] = "barlow_condensed",
    ["Barlow-SemiBold.ttf"] = "barlow",
    ["montserrat"] = "montserrat",
    ["oswald"] = "oswald",
    ["bangers"] = "bangers",
    ["fredoka"] = "fredoka",
    ["comic_neue"] = "comic_neue",
    ["press_start"] = "press_start",
}

-- Overlays that load no font files draw the overlay's own typeface at `px` instead (weight 1 = semibold).
type Font = { id: number?, path: string, cap: number, px: number, weight: number, vec: any, vec_cap: number }
local MENU_ZOOM = 1.12 -- the whole menu a little larger than v0.7, with larger text

local fonts = {
    key = { s = -1, kh = -1, title = "", link = "", second = "", body = "", footer = "" } :: any,
    caption = nil :: Font?,
    body = nil :: Font?,
    second = nil :: Font?,
    footer = nil :: Font?,
    small = nil :: Font?,
    title = nil :: Font?,
    link = nil :: Font?,
    ready = {} :: { [number]: boolean },
    line_h = {} :: { [number]: number },
}

local function file_name(path: string): string
    return string.match(path, "([^/]+)$") or path
end

-- Fonts as outlines (leonida/glyphs/*.luau): with frame generation on, VISE's overlay loads no font files, so
-- the letters are turned into rectangles at the size they are needed. One set of letters per font and size.
local vecf = { sets = {} :: { [string]: any }, mods = {} :: { [string]: any }, n = 0, queue = {} :: { any }, want = {} :: { any }, }
local VEC_ROWS = 4 -- scan lines per pixel row

local function vec_set(name: string, px: number): any
    local m = vecf.mods[name]
    if m == nil then
        local ok, mod = pcall(require, "leonida/glyphs/" .. name) -- vise-validate: ignore
        m = if ok and type(mod) == "table" and type(mod.g) == "table" then mod else false
        vecf.mods[name] = m
    end
    if m == false then
        return nil
    end
    local key = name .. "|" .. px
    local set = vecf.sets[key]
    if set == nil then
        local cap = math.max(5, math.floor(m.size * px + 0.5)) -- capitals are a whole number of pixels high
        vecf.n += 1
        set = { m = m, cap = cap, k = cap / m.cap, n = vecf.n, h = px, adv = {}, made = {} }
        vecf.sets[key] = set
        table.insert(vecf.queue, { set = set, ch = 33 })
    end
    return set
end

-- Width of one letter, or nil when the font lacks it.
local function vec_adv(set: any, ch: number): number?
    local a = set.adv[ch]
    if a == nil then
        local d = set.m.g[ch]
        a = if d ~= nil then (tonumber(string.match(d, "^%d+")) or 0) * set.k else false
        set.adv[ch] = a
    end
    return a or nil
end

-- The letters of a UTF-8 text as code points (kept per text), or false when it is not valid UTF-8.
local codes_of: { [string]: any } = {}
local codes_n = 0
local function codes(s: string): any
    local l = codes_of[s]
    if l ~= nil then
        return l
    end
    l = {}
    local i, n = 1, #s
    while i <= n do
        local a = string.byte(s, i)
        local more = if a < 0x80 then 0 elseif a >= 0xC2 and a < 0xE0 then 1 elseif a >= 0xE0 and a < 0xF0 then 2 elseif a >= 0xF0 and a < 0xF5 then 3 else -1
        if more < 0 or i + more > n then
            l = false
            break
        end
        local v = if more == 0 then a else a % 2 ^ (6 - more)
        for k = 1, more do
            v = v * 64 + string.byte(s, i + k) % 64
        end
        table.insert(l, v)
        i += more + 1
    end
    if codes_n >= 2000 then
        codes_of, codes_n = {}, 0
    end
    codes_of[s] = l
    codes_n += 1
    return l
end

local function vec_width(set: any, s: string): number?
    local list = codes(s)
    if list == false then
        return nil
    end
    local w = 0
    for _, ch in ipairs(list) do
        local a = vec_adv(set, ch)
        if a == nil then
            return nil
        end
        w += a
    end
    return w
end

-- Works out one letter: 8 bytes per rectangle, from the pen on the base line.
local function vec_make(set: any, ch: number): any
    local d, k = set.m.g[ch], set.k
    local floor, ceil = math.floor, math.ceil
    local lines: { [number]: any } = {} -- scan line -> crossings { x, direction }
    local x0, x1, l0, l1 = math.huge, -math.huge, math.huge, -math.huge
    for ct in string.gmatch(d, "|([^|]+)") do
        local xs, ys, n = {}, {}, 0
        for a, b in string.gmatch(ct, "(%-?%d+),(%-?%d+)") do
            n += 1
            local px = (tonumber(a) :: number) * k
            xs[n], ys[n] = px, -(tonumber(b) :: number) * k * VEC_ROWS - 0.5 -- in scan lines
            x0, x1 = math.min(x0, px), math.max(x1, px)
        end
        for i = 1, n do
            local j = i % n + 1
            local a, b, dir = i, j, 1
            if ys[i] > ys[j] then
                a, b, dir = j, i, -1
            end
            local from, to = ceil(ys[a]), ceil(ys[b]) - 1
            if to >= from then
                local slope = (xs[b] - xs[a]) / (ys[b] - ys[a])
                local x = xs[a] + (from - ys[a]) * slope
                for l = from, to do
                    local t = lines[l]
                    if t == nil then
                        lines[l] = { { x, dir } }
                    else
                        t[#t + 1] = { x, dir }
                    end
                    x += slope
                end
                l0, l1 = math.min(l0, from), math.max(l1, to)
            end
        end
    end
    if l1 < l0 then
        return { b = buffer.create(0), n = 0 }
    end
    -- One rectangle per stroke and pixel row: the overlay smooths edges that lie between pixels. Rows whose
    -- stroke stays in place become one tall rectangle (the overlay takes only so many a frame).
    local out, count = {}, 0
    local open: { any } = {} -- the strokes of the rows above that can still grow
    for row = floor(l0 / VEC_ROWS), floor(l1 / VEC_ROWS) do
        local groups, g = {}, nil -- scan lines in a row with the same number of strokes
        for q = 0, VEC_ROWS - 1 do
            local hits = lines[row * VEC_ROWS + q]
            local spans, n = {}, 0
            if hits ~= nil then
                for i = 2, #hits do -- a few crossings: sorted in place
                    local h, m = hits[i], i - 1
                    while m >= 1 and hits[m][1] > h[1] do
                        hits[m + 1] = hits[m]
                        m -= 1
                    end
                    hits[m + 1] = h
                end
                local wind, from = 0, 0
                for _, h in ipairs(hits) do
                    if wind == 0 then
                        from = h[1]
                    end
                    wind += h[2]
                    if wind == 0 and h[1] - from > 0.02 then
                        spans[n + 1], spans[n + 2] = from, h[1]
                        n += 2
                    end
                end
            end
            if g ~= nil and g.n == n then
                for i = 1, n do
                    g[i] += spans[i]
                end
                g.lines += 1
            else
                g = spans :: any
                g.n, g.q, g.lines = n, q, 1
                table.insert(groups, g)
            end
        end
        local now = {}
        for _, s in ipairs(groups) do
            for i = 1, s.n, 2 do
                local a, b = s[i] / s.lines, s[i + 1] / s.lines
                local y0, y1 = row + s.q / VEC_ROWS, row + (s.q + s.lines) / VEC_ROWS
                local run = nil
                for _, o in ipairs(open) do
                    if o[4] == y0 and math.abs(o[1] - a) < 0.22 and math.abs(o[2] - b) < 0.22 then
                        run = o
                        break
                    end
                end
                if run ~= nil then
                    run[4] = y1
                else
                    run = { a, b, y0, y1 }
                    count += 1
                    out[count] = run
                end
                table.insert(now, run)
            end
        end
        open = now
    end
    local b = buffer.create(count * 8) -- 1/16 pixels: x, y, w, h
    for i, run in ipairs(out) do
        local o = (i - 1) * 8
        buffer.writei16(b, o, floor(run[1] * 16 + 0.5))
        buffer.writei16(b, o + 2, floor(run[3] * 16 + 0.5))
        buffer.writeu16(b, o + 4, math.max(1, floor((run[2] - run[1]) * 16 + 0.5)))
        buffer.writeu16(b, o + 6, math.max(1, floor((run[4] - run[3]) * 16 + 0.5)))
    end
    return { b = b, n = count }
end

local function new_font(path: string, px: number): Font
    local f: Font = { id = nil, path = path, cap = CAP_MID[file_name(path)] or 0.5, px = math.max(8, math.floor(px / 1.2 + 0.5)), weight = 1, vec = nil, vec_cap = 0 }
    if path ~= "" and path ~= "@art" then
        local ok, id = pcall(vise.ui.load_font, path, math.clamp(math.floor(px + 0.5), 6, 128))
        if ok and type(id) == "number" and id > 0 then
            f.id = id
        end
        local vn = VEC_OF[file_name(path)]
        if vn ~= nil then
            f.vec = vec_set(vn, f.px)
            f.vec_cap = if f.vec ~= nil then f.vec.cap else 0
        end
    end
    return f
end

local function body_path(p: string?): string
    if p == nil or p == "@art" then
        return ""
    end
    return p
end

-- Measured text widths per font id (0 = the overlay font): w[id][text]; h[id] = line height.
-- fit[id][max_w in half pixels][text] = the cut text. Cleared when it holds MCACHE_MAX texts or
-- the fonts change.
local MCACHE_MAX = 4096
local mcache = {
    n = 0,
    w = {} :: { [number]: { [string]: number } },
    h = {} :: { [number]: number },
    fit = {} :: { [number]: { [number]: { [string]: string } } },
    fallback = false, -- set when a measure could not ask the overlay (then nothing is cached)
}

local function mcache_clear()
    mcache.n = 0
    mcache.w = {}
    mcache.h = {}
    mcache.fit = {}
end

local function load_fonts(s: number, kh: number)
    -- compared field by field: this runs every frame, so no key string is built
    local k = fonts.key
    if
        k.s == s
        and k.kh == kh
        and k.title == UI.FONT_TITLE
        and k.link == UI.FONT_LINK
        and k.second == UI.FONT_SECOND
        and k.body == UI.FONT_BODY
        and k.footer == UI.FONT_FOOTER
    then
        return
    end
    k.s = s
    k.kh = kh
    k.title = UI.FONT_TITLE
    k.link = UI.FONT_LINK
    k.second = UI.FONT_SECOND
    k.body = UI.FONT_BODY
    k.footer = UI.FONT_FOOTER
    UI.last_slow = "fonts loaded"
    mcache_clear()
    fonts.ready = {}
    fonts.line_h = {}
    vecf.sets, vecf.queue, vecf.want = {}, {}, {}
    fonts.caption = new_font("", 15.6 * s)
    fonts.body = new_font(body_path(UI.FONT_BODY), BODY_PX * s)
    fonts.second = new_font(body_path(UI.FONT_SECOND), BODY_PX * s)
    fonts.footer = new_font(body_path(UI.FONT_FOOTER), BODY_PX * s)
    fonts.small = new_font(body_path(UI.FONT_BODY), SMALL_PX * s)
    local tp = if UI.FONT_TITLE == "@art" or UI.FONT_TITLE == nil then UI.FONT_TITLE_FALLBACK else UI.FONT_TITLE
    local lp = if UI.FONT_LINK == "@art" or UI.FONT_LINK == nil then UI.FONT_LINK_FALLBACK else UI.FONT_LINK
    local tf = new_font(tp, TITLE_PX * s * kh)
    if tf.id == nil and tf.vec == nil then
        tf = new_font(body_path(UI.FONT_BODY), TITLE_PX * 0.8 * s * kh)
    end
    local lf = new_font(lp, LINK_PX * s * kh)
    if lf.id == nil and lf.vec == nil then
        lf = new_font(body_path(UI.FONT_BODY), LINK_PX * s * kh)
    end
    fonts.title = tf
    fonts.link = lf
end

-- The font id usable this frame (nil: overlay default font, also while it is loading).
local function fid(f: Font?): number?
    if f == nil or f.id == nil then
        return nil
    end
    local id = f.id :: number
    if fonts.ready[id] then
        return id
    end
    local ok, pushed = pcall(vise.ui.push_font, id)
    if ok and pushed == true then
        pcall(vise.ui.pop_font)
        fonts.ready[id] = true
        return id
    end
    return nil
end

local function capmid(f: Font?): number
    if f ~= nil and fid(f) ~= nil then
        return f.cap
    end
    return 0.5
end

----------------------------------------------------------------------------- primitives

-- A theme colour that is missing (nil) is skipped. Every part of the menu runs in its own pcall
-- (UI.draw), so one bad value cannot cut the rest of the frame.
local frame_no = 0 -- counts UI.draw calls
local raw_rect = vise.ui.draw_rect
-- The overlay takes about 8192 rectangles a frame and leaves out the rest. used = drawn so far this frame;
-- body / small = what the outline fonts would take (all texts / the small print), drawn or not; lean = 0 every
-- text in the picked font, 1 the small print in the overlay's typeface, 2 everything but the title.
local load_ = { used = 0, body = 0, small = 0, lean = 0 }
local LOAD_MAX = 7300
local draw_rect = raw_rect

-- Opening and closing: the menu fades in while it slides in from its side of the screen, and goes back the
-- same way. While it moves, every shape is drawn moved by dx and with its alpha times `a`; the layout itself
-- does not change. k: 0 = closed, 1 = fully open.
local OPEN_TIME, CLOSE_TIME, OPEN_SLIDE = 0.28, 0.2, 70 -- seconds, seconds, 1080p pixels
local opening = { k = 0, last = 0, moving = false, a = 1, dx = 0 }
UI.opening = opening
local function moving_rect(x: number, y: number, w: number, h: number, r: number, g: number, b: number, a: number, rad: number)
    raw_rect(x + opening.dx, y, w, h, r, g, b, a * opening.a, rad)
end
-- One step per frame. Returns whether the menu is drawn (open, or still on its way out).
local function opening_step(open: boolean): boolean
    opening.a, opening.dx = 1, 0
    draw_rect = raw_rect
    local target = if open then 1 else 0
    if opening.k == target then
        opening.moving = false
        return open
    end
    local now = clock_now()
    if UI.layout.animations == false then
        opening.k = target
    elseif not opening.moving then
        opening.moving = true -- its first frame
    else
        -- a slow frame does not skip it, and it always ends even if the clock stands still
        local dt = math.clamp(now - opening.last, 0.004, 0.05)
        opening.k = if open then math.min(1, opening.k + dt / OPEN_TIME) else math.max(0, opening.k - dt / CLOSE_TIME)
    end
    opening.last = now
    return open or opening.k > 0
end
-- From here on this frame's shapes belong to the menu.
local function opening_apply(s: number, from_left: boolean)
    local k = opening.k
    if k >= 1 then
        return
    end
    opening.a = math.min(1, k * 1.5)
    opening.dx = math.floor((1 - k) ^ 3 * OPEN_SLIDE * s + 0.5) * (if from_left then -1 else 1)
    draw_rect = moving_rect
end

local function rect(x: number, y: number, w: number, h: number, c: { number }?, a: number?, r: number?)
    if c == nil then
        return
    end
    local alpha = a or c[4] or 1
    if not (w > 0 and h > 0 and alpha > 0) then
        return
    end
    load_.used += 1
    draw_rect(x, y, w, h, c[1] or 1, c[2] or 1, c[3] or 1, alpha, r or 0)
end

-- Shapes that never change are worked out once and replayed: 8 numbers per rectangle
-- (x, y, w, h, r, g, b, alpha), whole pixels relative to a corner. The moving parts are drawn live.
local function replay(b: buffer, n: number, x: number, y: number, alpha: number)
    load_.used += n
    local f32, draw = buffer.readf32, draw_rect
    for o = 0, n * 32 - 32, 32 do
        draw(x + f32(b, o), y + f32(b, o + 4), f32(b, o + 8), f32(b, o + 12),
            f32(b, o + 16), f32(b, o + 20), f32(b, o + 24), alpha * f32(b, o + 28), 0)
    end
end

local function put(b: buffer, i: number, x: number, y: number, w: number, h: number, r: number, g: number, bl: number, a: number): number
    if not (w > 0 and h > 0) then
        return i
    end
    local o, wr = i * 32, buffer.writef32
    wr(b, o, x)
    wr(b, o + 4, y)
    wr(b, o + 8, w)
    wr(b, o + 12, h)
    wr(b, o + 16, r)
    wr(b, o + 20, g)
    wr(b, o + 24, bl)
    wr(b, o + 28, a)
    return i + 1
end

-- VISE stops a callback that works too long, so at most two shapes are made in one frame; the
-- others are drawn the slow way until their turn comes.
local make = { frame = -1, n = 0 }
local function may_make(): boolean
    if make.frame ~= frame_no then
        make.frame, make.n = frame_no, 0
    end
    make.n += 1
    return make.n <= 2
end

local shapes: { [string]: { [number]: any } } = {}
local shapes_n = 0
-- The kept shape of `name` for this size and place inside a pixel (nil: not made yet), and its key.
local function shape_get(name: string, w: number, h: number, fx: number, fy: number, k: number): (any, number)
    local key = (((w * 64 // 1) * 4096 + h * 64 // 1) * 64 + fx * 64 // 1) * 64 + fy * 64 // 1
    key = key * 2 + k
    local t = shapes[name]
    return if t ~= nil then t[key] else nil, key
end
local function shape_put(name: string, key: number, b: buffer, n: number): any
    if shapes_n >= 400 then
        shapes, shapes_n = {}, 0
    end
    local e = { b = b, n = n }
    local t = shapes[name]
    if t == nil then
        t = {}
        shapes[name] = t
    end
    t[key] = e
    shapes_n += 1
    return e
end

local function line(x1: number, y1: number, x2: number, y2: number, c: { number }?, th: number, a: number?)
    if c == nil then
        return
    end
    local alpha = a or c[4] or 1
    if not (alpha > 0) then
        return
    end
    load_.used += 1
    local dx = opening.dx
    vise.ui.draw_line(x1 + dx, y1, x2 + dx, y2, c[1] or 1, c[2] or 1, c[3] or 1, alpha * opening.a, th)
end

-- Uncached width (the "..." search measures many cuts of one text: those are not kept).
-- Cache key of a font: its handle, a negative number for the sized overlay typeface, 0 for the plain one.
local function font_key(f: Font?): number
    local id = fid(f)
    if id ~= nil then
        return id
    end
    if f ~= nil and f.vec ~= nil then
        return -1000000 - f.vec.n
    end
    return if f ~= nil then -(f.px * 4 + f.weight) else 0
end

local function overlay_measure(s: string, f: Font?): (boolean, any, any)
    local id = fid(f)
    if id == nil and f ~= nil and f.vec ~= nil then
        local w = vec_width(f.vec, s)
        if w ~= nil then
            return true, w, f.vec.h
        end
    end
    if id == nil and f ~= nil and vise.ui.measure_text_px ~= nil then
        local ok, w, h = pcall(vise.ui.measure_text_px, s, f.px, f.weight)
        if ok and type(w) == "number" and type(h) == "number" and h > 0 then
            return true, w, h
        end
    end
    return pcall(vise.ui.measure_text, s, id)
end

local function measure_raw(s: string, f: Font?): (number, number)
    local ok, w, h = overlay_measure(s, f)
    if ok and type(w) == "number" and type(h) == "number" and h > 0 then
        return w, h
    end
    mcache.fallback = true
    return #s * 7, 14
end

local function measure(s: string, f: Font?): (number, number)
    local key = font_key(f)
    local t = mcache.w[key]
    if t ~= nil then
        local w = t[s]
        if w ~= nil then
            return w, mcache.h[key] or 14
        end
    end
    local ok, w, h = overlay_measure(s, f)
    if ok and type(w) == "number" and type(h) == "number" and h > 0 then
        if not string.find(s, "\n", 1, true) then
            if mcache.n >= MCACHE_MAX then
                mcache_clear()
                t = nil
            end
            if t == nil then
                t = {}
                mcache.w[key] = t
            end
            t[s] = w
            mcache.h[key] = h
            mcache.n += 1
        end
        return w, h
    end
    mcache.fallback = true
    return #s * 7, 14
end

-- Line height of a font (cached per loaded font).
local function line_height(f: Font?): number
    local id = fid(f)
    if id ~= nil then
        local h = fonts.line_h[id]
        if h ~= nil then
            return h
        end
    end
    local _, h = measure("Ag", f)
    if id ~= nil then
        fonts.line_h[id] = h
    end
    return h
end

-- VISE stops a callback for good that takes too many steps in one frame, so letters are worked out in a HUD
-- callback of their own (leonida_menu.luau), a few a frame: first the ones a text is waiting for, then the
-- common ones of a newly picked font.
local VEC_STEPS = 9000 -- rough steps a frame for working out letters
function UI.letters_step()
    local left = VEC_STEPS
    while left > 0 do
        local set, ch
        local w = table.remove(vecf.want)
        if w ~= nil then
            set, ch = w[1], w[2]
        else
            local q = vecf.queue[1]
            if q == nil then
                return
            end
            set, ch = q.set, q.ch
            q.ch += 1
            if q.ch > 126 then
                table.remove(vecf.queue, 1)
            end
        end
        left -= 20
        if not set.made[ch] and set.m.g[ch] ~= nil then
            set.made[ch] = vec_make(set, ch)
            left -= 300 + set.cap * set.cap * 5
        end
    end
end

local function vec_text(set: any, x: number, cy: number, s: string, c: { number }, alpha: number): boolean
    if vec_width(set, s) == nil then
        return false -- a letter this font lacks: the whole text in the overlay's typeface
    end
    -- what this text costs, and whether there is room for it
    local cost, waiting = 0, false
    for _, ch in ipairs(codes(s)) do
        local m = set.made[ch]
        if m == nil and ch ~= 32 then
            set.made[ch] = false -- asked for; there in a frame or two
            table.insert(vecf.want, { set, ch })
            waiting = true
        elseif m then
            cost += m.n
        elseif ch ~= 32 then
            waiting = true
        end
    end
    if waiting then
        return false -- the overlay's typeface until every letter is there
    end
    local small = fonts.small ~= nil and set.cap <= fonts.small.vec_cap
    if small then
        load_.small += cost
    else
        load_.body += cost
    end
    local big = set.cap > 20 * (fonts.key.s or 1)
    if (load_.lean >= 1 and small) or (load_.lean >= 2 and not big) or load_.used + cost > 8000 then
        return false
    end
    load_.used += cost
    local floor, i16, u16, draw = math.floor, buffer.readi16, buffer.readu16, draw_rect
    local r, g, b = c[1] or 1, c[2] or 1, c[3] or 1
    local by = floor(cy + set.cap / 2 + 0.5)
    local pen = x
    for _, ch in ipairs(codes(s)) do
        if ch ~= 32 then
            local m = set.made[ch]
            if m then
                local bx, mb = floor(pen + 0.5), m.b
                for o = 0, m.n * 8 - 8, 8 do
                    draw(bx + i16(mb, o) / 16, by + i16(mb, o + 2) / 16, u16(mb, o + 4) / 16, u16(mb, o + 6) / 16, r, g, b, alpha, 0)
                end
            end
        end
        pen += set.adv[ch]
    end
    return true
end

-- Draws `s` with its left edge at x and its cap-height centre at cy.
-- A bright colour of the colour wheel, h = turns.
local function hue(h: number): (number, number, number)
    h = h % 1 * 6
    local function ch(o: number): number
        return 0.2 + 0.8 * math.clamp(math.abs((h + o) % 6 - 3) - 1, 0, 1)
    end
    return ch(0), ch(4), ch(2)
end

local text: (x: number, cy: number, s: string, c: { number }?, f: Font?, a: number?) -> ()
local letter = { 1, 1, 1, 1 }
text = function(x: number, cy: number, s: string, c: { number }?, f: Font?, a: number?)
    if c == nil then
        return
    end
    local alpha = a or c[4] or 1
    if not (alpha > 0) or #s == 0 then
        return
    end
    local wave = (c :: any).wave
    if wave ~= nil then -- "Rainbow wave": every letter by its place on the screen
        local long = 260 * (fonts.key.s or 1)
        for ch in string.gmatch(s, "[%z\1-\127\194-\244][\128-\191]*") do
            if ch ~= " " then
                letter[1], letter[2], letter[3] = hue(x / long - wave)
                text(x, cy, ch, letter, f, alpha)
            end
            x += measure(ch, f)
        end
        return
    end
    if f ~= nil and f.vec ~= nil and fid(f) == nil and vec_text(f.vec, x, cy, s, c, alpha) then
        return
    end
    x += opening.dx
    alpha *= opening.a
    if f ~= nil and fid(f) == nil and vise.ui.draw_text_px ~= nil then
        local ok, drawn = pcall(vise.ui.draw_text_px, x, cy - line_height(f) * 0.5, s, f.px, c[1] or 1, c[2] or 1, c[3] or 1, alpha, f.weight, 0)
        if ok and drawn == true then
            return
        end
    end
    pcall(vise.ui.draw_text, x, cy - line_height(f) * capmid(f), s, c[1] or 1, c[2] or 1, c[3] or 1, alpha, fid(f))
end

-- Cuts `s` with "..." so it fits in `max_w` pixels (cached per font, width and text).
local function fit(s: string, max_w: number, f: Font?): string
    local key = font_key(f)
    local q = math.floor(max_w * 2 + 0.5)
    if q ~= q then
        q = -1 -- NaN width (never a table key)
    end
    local byid = mcache.fit[key]
    if byid == nil then
        byid = {}
        mcache.fit[key] = byid
    end
    local byw = byid[q]
    if byw == nil then
        byw = {}
        byid[q] = byw
    end
    local hit = byw[s]
    if hit ~= nil then
        return hit
    end
    mcache.fallback = false
    local w = measure(s, f)
    local out = s
    if w > max_w then
        local ends = { 0 }
        for pos in string.gmatch(s, "[^\128-\191][\128-\191]*()") do
            table.insert(ends, pos - 1)
        end
        local lo, hi = 1, #ends
        while lo < hi do
            local mid = (lo + hi + 1) // 2
            if measure_raw(string.sub(s, 1, ends[mid]) .. "...", f) <= max_w then
                lo = mid
            else
                hi = mid - 1
            end
        end
        out = if measure_raw("...", f) <= max_w then string.sub(s, 1, ends[lo]) .. "..." else ""
    end
    if not mcache.fallback and mcache.n < MCACHE_MAX then
        byw[s] = out
        mcache.n += 1
    end
    return out
end

-- Pictures: a missing file is tried 120 frames in a row, then only every 600 frames.
local images: { [string]: { fails: number, retry: number, ok: boolean } } = {}

-- The pictures as rectangles (leonida/pictures_vec.luau), for overlays that draw no picture files.
local vec_ok, vec_mod = pcall(require, "leonida/pictures_vec")
local VEC: any = if vec_ok and type(vec_mod) == "table" then vec_mod else {}

-- "1,2,3" (0..255 each) -> a byte buffer. A table of numbers takes 16 times the memory, and VISE
-- gives all scripts together 16 MB.
local function to_bytes(d: string): (buffer, number)
    local n = 1
    for _ in string.gmatch(d, ",") do
        n += 1
    end
    local b = buffer.create(n)
    local i = 0
    for v in string.gmatch(d, "%d+") do
        buffer.writeu8(b, i, tonumber(v) or 0)
        i += 1
    end
    return b, n
end

-- Unpacking pictures is the dearest work of a frame, and a drawing callback over 120000 steps is stopped for
-- good: only so much text a frame, the other pictures come in the next frames.
local unpack_frame, unpack_left = -1, 0
local function may_unpack(d: string): boolean
    if unpack_frame ~= frame_no then
        unpack_frame, unpack_left = frame_no, 14000
    elseif #d > unpack_left then
        return false
    end
    unpack_left -= #d
    return true
end

local function vec_draw(name: string, x: number, y: number, w: number, h: number, c: { number }, alpha: number, mirror: boolean?): boolean
    local v = VEC[name]
    if v == nil then
        return false
    end
    if v.list == nil then
        if not may_unpack(v.d) then
            return true
        end
        v.list, v.n = to_bytes(v.d)
        v.d = nil
    end
    local floor = math.floor
    local bx, by = floor(x), floor(y)
    local fx, fy = x - bx, y - by
    local e, key = shape_get(name, w, h, fx, fy, if mirror then 1 else 0)
    if e == nil and not may_make() then
        local l, kx, ky = v.list, w / v.w, h / v.h
        local u8 = buffer.readu8
        local sun = name == "sunset.png"
        local cr, cg, cb = c[1] or 1, c[2] or 1, c[3] or 1
        local draw = draw_rect
        load_.used += v.n // 5
        -- edges are rounded to whole pixels, so neighbours neither overlap nor leave a gap
        local floor = math.floor
        for i = 0, v.n - 5, 5 do
            local gx, gy, gw, gh = u8(l, i), u8(l, i + 1), u8(l, i + 2), u8(l, i + 3)
            local x0, y0 = floor(x + gx * kx + 0.5), floor(y + gy * ky + 0.5)
            local x1, y1 = floor(x + (gx + gw) * kx + 0.5), floor(y + (gy + gh) * ky + 0.5)
            if mirror then
                x0, x1 = floor(2 * x + w - x1 + 0.5), floor(2 * x + w - x0 + 0.5)
            end
            if x1 > x0 and y1 > y0 then
                if sun then
                    local k = (gy + gh / 2) / v.h
                    cr, cg, cb = 1, 0.89 - 0.56 * k, 0.35 + 0.2 * k
                end
                draw(x0, y0, x1 - x0, y1 - y0, cr, cg, cb, alpha * u8(l, i + 4) / v.levels, 0)
            end
        end
        return true
    end
    if e == nil then
        local l, kx, ky = v.list, w / v.w, h / v.h
        local u8 = buffer.readu8
        local sun = name == "sunset.png"
        local cr, cg, cb = 1, 1, 1
        local out, n = buffer.create(v.n // 5 * 32 + 32), 0
        -- edges are rounded to whole pixels, so neighbours neither overlap nor leave a gap
        for i = 0, v.n - 5, 5 do
            local gx, gy, gw, gh = u8(l, i), u8(l, i + 1), u8(l, i + 2), u8(l, i + 3)
            local x0, y0 = floor(fx + gx * kx + 0.5), floor(fy + gy * ky + 0.5)
            local x1, y1 = floor(fx + (gx + gw) * kx + 0.5), floor(fy + (gy + gh) * ky + 0.5)
            if mirror then
                x0, x1 = floor(2 * fx + w - x1 + 0.5), floor(2 * fx + w - x0 + 0.5)
            end
            if x1 > x0 and y1 > y0 then
                if sun then
                    local k = (gy + gh / 2) / v.h
                    cr, cg, cb = 1, 0.89 - 0.56 * k, 0.35 + 0.2 * k
                end
                n = put(out, n, x0, y0, x1 - x0, y1 - y0, cr, cg, cb, u8(l, i + 4) / v.levels)
            end
        end
        e = shape_put(name, key, out, n)
    end
    if name == "sunset.png" then
        replay(e.b, e.n, bx, by, alpha)
        return true
    end
    load_.used += e.n
    local eb, f32, draw = e.b, buffer.readf32, draw_rect
    local r1, g1, b1 = c[1] or 1, c[2] or 1, c[3] or 1
    local wave = (c :: any).wave
    if wave ~= nil then -- "Rainbow wave" through the picture: one colour every 1/24 of its width
        local cols = {}
        for i = 0, 24 do
            cols[i] = { hue(i / 24 * 0.8 - wave) }
        end
        for o = 0, e.n * 32 - 32, 32 do
            local px = f32(eb, o)
            local q = cols[math.clamp(px / w * 24 // 1, 0, 24)]
            draw(bx + px, by + f32(eb, o + 4), f32(eb, o + 8), f32(eb, o + 12), q[1], q[2], q[3], alpha * f32(eb, o + 28), 0)
        end
        return true
    end
    for o = 0, e.n * 32 - 32, 32 do
        draw(bx + f32(eb, o), by + f32(eb, o + 4), f32(eb, o + 8), f32(eb, o + 12), r1, g1, b1, alpha * f32(eb, o + 28), 0)
    end
    return true
end

-- Colour emoji (leonida/emoji_vec.luau) for the row pictures of the new looks.
local emo_ok, emo_mod = pcall(require, "leonida/emoji_vec")
local EMO: any = if emo_ok and type(emo_mod) == "table" then emo_mod else {}
local auto_ok, auto_mod = pcall(require, "leonida/icons_auto")
local ALIAS: any = if auto_ok and type(auto_mod) == "table" and type(auto_mod.ALIAS) == "table" then auto_mod.ALIAS else {}

local function emoji_draw(name: string, x: number, y: number, size: number, alpha: number): boolean
    local v = EMO[name]
    if type(v) ~= "table" then
        return false
    end
    if v.list == nil then
        if not may_unpack(v.d) then
            return true
        end
        local pal = {}
        for hex in string.gmatch(v.pal, "%x%x%x%x%x%x") do
            local n = tonumber(hex, 16) or 0
            table.insert(pal, { n // 65536 / 255, n // 256 % 256 / 255, n % 256 / 255 })
        end
        v.colors = pal
        v.list, v.n = to_bytes(v.d)
        v.d = nil
    end
    local floor = math.floor
    local bx, by = floor(x), floor(y)
    local fx, fy = x - bx, y - by
    local e, key = shape_get(name, size, size, fx, fy, 0)
    if e == nil and not may_make() then
        local u8 = buffer.readu8
        local l, pal, k = v.list, v.colors, size / EMO.N
        local draw, floor = draw_rect, math.floor
        load_.used += v.n // 6
        for i = 0, v.n - 6, 6 do
            local gx, gy = u8(l, i), u8(l, i + 1)
            local x0, y0 = floor(x + gx * k + 0.5), floor(y + gy * k + 0.5)
            local x1, y1 = floor(x + (gx + u8(l, i + 2)) * k + 0.5), floor(y + (gy + u8(l, i + 3)) * k + 0.5)
            if x1 > x0 and y1 > y0 then
                local c = pal[u8(l, i + 4)]
                draw(x0, y0, x1 - x0, y1 - y0, c[1], c[2], c[3], alpha * u8(l, i + 5) / 4, 0)
            end
        end
        return true
    end
    if e == nil then
        local u8 = buffer.readu8
        local l, pal, k = v.list, v.colors, size / EMO.N
        local out, n = buffer.create(v.n // 6 * 32 + 32), 0
        for i = 0, v.n - 6, 6 do
            local gx, gy = u8(l, i), u8(l, i + 1)
            local x0, y0 = floor(fx + gx * k + 0.5), floor(fy + gy * k + 0.5)
            local x1, y1 = floor(fx + (gx + u8(l, i + 2)) * k + 0.5), floor(fy + (gy + u8(l, i + 3)) * k + 0.5)
            if x1 > x0 and y1 > y0 then
                local c = pal[u8(l, i + 4)]
                n = put(out, n, x0, y0, x1 - x0, y1 - y0, c[1], c[2], c[3], u8(l, i + 5) / 4)
            end
        end
        e = shape_put(name, key, out, n)
    end
    replay(e.b, e.n, bx, by, alpha)
    return true
end

local function image(name: string, x: number, y: number, w: number, h: number, c: { number }?, a: number?): boolean
    if c == nil then
        return true
    end
    local alpha = a or c[4] or 1
    if not (w > 0 and h > 0) then
        return true
    end
    local st = images[name]
    if st == nil then
        st = { fails = 0, retry = 0, ok = false }
        images[name] = st
    end
    if alpha <= 0 then
        return true
    end
    if not st.ok and st.retry > frame_no then
        return vec_draw(name, x, y, w, h, c, alpha)
    end
    local ok, drawn = pcall(vise.ui.draw_image, UI.ART_DIR .. name, x + opening.dx, y, w, h, c[1], c[2], c[3], alpha * opening.a)
    if ok and drawn == true then
        if not st.ok then
            UI.last_slow = "first draw of " .. name -- the overlay decoded it in this frame
        end
        st.ok = true
        st.fails = 0
        return true
    end
    st.fails += 1
    if not st.ok and st.fails >= 120 then
        st.fails = 0
        st.retry = frame_no + 600
    end
    return vec_draw(name, x, y, w, h, c, alpha)
end

-- Background preload: every picture the menu draws (art, then the row icons, most used first),
-- one every other frame from PRELOAD_ART_AT on, drawn 1x1 px off screen fully transparent so
-- VISE decodes and uploads it then. Fonts load from PRELOAD_FONTS_AT on (or at once when the menu
-- or a toast needs them earlier). A picture that is not installed is left to image()'s retries.
local PRELOAD_FONTS_AT = 30 -- frames after the script started
local PRELOAD_ART_AT = 90
local preload = { list = nil :: { string }?, i = 0, done = false }

local function preload_step()
    local list = preload.list
    if list == nil then
        local l = {
            "grad_h.png",
            "grad_hr.png",
            "palms_vice.png",
            "heart_2x.png",
            "grad_v.png",
        }
        if type(ICONS.PRELOAD) == "table" then
            for _, n in ipairs(ICONS.PRELOAD) do
                if type(n) == "string" then
                    table.insert(l, ICON_DIR .. n .. ".png")
                end
            end
        end
        preload.list = l
        list = l
    end
    local all = list :: { string }
    while preload.i < #all do
        preload.i += 1
        local name = all[preload.i]
        local st = images[name]
        if st == nil then
            st = { fails = 0, retry = 0, ok = false }
            images[name] = st
        end
        if not st.ok and st.retry <= frame_no then
            local ok, drawn = pcall(vise.ui.draw_image, UI.ART_DIR .. name, -16, -16, 1, 1, 1, 1, 1, 0)
            if ok and drawn == true then
                st.ok = true
                st.fails = 0
            else
                st.fails += 1 -- not installed (or not drawable yet): image() retries and backs off
            end
            return -- one decode per call
        end
    end
    preload.done = true
end

local function lerp(a: number, b: number, t: number): number
    return a + (b - a) * t
end

-- A two-colour gradient (start S, end E; dir 1 left-right, 2 top-bottom) with rounded
-- top (rt) and / or bottom (rb) corners. Two draws with the alpha ramp picture; plain
-- strips when the picture is missing.
local function grad(x: number, y: number, w: number, h: number, S0: { number }?, E0: { number }?, dir: number, rt: number, rb: number)
    if not (w > 0 and h > 0) or (S0 == nil and E0 == nil) then
        return
    end
    local S: { number } = (S0 or E0) :: { number }
    local E: { number } = (E0 or S0) :: { number }
    rt = math.min(rt, h / 2, w / 2)
    rb = math.min(rb, h / 2, w / 2)
    local sa, ea = S[4] or 1, E[4] or 1
    -- base: the end colour
    if rt > 0 then
        rect(x, y, w, 2 * rt, E, ea, rt)
    end
    if rb > 0 then
        rect(x, y + h - 2 * rb, w, 2 * rb, E, ea, rb)
    end
    rect(x, y + rt, w, h - rt - rb, E, ea, 0)
    if sa <= 0 or (S[1] == E[1] and S[2] == E[2] and S[3] == E[3] and sa == ea) then
        return
    end
    local body_h = h - rt - rb
    if dir == 2 then
        if image("grad_v.png", x, y + rt, w, body_h, S, sa) then
            if rt > 0 then
                rect(x + rt, y, w - 2 * rt, rt, S, sa, 0)
                rect(x, y, 2 * rt, 2 * rt, S, sa, rt)
                rect(x + w - 2 * rt, y, 2 * rt, 2 * rt, S, sa, rt)
            end
            return
        end
        local n = 16
        for i = 0, n - 1 do
            local t = (i + 0.5) / n
            local c = { lerp(S[1], E[1], t), lerp(S[2], E[2], t), lerp(S[3], E[3], t) }
            rect(x, y + rt + body_h * i / n, w, body_h / n + 0.5, c, lerp(sa, ea, t), 0)
        end
        return
    end
    if image("grad_h.png", x, y + rt, w, body_h, S, sa) then
        if rt > 0 then
            image("grad_h.png", x + rt, y, w - rt, rt, S, sa)
            rect(x, y, 2 * rt, 2 * rt, S, sa, rt)
        end
        if rb > 0 then
            image("grad_h.png", x + rb, y + h - rb, w - rb, rb, S, sa)
            rect(x, y + h - 2 * rb, 2 * rb, 2 * rb, S, sa, rb)
        end
        return
    end
    if rt > 0 then
        rect(x, y, 2 * rt, 2 * rt, S, sa, rt)
    end
    if rb > 0 then
        rect(x, y + h - 2 * rb, 2 * rb, 2 * rb, S, sa, rb)
    end
    local n = 24
    for i = 0, n - 1 do
        local t = (i + 0.5) / n
        local c = { lerp(S[1], E[1], t), lerp(S[2], E[2], t), lerp(S[3], E[3], t) }
        local ca = lerp(sa, ea, t)
        local sx0 = x + w * i / n
        local sx1 = x + w * (i + 1) / n
        rect(sx0, y + rt, sx1 - sx0 + 0.5, body_h, c, ca, 0)
        if rt > 0 then
            local bx0, bx1 = math.max(sx0, x + rt), math.min(sx1, x + w - rt)
            rect(bx0, y, bx1 - bx0 + 0.5, rt, c, ca, 0)
        end
        if rb > 0 then
            local bx0, bx1 = math.max(sx0, x + rb), math.min(sx1, x + w - rb)
            rect(bx0, y + h - rb, bx1 - bx0 + 0.5, rb, c, ca, 0)
        end
    end
end

local function gdir(key: string): number
    return UI.grad_dir[key] or 1
end

-- A horizontal line that fades out towards one end (`fade_right`: alpha 0 at x2).
local function fade_line(x1: number, x2: number, cy: number, th: number, c: { number }?, fade_right: boolean)
    if c == nil then
        return
    end
    local a = c[4] or 1
    if x2 - x1 < 1 or a <= 0 then
        return
    end
    if image(if fade_right then "grad_h.png" else "grad_hr.png", x1, cy - th / 2, x2 - x1, th, c, a) then
        return
    end
    local n = 6
    for i = 0, n - 1 do
        local t = (i + 0.5) / n
        local f = if fade_right then 1 - t else t
        line(x1 + (x2 - x1) * i / n, cy, x1 + (x2 - x1) * (i + 1) / n, cy, c, th, a * f)
    end
end

-- Chevrons and tick drawn with lines (the font may lack the glyphs).
local function chevron(cx: number, cy: number, w: number, h: number, right: boolean, c: { number }?, th: number)
    local tipx = if right then cx + w / 2 else cx - w / 2
    local backx = if right then cx - w / 2 else cx + w / 2
    line(backx, cy - h / 2, tipx, cy, c, th)
    line(tipx, cy, backx, cy + h / 2, c, th)
end

local function tick(cx: number, cy: number, sz: number, c: { number }?, th: number)
    line(cx - sz * 0.5, cy, cx - sz * 0.15, cy + sz * 0.35, c, th)
    line(cx - sz * 0.15, cy + sz * 0.35, cx + sz * 0.5, cy - sz * 0.4, c, th)
end

-- Heart from spans (fallback for heart_2x.png): rows of [x0, x1] in a 0..1 box.
local HEART: { { number } } = {}
do
    local n = 14
    for j = 0, n - 1 do
        -- (x^2 + y^2 - 1)^3 - x^2 y^3 <= 0, x in -1.2..1.2, y from 1.25 (top) to -1.1
        local yy = 1.25 - (j + 0.5) / n * 2.35
        local spans = {}
        local inside = false
        local start = 0
        local steps = 48
        for i = 0, steps do
            local xx = -1.2 + i / steps * 2.4
            local q = xx * xx + yy * yy - 1
            local isin = q * q * q - xx * xx * yy * yy * yy <= 0
            if isin and not inside then
                inside = true
                start = i / steps
            elseif not isin and inside then
                inside = false
                table.insert(spans, { start, i / steps })
            end
        end
        if inside then
            table.insert(spans, { start, 1 })
        end
        for _, sp in ipairs(spans) do
            table.insert(HEART, { j / n, (j + 1) / n, sp[1], sp[2] })
        end
    end
end

local crown_draw: any = nil -- set below: the Purp Drank look has crowns instead of hearts
local leaf_draw: any = nil -- set below: Weed Mode has leaves
-- cy: the height its middle sits at; colour: nil = the theme's.
local function heart(x: number, cy: number, w: number, h: number, colour: { number }?)
    if UI.weed and leaf_draw ~= nil then
        leaf_draw(x, cy, w, h, colour)
        return
    end
    if (UI.purp or UI.hood) and crown_draw ~= nil then
        crown_draw(x - w * 0.1, cy - h * 0.42, w * 1.2, h * 0.84, colour)
        return
    end
    -- the heart fills rows 4 to 21 of the picture's 23
    if image("heart_2x.png", x, cy - h * 12.5 / 23, w, h, colour or T.heart) then
        return
    end
    local y = cy - h / 2
    local c = colour or T.heart_shape
    for _, r in ipairs(HEART) do
        rect(x + r[3] * w, y + r[1] * h, (r[4] - r[3]) * w, (r[2] - r[1]) * h + 0.5, c, nil, 0)
    end
end

local function wrap_lines(s: string, max_w: number, f: Font?, max_lines: number): { string }
    local lines = {}
    local cur = ""
    for word in string.gmatch(s, "%S+") do
        local cand = if #cur == 0 then word else cur .. " " .. word
        if measure(cand, f) <= max_w or #cur == 0 then
            cur = cand
        else
            table.insert(lines, cur)
            cur = word
            if #lines >= max_lines then
                break
            end
        end
    end
    if #cur > 0 and #lines < max_lines then
        table.insert(lines, cur)
    elseif #lines == max_lines and max_lines > 0 then
        lines[max_lines] = fit(lines[max_lines] .. "...", max_w, f)
    end
    return lines
end

----------------------------------------------------------------------------- parts

----------------------------------------------------------------------------- Christmas look

local LIGHTS = { rgb(255, 70, 70), rgb(255, 210, 70), rgb(80, 220, 110), rgb(90, 170, 255), rgb(255, 120, 220) }
local FIR, FIR_DARK, TRUNK, SNOW = rgb(24, 104, 58), rgb(14, 72, 42), rgb(82, 48, 28), rgb(240, 246, 255)

-- The colour of light i at time t: it rests on one colour, then fades to the next (2 s each).
local mixed = { 1, 1, 1 }
local function changing(i: number, t: number): { number }
    local p = i + t / 2
    local n = math.floor(p)
    local k = math.clamp((p - n) * 2 - 1, 0, 1)
    k = k * k * (3 - 2 * k)
    local a, b = LIGHTS[n % #LIGHTS + 1], LIGHTS[(n + 1) % #LIGHTS + 1]
    for o = 1, 3 do
        mixed[o] = a[o] + (b[o] - a[o]) * k
    end
    return mixed
end

-- A light that glows on and off; i picks its colour (unless c is given) and its place in the blinking.
local function bulb(x: number, y: number, s: number, i: number, t: number, colour: { number }?)
    local c = colour or LIGHTS[i % #LIGHTS + 1]
    local a = 0.55 + 0.45 * math.sin(t * 3.2 + i * 1.7)
    local g, d = 7 * s, 3.4 * s
    if colour ~= nil then
        -- a tree light: on, then off, each with a rhythm of its own (all on when animations are off)
        local on = 1
        if t > 0 then
            local q = (t / (1.1 + 0.9 * ((i * 0.6180339) % 1)) + (i * 0.7548777) % 1) % 1
            on = math.clamp(math.min(q, 0.62 - q) * 12, 0, 1)
        end
        g, d = 8.5 * s, 3.8 * s
        rect(x - g / 2, y - g / 2, g, g, c, 0.42 * on, g / 2)
        rect(x - d / 2, y - d / 2, d, d, c, 0.16 + 0.84 * on, d / 2)
        return
    end
    rect(x - g / 2, y - g / 2, g, g, c, 0.32 * a, g / 2)
    rect(x - d / 2, y - d / 2, d, d, c, 0.55 + 0.45 * a, d / 2)
end

-- A fir tree of three tiers with snow on each tier; cx = middle, base = ground, h = height.
local TIERS = { { 0.44, 0.90, 0.33 }, { 0.22, 0.64, 0.25 }, { 0.0, 0.38, 0.17 } }
local function fir_tier(cx: number, base: number, h: number, s: number, i: number): (buffer, number)
    local tier = TIERS[i]
    local step = math.max(1, math.floor(1.5 * s))
    local y0, y1, hw = base - h + h * tier[1], base - h + h * tier[2], h * tier[3]
    local b, n = buffer.create((math.ceil((y1 - y0) / step) + 2) * 128 + 32), 0
    if i == 1 then
        n = put(b, n, cx - h * 0.04, base - h * 0.12, h * 0.08, h * 0.12, TRUNK[1], TRUNK[2], TRUNK[3], 1)
    end
    local up = TIERS[i + 1] -- the tier in front of this one's tip
    local uy0 = if up ~= nil then base - h + h * up[1] else 0
    local uy1 = if up ~= nil then base - h + h * up[2] else 0
    -- the tip's snow (0.96 over the green) mixed beforehand: one rectangle a side instead of two
    local function tip(c: { number }, o: number): number
        return SNOW[o] * 0.96 + c[o] * 0.04
    end
    local y = math.floor(y0)
    while y < y1 do
        local k = (y - y0) / (y1 - y0)
        local half = math.max(0.5, hw * k)
        local hidden = up ~= nil and y + step < uy1 and h * up[3] * (y - uy0) / (uy1 - uy0) >= half + 1
        if hidden then
            -- wholly behind the tier above: not drawn
        elseif k < 0.3 then
            n = put(b, n, cx - half, y, half, step, tip(FIR, 1), tip(FIR, 2), tip(FIR, 3), 1)
            n = put(b, n, cx, y, half, step, tip(FIR_DARK, 1), tip(FIR_DARK, 2), tip(FIR_DARK, 3), 1)
        else
            n = put(b, n, cx - half, y, half, step, FIR[1], FIR[2], FIR[3], 1)
            n = put(b, n, cx, y, half, step, FIR_DARK[1], FIR_DARK[2], FIR_DARK[3], 1)
            -- snow on both slopes
            n = put(b, n, cx - half, y, math.max(1, half * 0.24), step, SNOW[1], SNOW[2], SNOW[3], 0.92)
            n = put(b, n, cx + half * 0.88, y, math.max(1, half * 0.12), step, SNOW[1], SNOW[2], SNOW[3], 0.75)
        end
        y += step
    end
    return b, n
end
-- The lights of one tier (0..3 across, hanging a little lower in the middle).
local function fir_lights(cx: number, base: number, h: number, s: number, t: number, seed: number, i: number)
    local tier = TIERS[i]
    local y1, hw = base - h + h * tier[2], h * tier[3]
    for b = 0, 3 do
        local u = (b + 0.5) / 4 * 2 - 1
        local n = seed + i * 4 + b
        bulb(cx + u * hw * 0.72, y1 - h * 0.075 + (1 - u * u) * h * 0.03, s, n, t, changing(n, t))
    end
end
local function fir_star(cx: number, base: number, h: number)
    local d = math.max(3, h * 0.075)
    rect(cx - d, base - h - d, d * 2, d * 2, LIGHTS[2], 0.28, d)
    rect(cx - d / 2, base - h - d / 2, d, d, LIGHTS[2], 1, d / 2)
end

-- `full`: the height the flakes fall through; a shorter box shows only its part of it, so the snow goes on
-- falling evenly when a page with more or fewer rows opens.
-- Falling snow inside a box. Each flake's path comes from its number, so nothing is stored.
-- What the backgrounds answer to: moving up / down, sliding, switching. vy / vx = a push that dies away,
-- oy / ox = how far everything was pushed so far, heat = 0..1 how busy the menu is, bursts = sparks to draw.
local react = { t = 0, vy = 0, vx = 0, oy = 0, ox = 0, heat = 0, bursts = {} :: { any }, page = "", pos = 0, label = "", frac = nil :: number?, state = "" }
local function react_step(view: any)
    if not (UI.xmas or UI.purp or UI.hood or UI.weed) or UI.layout.animations == false then
        react.heat, react.vx, react.vy = 0, 0, 0
        table.clear(react.bursts)
        return
    end
    local now = clock_now()
    local dt = math.clamp(now - react.t, 0, 0.05)
    react.t = now
    local keep = math.exp(-3.2 * dt)
    react.vy *= keep
    react.vx *= keep
    react.heat *= math.exp(-1.6 * dt)
    react.oy += react.vy * dt
    react.ox += react.vx * dt
    for i = #react.bursts, 1, -1 do
        if now - react.bursts[i].t > 0.8 then
            table.remove(react.bursts, i)
        end
    end
    local sel, at = nil, 0
    for i, q in ipairs(view.rows or {}) do
        if q.selected then
            sel, at = q, i
        end
    end
    if view.open ~= true or sel == nil then
        react.page = ""
        return
    end
    local page, pos = tostring(view.page_title), tonumber(view.pos) or 0
    local label, state = tostring(sel.label), tostring(sel.on) .. tostring(sel.list_i) .. (if sel.frac == nil then tostring(sel.value) else "")
    local function burst(kind: string, dir: number, u: number)
        if #react.bursts >= 5 then
            table.remove(react.bursts, 1)
        end
        table.insert(react.bursts, { t = now, kind = kind, dir = dir, u = u, row = at })
    end
    if page == react.page then
        if pos ~= react.pos then
            local dir = if pos > react.pos then 1 else -1
            if math.abs(pos - react.pos) > 5 then
                dir = -dir -- from the last row to the first, or back
            end
            react.vy = math.clamp(react.vy + dir * 0.55, -1.8, 1.8)
            react.heat = math.min(1, react.heat + 0.30)
            burst("move", dir, 0.5)
        elseif label == react.label then
            if sel.frac ~= nil and react.frac ~= nil and sel.frac ~= react.frac then
                local dir = if sel.frac > react.frac then 1 else -1
                react.vx = math.clamp(react.vx + dir * 0.35, -1.8, 1.8)
                react.heat = math.min(1, react.heat + 0.22)
                burst("slide", dir, sel.frac)
            elseif state ~= react.state and sel.kind ~= "info" then
                react.heat = 1
                burst("press", 1, 1)
            end
        end
    elseif react.page ~= "" then -- another page: a push from the side
        table.clear(react.bursts)
        react.vx = math.clamp(react.vx + 0.8, -1.8, 1.8)
        react.heat = math.min(1, react.heat + 0.4)
    end
    react.page, react.pos, react.label, react.frac, react.state = page, pos, label, sel.frac, state
end

local function snowfall(x: number, y: number, w: number, h: number, s: number, count: number, alpha: number, t: number, full: number?)
    local fh = full or h
    for i = 1, count do
        local a, b = (i * 0.6180339) % 1, (i * 0.7548777) % 1
        local d = (1.6 + 2.2 * ((i * 0.5698403) % 1)) * s
        local near = 0.35 + 0.65 * ((i * 0.5698403) % 1) -- big flakes are pushed more
        local fy = (b + t * (0.05 + 0.06 * a) * 90 * s / fh - react.oy * near * 180 * s / fh) % 1
        local fx = (a + math.sin(t * 0.7 + i) * 0.012 + react.ox * near * 0.5) % 1
        local dy = fy * (fh - d)
        if dy + d <= h then
            rect(x + fx * (w - d), y + dy, d, d, SNOW, math.min(1, alpha * (1 + 1.6 * react.heat)), d / 2)
        end
    end
end

local function xmas_time(): number
    return if UI.layout.animations ~= false then clock_now() else 0
end

-- place across the header, height, first light
local FIRS = { { 0.165, 0.50, 3 }, { 0.835, 0.52, 11 }, { 0.065, 0.80, 0 }, { 0.935, 0.82, 7 } }
local scene: any = { key = "" }

local function xmas_header(x: number, y: number, w: number, h: number, s: number)
    local t = xmas_time()
    local base = y + h - 5 * s
    -- small trees at the back, tall ones at the edges; the middle stays free for the title
    local key = string.format("%.3f|%.3f|%.3f|%.3f|%.3f", x, y, w, h, s)
    if scene.key ~= key then
        make.frame, make.n = frame_no, 2 -- no icon is made in the same frame
        local parts = {}
        for n, tr in ipairs(FIRS) do
            for i = 1, 3 do -- each tier apart: the lights of a tier hang behind the tier above it
                local b, c = fir_tier(x + w * tr[1], base, h * tr[2], s, i)
                parts[(n - 1) * 3 + i] = { b, c }
            end
        end
        -- snow on the ground
        local count = 40
        local b, n = buffer.create(count * 32), 0
        for i = 0, count - 1 do
            local x0, x1 = math.floor(x + w * i / count + 0.5), math.floor(x + w * (i + 1) / count + 0.5)
            local gh = (6 + 2.5 * math.sin(i * 0.55) + 1.5 * math.sin(i * 0.23 + 2)) * s
            n = put(b, n, x0, y + h - gh, x1 - x0, gh, SNOW[1], SNOW[2], SNOW[3], 1)
        end
        scene.ground, scene.ground_n = b, n
        scene.parts, scene.key = parts, key
    end
    for n, tr in ipairs(FIRS) do
        local cx, th = x + w * tr[1], h * tr[2]
        for i = 1, 3 do
            local pt = scene.parts[(n - 1) * 3 + i]
            replay(pt[1], pt[2], 0, 0, 1)
            fir_lights(cx, base, th, s, t, tr[3], i)
        end
        fir_star(cx, base, th)
    end
    replay(scene.ground, scene.ground_n, 0, 0, 1)
    -- a string of lights along the top
    for i = 0, 15 do
        local u = i / 16
        local lx = x + (u + 1 / 32) * w
        local sag = math.abs(math.sin(u * math.pi * 4 + 0.39)) * 5 * s
        bulb(lx, y + 4 * s + sag, s, i, t)
    end
    snowfall(x, y, w, h, s, 34, 0.85, t)
end

----------------------------------------------------------------------------- Purp Drank look

local PURP = { -- drink, drink light, glow, cup, ice
    rgb(92, 20, 176), rgb(176, 84, 255), rgb(132, 30, 255), rgb(250, 246, 255), rgb(226, 206, 255),
}
-- Across the cup: from, to (-1..1 of the half width) and how light it is.
local CUP_SHADE = { { -1, -0.78, 0.80 }, { -0.78, -0.25, 1 }, { -0.25, 0.35, 0.95 }, { 0.35, 0.74, 0.82 }, { 0.74, 1, 0.64 } }
-- Place across the header (0..1), height (of the header), first number for the drips.
local CUPS = { { 0.188, 0.50, 3 }, { 0.812, 0.50, 4 }, { 0.078, 0.80, 1 }, { 0.922, 0.80, 2 } }
local CUP_W = 0.68 -- width of the rim for a height of 1
-- Streams running down the outside: place across the cup (-1..1), width, how far down they reach (1 = ground).
local DRIPS = { { -0.80, 0.12, 0.56 }, { -0.38, 0.17, 1 }, { 0.14, 0.12, 0.70 }, { 0.70, 0.16, 1 } }
local ICE = { -0.23, 0.02, 0.22 } -- place across the cup
local WHITE = { 1, 1, 1 }

-- Half the width of the cups at height v (0 top .. 1 bottom), in rim widths: the inner cup's rim, the outer
-- cup's wider rim below it, then the outer cup's body.
local function cup_half(v: number): number
    if v < 0.10 then
        local q = (0.10 - v) / 0.10
        return 0.46 * math.sqrt(math.max(0, 1 - q * q))
    elseif v < 0.27 then
        return 0.46
    elseif v < 0.42 then
        return 0.5 - (v - 0.27) * 0.05
    end
    local half = 0.455 - (v - 0.42) / 0.58 * 0.15
    return if v > 0.97 then half - 0.02 else half
end

-- Two foam cups in one another, filled with purple drink and ice. cx = middle, base = ground, h = height.
local function double_cup(cx: number, base: number, h: number, s: number): (buffer, number)
    local step = math.max(1, math.floor(1.1 * s))
    local w, top = h * CUP_W, math.floor(base - h)
    local rows = math.ceil((base - top) / step)
    local b, n = buffer.create((rows * 9 + 40) * 32), 0
    local foam = PURP[4]
    for i = 0, rows - 1 do
        local y = top + i * step
        local v = (i + 0.5) / rows
        local half = cup_half(v) * w
        -- the edge under each rim is in shade
        local dim = if (v > 0.25 and v < 0.285) or (v > 0.415 and v < 0.45) then 0.70 elseif v > 0.95 then 0.86 else 1
        for _, q in ipairs(CUP_SHADE) do
            local k = q[3] * dim
            n = put(b, n, cx + half * q[1], y, half * (q[2] - q[1]), step, foam[1] * k * (0.9 + 0.1 * k), foam[2] * k * (0.8 + 0.2 * k), foam[3] * math.min(1, k + 0.06), 1)
        end
    end
    return b, n
end

-- An overfilled cup, in the colours of the moment: the drink stands above the rim with ice in it, runs over
-- the edge in streams, drips off the sides and gathers on the ground.
local function cup_drink(cx: number, base: number, h: number, s: number, t: number, seed: number)
    local drink, light, ice = PURP[1], PURP[2], PURP[5]
    local w, top = h * CUP_W, base - h
    local mid = { (drink[1] + light[1]) / 2, (drink[2] + light[2]) / 2, (drink[3] + light[3]) / 2 }
    -- streams down the side: they follow the cup and end in a drop
    for i, dr in ipairs(DRIPS) do
        local reach = if dr[3] >= 1 then 0.99 else dr[3] + 0.05 * math.sin(t * 0.9 + i * 1.7 + seed)
        local dw = math.max(1.6 * s, w * dr[2])
        local x1 = cx
        for q = 0, 5 do
            local v0, v1 = 0.12 + (reach - 0.12) * q / 6, 0.12 + (reach - 0.12) * (q + 1) / 6
            local wide = dw * (1 - 0.09 * q)
            x1 = cx + dr[1] * cup_half((v0 + v1) / 2) * w * 0.93
            rect(x1 - wide / 2, top + v0 * h, wide, (v1 - v0) * h + 0.6, mid, 1, 0)
            rect(x1 - wide / 2, top + v0 * h, wide * 0.28, (v1 - v0) * h + 0.6, light, 0.9, 0)
        end
        if dr[3] < 1 then
            local d = dw * 0.95
            rect(x1 - d / 2, top + reach * h - d * 0.5, d, d * 1.25, mid, 1, d / 2)
        end
        -- a shine that runs down with the drink
        local run = (t * 0.22 + i * 0.37 + seed * 0.21) % 1
        local v = 0.14 + (reach - 0.18) * run * run
        local d = dw * 0.55
        rect(cx + dr[1] * cup_half(v) * w * 0.93 - d / 2, top + v * h, d, d * 1.6, WHITE, 0.55 * math.min(1, (1 - run) * 4), d / 2)
    end
    -- the drink bulges over the whole rim
    local bulge = 0.015 * math.sin(t * 1.3 + seed)
    local y0, y1 = top - (0.055 + bulge) * h, top + 0.20 * h
    local rows = math.max(6, math.ceil((y1 - y0) / math.max(1, 1.1 * s)))
    local step = (y1 - y0) / rows
    for i = 0, rows - 1 do
        local q = (i + 0.5) / rows * 2 - 1
        local dh = 0.485 * w * (1 - math.abs(q) ^ 2.4) ^ 0.5
        rect(cx - dh, y0 + i * step, dh * 2, step + 0.3, if q < -0.35 then mid else drink, 1, 0)
    end
    rect(cx - w * 0.30, y0 + 0.022 * h, w * 0.42, math.max(1, 0.025 * h), light, 0.85, 0.0125 * h)
    -- ice, bobbing
    local d = w * 0.21
    for i, u in ipairs(ICE) do
        local ix = cx + u * w - d / 2
        local iy = top + h * (0.012 + 0.03 * (i % 2)) - d * 0.35 + math.sin(t * 1.5 + i * 2 + seed) * 0.6 * s
        rect(ix, iy, d, d * 0.85, ice, 0.80, 0)
        rect(ix, iy, d, math.max(1, d * 0.2), WHITE, 0.9, 0)
        rect(ix + d * 0.68, iy + d * 0.2, d * 0.32, d * 0.65, light, 0.55, 0)
    end
    -- drops falling off both sides, splashing at the bottom
    for i = 0, 3 do
        local run = (t * 0.55 + i * 0.29 + seed * 0.17) % 1
        local side = if i % 2 == 0 then -1 else 1
        local dx = cx + side * w * (0.50 + 0.05 * (i // 2) + 0.03 * run)
        local z = math.max(1.8 * s, w * 0.055)
        if run < 0.8 then
            local k = run / 0.8
            rect(dx - z / 2, top + h * (0.14 + 0.84 * k * k) - z, z, z * 1.7, light, 1, z / 2)
        else
            local k = (run - 0.8) / 0.2
            local sw = z * (1.5 + 3 * k)
            rect(dx - sw / 2, base - z * (0.4 + 1.2 * math.sin(k * 3.14159)), sw, math.max(1, z * 0.5), light, 1 - k, z / 4)
        end
    end
    -- the pool in front of the cup
    local pool = w * (1.22 + 0.05 * math.sin(t * 0.8 + seed))
    rect(cx - pool / 2, base - 2.6 * s, pool, 5.6 * s, mid, 1, 2.8 * s)
    rect(cx - pool * 0.36, base - 1.9 * s, pool * 0.5, 1.6 * s, light, 0.9, 0.8 * s)
end

-- Soft smoke that drifts slowly inside a box: a few round clouds, each made of rings that add up.
local function smoke(x: number, y: number, w: number, h: number, count: number, alpha: number, t: number, colour: { number }?)
    local g = colour or PURP[3]
    alpha *= 1 + 0.9 * react.heat
    for i = 1, count do
        local a, b, k = (i * 0.6180339) % 1, (i * 0.7548777) % 1, (i * 0.5698403) % 1
        local size = math.min(w, h) * (0.55 + 0.4 * k)
        local px = x + (w - size) * (0.5 + 0.5 * math.sin(t * (0.10 + 0.07 * k) + a * 6.28))
        local py = y + (h - size) * (0.5 + 0.5 * math.sin(t * (0.08 + 0.05 * a) + b * 6.28))
        local puff = alpha * (0.75 + 0.25 * math.sin(t * 0.5 + i))
        for q = 0, 5 do
            local d = size * (1 - q * 0.16)
            rect(math.clamp(px + react.vx * 26 * k, x, x + w - size) + (size - d) / 2, math.clamp(py - react.vy * 26 * k, y, y + h - size) + (size - d) / 2, d, d, g, puff, d / 2)
        end
    end
end

-- Small sparks that rise and fade.
local function sparks(x: number, y: number, w: number, h: number, s: number, count: number, alpha: number, t: number, full: number?)
    local fh = full or h
    for i = 1, count do
        local a, b = (i * 0.6180339) % 1, (i * 0.7548777) % 1
        local near = 0.35 + 0.65 * ((i * 0.5698403) % 1)
        local up = (b + t * (0.05 + 0.07 * a) * 90 * s / fh + react.oy * near * 180 * s / fh) % 1
        local len = (3 + 4 * ((i * 0.5698403) % 1) + 9 * math.min(1, math.abs(react.vy))) * s
        local dy = (1 - up) * (fh - len)
        if dy + len <= h then
            local th = math.max(1, 1.4 * s)
            local sx = x + ((a + math.sin(t * 0.6 + i) * 0.015 + react.ox * near * 0.5) % 1) * (w - th)
            rect(sx, y + dy, th, len, PURP[2], math.min(1, alpha * (1 + react.heat)) * math.sin(up * 3.14159), th / 2)
        end
    end
end

-- A level neon line, brightest in the middle.
local function neon_line(x: number, y: number, w: number, s: number, pulse: number)
    local g, l = PURP[3], PURP[2]
    rect(x, y - 3 * s, w, 6 * s, g, 0.16 * pulse, 3 * s)
    rect(x, y - 1 * s, w, 2 * s, g, 0.85, 0)
    rect(x + w * 0.2, y - 1 * s, w * 0.6, 2 * s, l, 0.6 * pulse, s)
    rect(x + w * 0.38, y - 1 * s, w * 0.24, 2 * s, { 1, 0.86, 1 }, 0.8 * pulse, s)
end

-- The drink, smoke and neon take the theme's colours, so every colour preset is another flavour.
local function purp_colours()
    local own = (T :: any).drink
    local g = own or UI.fx_base.toggle_on or T.toggle_on
    local l = own or UI.fx_base.slider_fill or T.slider_fill
    for o = 1, 3 do
        PURP[1][o], PURP[2][o], PURP[3][o] = g[o] * 0.62, math.min(1, l[o] * 0.9 + 0.1), g[o]
        PURP[5][o] = 0.72 + 0.28 * l[o]
    end
end

-- Lines wandering over the background with light running along them: style 1 = neon circuits (corners of 45
-- and 90 degrees, a node at each end), 2 = cracks / lightning, 3 = curls. They drift, are pushed along with the
-- menu and light up while it is used. Each path is thought up once: points from its start, in 1080p pixels.
local paths: { [number]: any } = {}
local function path_of(style: number, i: number): any
    local key = style * 100 + i
    local p = paths[key]
    if p ~= nil then
        return p
    end
    local seed = key * 0.6180339 % 1
    local function rnd(): number
        seed = (seed * 97.31 + 0.3719) % 1
        return seed
    end
    p = { x = { 0 }, y = { 0 }, at = { 0 }, a = rnd(), b = rnd(), k = rnd(), v = 0.5 + rnd() }
    local dir = math.floor(rnd() * 8) * 0.785398
    local n = if style == 3 then 9 else 3 + math.floor(rnd() * 3)
    local turn = (0.12 + 0.34 * rnd()) * (if rnd() < 0.5 then -1 else 1)
    if style ~= 1 then
        dir = rnd() * 6.283
    end
    for q = 1, n do
        local len = if style == 1 then 16 + 52 * rnd() elseif style == 2 then 9 + 24 * rnd() else 9 + 4 * p.k
        p.x[q + 1] = p.x[q] + math.cos(dir) * len
        p.y[q + 1] = p.y[q] + math.sin(dir) * len
        p.at[q + 1] = p.at[q] + len
        if style == 1 then
            dir += (if rnd() < 0.5 then -1 else 1) * (if rnd() < 0.7 then 0.785398 else 1.570796)
        elseif style == 2 then
            dir += (rnd() - 0.5) * 2.4
        else
            dir += turn * (1 + q * 0.12) -- winds up
        end
    end
    paths[key] = p
    return p
end

-- The part of a line that lies in the box.
local function line_in(x: number, y: number, w: number, h: number, ax: number, ay: number, bx: number, by: number, c: { number }, th: number, a: number)
    local dx, dy = bx - ax, by - ay
    local lo, hi = 0, 1
    if math.abs(dx) > 0.01 then
        local p, q = (x - ax) / dx, (x + w - ax) / dx
        lo, hi = math.max(lo, math.min(p, q)), math.min(hi, math.max(p, q))
    elseif ax < x or ax > x + w then
        return
    end
    if math.abs(dy) > 0.01 then
        local p, q = (y - ay) / dy, (y + h - ay) / dy
        lo, hi = math.max(lo, math.min(p, q)), math.min(hi, math.max(p, q))
    elseif ay < y or ay > y + h then
        return
    end
    if hi > lo then
        line(ax + dx * lo, ay + dy * lo, ax + dx * hi, ay + dy * hi, c, th, a)
    end
end

local function streaks(x: number, y: number, w: number, h: number, s: number, count: number, alpha: number, t: number, c1: { number }, c2: { number }, style: number)
    local mx, my = 60 * s, 40 * s
    for i = 1, count do
        local p = path_of(style, i)
        local near = 0.3 + 0.7 * p.k
        local sx = x - mx + (p.a + t * 0.005 * (if i % 2 == 0 then 1 else -1) + react.ox * 0.45 * near) % 1 * (w + 2 * mx)
        local sy = y - my + (p.b + t * 0.004 * (if i % 3 == 0 then 1 else -1) - react.oy * 0.45 * near) % 1 * (h + 2 * my)
        local col = if i % 3 == 0 then c2 else c1
        local al = math.min(1, alpha * (0.35 + 0.65 * p.k) * (0.7 + 0.3 * math.sin(t * p.v + i * 1.9)) * (1 + 2.4 * react.heat))
        local th = math.max(1, (0.8 + 1.1 * p.k) * s)
        local n = #p.x
        for q = 1, n - 1 do
            local ax, ay, bx, by = sx + p.x[q] * s, sy + p.y[q] * s, sx + p.x[q + 1] * s, sy + p.y[q + 1] * s
            if style == 1 and i % 3 == 0 then -- a soft glow around some of them
                line_in(x, y, w, h, ax, ay, bx, by, col, th + 4 * s, al * 0.25)
            end
            line_in(x, y, w, h, ax, ay, bx, by, col, th, if style == 2 then al * (1 - 0.6 * q / n) else al)
        end
        if style == 1 then
            for q = 1, n, n - 1 do
                local d = 3.6 * s
                local px, py = sx + p.x[q] * s - d / 2, sy + p.y[q] * s - d / 2
                if px > x and py > y and px + d < x + w and py + d < y + h then
                    rect(px, py, d, d, col, math.min(1, al * 1.5), d / 2)
                end
            end
        end
        -- light running along
        local long = p.at[n]
        local u = (t * (0.16 + 0.1 * p.v) + p.b + (math.abs(react.ox) + math.abs(react.oy)) * 0.8) % 1 * long * 1.35
        for q = 1, n - 1 do
            local a, b = math.max(u - 11, p.at[q]), math.min(u, p.at[q + 1])
            if b > a then
                local len = p.at[q + 1] - p.at[q]
                local e, f = (a - p.at[q]) / len, (b - p.at[q]) / len
                local dx, dy = (p.x[q + 1] - p.x[q]) * s, (p.y[q + 1] - p.y[q]) * s
                local ax, ay = sx + p.x[q] * s, sy + p.y[q] * s
                line_in(x, y, w, h, ax + dx * e, ay + dy * e, ax + dx * f, ay + dy * f, c2, th + 3.2 * s, math.min(1, al * 0.9))
                line_in(x, y, w, h, ax + dx * e, ay + dy * e, ax + dx * f, ay + dy * f, WHITE, th, math.min(1, al * 2.6))
            end
        end
    end
end

-- Sparks, droplets or lights that fly off the row you are on. Drawn over the selection bar, under the text.
local function bursts(x: number, y: number, w: number, h: number, s: number, row_h: number)
    local now = clock_now()
    for _, b in ipairs(react.bursts) do
        local q = math.clamp((now - b.t) / 0.8, 0, 1)
        local out = 1 - (1 - q) * (1 - q)
        local cy = y + (b.row - 0.5) * row_h
        if cy > y and cy < y + h then
            local cx = x + (if b.kind == "slide" then 193.5 * s + b.u * 125 * s elseif b.kind == "press" then w - 24 * s else w / 2)
            if b.kind == "slide" then -- a glow behind the knob, and speed lines the way it goes
                local d = (22 + 34 * out) * s
                rect(cx - d / 2, math.max(y, cy - d / 2), d, math.min(d, row_h * 1.6), if UI.xmas then LIGHTS[2] else PURP[2], 0.45 * (1 - q), d / 2.2)
            elseif b.kind == "move" then -- light runs out along the row
                local lw = w * 0.5 * out
                local col = if UI.xmas then SNOW else PURP[2]
                local ly = cy - b.dir * row_h / 2
                rect(cx - lw, ly - 0.8 * s, lw * 2, 1.6 * s, col, 0.85 * (1 - q), 0)
            end
            for i = 1, 14 do
                local a, k = (i * 0.6180339 + b.t * 3.7) % 1, (i * 0.7548777 + b.t * 1.3) % 1
                local px, py
                if b.kind == "move" then
                    px = x + a * w
                    py = cy - b.dir * (row_h * 0.4 + out * (16 + 46 * k) * s)
                elseif b.kind == "slide" then
                    px = cx - b.dir * out * (14 + 95 * k) * s
                    py = cy + (a - 0.5) * (8 + 34 * out) * s
                else
                    px = cx + math.cos(a * 6.283) * out * (20 + 70 * k) * s
                    py = cy + math.sin(a * 6.283) * out * (14 + 40 * k) * s
                end
                local d = (2 + 2.8 * k) * s * (1 - 0.5 * q)
                if px > x and px + d < x + w and py > y and py + d * 1.6 < y + h then
                    local col = if UI.xmas then (if i % 3 == 0 then SNOW else LIGHTS[i % #LIGHTS + 1]) elseif i % 4 == 0 then WHITE else PURP[2]
                    rect(px, py, d, if UI.xmas then d else d * 1.5, col, 0.95 * (1 - q), d / 2)
                end
            end
        end
    end
end

local cup_scene: any = { key = "" }
local function purp_header(x: number, y: number, w: number, h: number, rad: number, s: number)
    purp_colours()
    local t = xmas_time()
    local base = y + h - 5 * s
    local pulse = 0.8 + 0.2 * math.sin(t * 1.6)
    smoke(x, y, w, h, 6, 0.045, t)
    -- slanted neon bands in the corners, like the picture's frame
    local g, l = PURP[3], PURP[2]
    for side = 0, 1 do
        local function band(u0: number, v0: number, u1: number, v1: number, col: { number }, th: number, a: number)
            local ax, bx = x + u0 * h, x + u1 * h
            if side == 1 then
                ax, bx = 2 * x + w - ax, 2 * x + w - bx
            end
            line(ax, y + v0 * h, bx, y + v1 * h, col, th * s, a)
        end
        band(0.16, 0.03, 0.98, 0.85, g, 7, 0.30)
        band(0.42, 0.03, 0.72, 0.33, l, 2.2, 0.9 * pulse)
        band(0.72, 0.33, 1.25, 0.33, g, 1.6, 0.8)
        band(0.04, 0.22, 0.72, 0.90, g, 1.4, 0.7)
        band(0.30, 0.03, 1.12, 0.85, l, 1.2, 0.55 * pulse)
        band(0.60, 0.03, 1.02, 0.45, g, 4, 0.25)
        band(0.90, 0.03, 1.40, 0.53, g, 1.2, 0.5)
        band(0.98, 0.60, 1.22, 0.84, l, 1.8, 0.45 * pulse)
        band(1.22, 0.10, 1.40, 0.28, l, 1.4, 0.6)
    end
    streaks(x, y, w, h, s, 12, 0.42, t, g, l, 1)
    local key = string.format("%.3f|%.3f|%.3f|%.3f|%.3f", x, y, w, h, s)
    if cup_scene.key ~= key then
        make.frame, make.n = frame_no, 2 -- no icon is made in the same frame
        local parts = {}
        for i, cp in ipairs(CUPS) do
            local b, n = double_cup(x + w * cp[1], base, h * cp[2], s)
            parts[i] = { b, n }
        end
        cup_scene.parts, cup_scene.key = parts, key
    end
    for i, cp in ipairs(CUPS) do
        local cx, ch = x + w * cp[1], h * cp[2]
        local cw = ch * CUP_W
        -- a puddle that glows under the cup
        rect(cx - cw * 0.62, base - 3 * s, cw * 1.24, 6 * s, g, 0.45 * pulse, 3 * s)
        rect(cx - cw * 0.44, base - 1.6 * s, cw * 0.88, 3.6 * s, l, 0.55, 1.8 * s)
        replay(cup_scene.parts[i][1], cup_scene.parts[i][2], 0, 0, 1)
        cup_drink(cx, base, ch, s, t, cp[3])
    end
    neon_line(x, y + h - 1 * s, w, s, pulse)
    sparks(x, y, w, h, s, 16, 0.9, t)
end

----------------------------------------------------------------------------- Hood Mode look

local hood_ok, HOOD = pcall(require, "leonida/hood_vec")
local weed_ok, WEED = pcall(require, "leonida/weed_vec")
local HOOD_W, HOOD_TOP, HOOD_HEAD = 450, 104, 97 -- the drawing: width, part over the header, part in it
local STEAM = { 0.80, 0.86, 0.94 }

-- One piece of the drawing. x, y = where the whole drawing starts; kx, ky = its scale.
local function hood_part(name: string, x: number, y: number, kx: number, ky: number, alpha: number?)
    local v = hood_ok and type(HOOD) == "table" and HOOD[name] or nil
    if v == nil then
        v = weed_ok and type(WEED) == "table" and WEED[name] or nil
    end
    if v == nil then
        return
    end
    if v.list == nil then
        if not may_unpack(v.d) then
            return -- unpacked in one of the next frames
        end
        v.colors = {}
        for hex in string.gmatch(v.pal, "%x%x%x%x%x%x") do
            local n = tonumber(hex, 16) or 0
            table.insert(v.colors, { n // 65536 / 255, n // 256 % 256 / 255, n % 256 / 255 })
        end
        v.list, v.n = to_bytes(v.d)
        v.d = nil
    end
    local floor, u8 = math.floor, buffer.readu8
    local bx, by = floor(x + 0.5), floor(y + 0.5)
    local e, key = shape_get(name, kx * 100, ky * 100, 0, 0, 0)
    if e == nil then
        if not may_make() then
            return
        end
        local l, pal = v.list, v.colors
        local out, n = buffer.create(v.n // 6 * 32 + 32), 0
        for i = 0, v.n - 6, 6 do
            local gx, gy = v.x + u8(l, i), v.y + u8(l, i + 1)
            local x0, y0 = floor(gx * kx + 0.5), floor(gy * ky + 0.5)
            local x1, y1 = floor((gx + u8(l, i + 2)) * kx + 0.5), floor((gy + u8(l, i + 3)) * ky + 0.5)
            if x1 > x0 and y1 > y0 then
                local c = pal[u8(l, i + 4)]
                n = put(out, n, x0, y0, x1 - x0, y1 - y0, c[1], c[2], c[3], u8(l, i + 5) / 4)
            end
        end
        e = shape_put(name, key, out, n)
    end
    replay(e.b, e.n, bx, by, alpha or 1)
end

-- A piece drawn in greys that takes a colour: the plant and the small leaf. One kept shape per size; it is
-- made again when the colour changes.
local function tint_part(name: string, x: number, y: number, k: number, tint: { number }, alpha: number)
    local v = weed_ok and type(WEED) == "table" and WEED[name] or nil
    if v == nil then
        return
    end
    if v.list == nil then
        if not may_unpack(v.d) then
            return
        end
        v.shades = {}
        for hex in string.gmatch(v.pal, "%x%x%x%x%x%x") do
            table.insert(v.shades, (tonumber(string.sub(hex, 1, 2), 16) or 0) / 255)
        end
        v.list, v.n = to_bytes(v.d)
        v.d = nil
        v.made = {}
    end
    local floor, u8 = math.floor, buffer.readu8
    local tk = floor(tint[1] * 63) * 4096 + floor(tint[2] * 63) * 64 + floor(tint[3] * 63)
    local sk = floor(k * 200)
    local e = v.made[sk]
    if e == nil or e.tk ~= tk then
        if may_make() then
            local l, sh = v.list, v.shades
            local out, n = buffer.create(v.n // 6 * 32 + 32), 0
            for i = 0, v.n - 6, 6 do
                local gx, gy = v.x + u8(l, i), v.y + u8(l, i + 1)
                local x0, y0 = floor(gx * k + 0.5), floor(gy * k + 0.5)
                local x1, y1 = floor((gx + u8(l, i + 2)) * k + 0.5), floor((gy + u8(l, i + 3)) * k + 0.5)
                if x1 > x0 and y1 > y0 then
                    local q = sh[u8(l, i + 4)] or 1
                    n = put(out, n, x0, y0, x1 - x0, y1 - y0, tint[1] * q, tint[2] * q, tint[3] * q, u8(l, i + 5) / 4)
                end
            end
            e = { b = out, n = n, tk = tk }
            v.made[sk] = e
        elseif e == nil then
            return -- made in one of the next frames
        end
    end
    replay(e.b, e.n, floor(x + 0.5), floor(y + 0.5), alpha)
end

leaf_draw = function(x: number, cy: number, w: number, h: number, colour: { number }?)
    local c = colour or PURP[2]
    local k = math.max(w, h) * 1.25 / 16
    tint_part("leaf_s", x + w / 2 - 8 * k, cy - 8.6 * k, k, c, c[4] or 1)
end

-- Weed plants along the lower edge of Weed Mode's background. They sway, lean with the push of
-- the menu (sliding a value, moving through the rows) and shake while it is used. The stalk is drawn in six
-- levels: the higher a level, the further it moves. Their colour is the "Weed plants" part of Colors.
local PLANT_GREEN = { 0.38, 0.80, 0.43 }
local PLANT_AT = { { 0.07, 0.56, 0.4 }, { 0.71, 0.48, 2.9 }, { 0.92, 0.70, 4.6 } } -- place across, size, own rhythm
local PLANT_BAND = { "plant_1", "plant_2", "plant_3", "plant_4", "plant_5", "plant_6" }
local function plants(x: number, y: number, w: number, h: number, s: number, t: number)
    local own = (T :: any).plant
    local tint = own or PLANT_GREEN
    local a = (if own ~= nil then own[4] or 1 else 1) * 0.5
    for i, p in ipairs(PLANT_AT) do
        local k = p[2] * s
        local pw, ph = 90 * k, 116 * k
        local px = math.clamp(x + w * p[1] - pw / 2, x, math.max(x, x + w - pw))
        local py = y + h - ph
        local lean = (math.sin(t * 1.1 + p[3]) * 2.4 + math.sin(t * 2.6 + p[3] * 2) * 0.9 * (1 + 4 * react.heat)) * k
            + (react.vx * 26 + react.vy * 9 * (if i % 2 == 0 then 1 else -1)) * s
        lean = math.clamp(lean, -16 * k, 16 * k)
        for b = 1, 6 do
            if py + (b - 1) * 15 * k >= y then -- a level over the upper edge is left out
                local f = ((6.5 - b) / 6) ^ 1.7
                tint_part(PLANT_BAND[b], px + lean * f, py, k, tint, a)
            end
        end
        if py + 88 * k >= y then
            hood_part("plant_pot", px, py, k, k, a)
        end
    end
end

-- Hood Mode's background: an AK leaning in the lower right corner, a mini Draco in the lower left. They are
-- knocked about by the menu (sliding a value pushes them sideways, moving through the rows makes them jump),
-- and the AK spits fire while the menu is used fast.
local function guns(x: number, y: number, w: number, h: number, s: number, t: number)
    local k = 0.62 * s
    local jump = math.min(1, math.abs(react.vy)) * 7 * s
    local push = react.vx * 16 * s
    local ax = x + w - 150 * k - 6 * s + push + math.sin(t * 0.9) * 1.2 * s
    local ay = y + h - 100 * k - 2 * s - jump + math.sin(t * 1.3) * 1.0 * s
    if ay >= y then
        hood_part("gun_ak", ax, ay, k, k, 0.9)
        if t > 0 and react.heat > 0.45 and math.sin(t * 47) > -0.2 then
            local mx, my = ax + 138 * k, ay + 21.4 * k
            local d = (5 + 5 * react.heat + 2 * math.sin(t * 61)) * s
            rect(mx - d * 0.2, my - d * 0.9, d * 1.5, d * 0.9, { 1, 0.62, 0.14 }, 0.75, d * 0.45)
            rect(mx - d * 0.5, my - d * 0.8, d, d * 0.7, { 1, 0.9, 0.5 }, 0.9, d * 0.35)
            rect(mx - d * 0.3, my - d * 0.62, d * 0.5, d * 0.4, { 1, 1, 0.92 }, 1, d * 0.2)
        end
    end
    local dk = 0.6 * s
    local dx = x + 6 * s + push * 0.7 + math.sin(t * 1.1 + 2) * 1.0 * s
    local dy = y + h - 80 * dk + 4 * s - jump * 0.7 + math.sin(t * 1.5 + 1) * 1.0 * s
    if dy >= y then
        hood_part("gun_draco", dx, dy, dk, dk, 0.85)
    end
end

-- Small leaves falling through a background (Weed Mode), pushed along with the menu like the snow.
local function leaves(x: number, y: number, w: number, h: number, s: number, count: number, alpha: number, t: number, full: number?)
    local fh = full or h
    local own = (T :: any).plant
    local tint = own or PURP[2]
    for i = 1, count do
        local a, b = (i * 0.6180339) % 1, (i * 0.7548777) % 1
        local big = i % 3 == 0
        local k = (if big then 1.2 else 0.8) * s
        local d = 16 * k
        local near = if big then 1 else 0.5
        local fy = (b + t * (0.03 + 0.04 * a) * 90 * s / fh - react.oy * near * 180 * s / fh) % 1
        local fx = (a + math.sin(t * 0.9 + i) * 0.03 + react.ox * near * 0.5) % 1
        local dy = fy * (fh - d)
        if dy + d <= h then
            tint_part("leaf_s", x + fx * (w - d), y + dy, k, tint, math.min(1, alpha * (1 + 1.2 * react.heat)))
        end
    end
end

-- The cook over the header; y = the header's upper edge, k = scale. He stirs faster while the menu is used.
local stir = { t = 0, a = 0 }
local function hood_scene(x: number, y: number, k: number)
    purp_colours()
    local t = xmas_time()
    local dt = math.clamp(t - stir.t, 0, 0.05)
    stir.t = t
    stir.a += dt * (3 + 7 * react.heat)
    local g, l = PURP[3], PURP[2]
    local oy = y - HOOD_TOP * k
    local function X(v: number): number
        return x + v * k
    end
    local function Y(v: number): number
        return oy + v * k
    end
    for i = 1, 3 do
        hood_part("hood_" .. i, x, oy, k, k)
    end
    -- light behind his head, so he stands out from the wall
    for i = 1, 5 do
        local d = (20 + i * 8) * k
        local top = math.max(oy, Y(34) - d)
        rect(X(237) - d, top, d * 2, Y(62) - top, i % 2 == 0 and STEAM or l, 0.055 + 0.03 * react.heat, math.min(d, (Y(62) - top) / 2))
    end
    -- the lamp flickers now and then
    local lamp = 0.10 + 0.03 * math.sin(t * 9) * (if math.sin(t * 0.9) > 0.7 then 1 else 0)
    for i = 1, 3 do
        local d = i * 15 * k
        rect(X(343) - d, math.max(oy, Y(18) - d / 2), d * 2, d, { 1, 0.86, 0.6 }, lamp, d / 2)
    end
    local ca, sa = math.cos(stir.a), math.sin(stir.a)
    hood_part("hood_head", X(205) + 1.6 * k * math.cos(stir.a * 0.5), Y(3) + 1.3 * k * math.sin(stir.a), k, k)
    -- light of the pot on him and on the counter
    local glow = 0.8 + 0.2 * math.sin(t * 5)
    for i = 1, 4 do
        local d = (26 + i * 13) * k
        rect(X(225) - d, math.max(oy, Y(86) - d * 0.62), d * 2, math.min(d * 1.24, Y(103) - math.max(oy, Y(86) - d * 0.62)), g, (0.075 + 0.05 * react.heat) * glow, d * 0.5)
    end
    -- arm, stick, fist
    local fx, fy = 192 + 8 * ca, 50 + 3 * sa
    local tipx, tipy = 225 + 13 * ca, 95 + 1.5 * sa
    local ex, ey = 181 + 2.5 * ca, 74 + sa
    local dark, rim = { 0.20, 0.205, 0.24 }, { 0.50, 0.51, 0.57 }
    local th = 15 * k
    line(X(205), Y(82), X(ex), Y(ey), dark, th)
    line(X(ex), Y(ey), X(fx), Y(fy + 8), dark, th)
    rect(X(ex) - th / 2, Y(ey) - th / 2, th, th, dark, 1, th / 2)
    line(X(ex - 7), Y(ey + 1), X(fx - 7), Y(fy + 9), rim, 1.3 * k)
    line(X(fx - 7), Y(fy + 8), X(fx + 7), Y(fy + 8), rim, 1.6 * k)
    local ux, uy = fx - tipx, fy - tipy
    local topx, topy = fx + ux * 0.62, fy + uy * 0.62
    line(X(topx), Y(topy), X(tipx), Y(tipy), { 0.55, 0.57, 0.62 }, 3.4 * k)
    line(X(topx) - 0.6 * k, Y(topy), X(tipx) - 0.6 * k, Y(tipy), { 0.93, 0.95, 1 }, 1.3 * k)
    rect(X(fx - 8), Y(fy - 6), 16 * k, 15 * k, { 0.77, 0.56, 0.38 }, 1, 3.5 * k)
    rect(X(fx - 7), Y(fy - 5.2), 14 * k, 4.6 * k, { 0.88, 0.67, 0.49 }, 1, 2.3 * k)
    rect(X(fx - 6), Y(fy + 0.6), 10 * k, 1.1 * k, { 0.58, 0.39, 0.26 }, 1, 0)
    rect(X(fx - 6), Y(fy + 4.4), 10 * k, 1.1 * k, { 0.58, 0.39, 0.26 }, 1, 0)
    -- the pot: glass, liquid, whirl, bubbles
    local bx, bw = X(200), 50 * k
    rect(bx, Y(63), bw, 40 * k, { 0.6, 0.72, 0.85 }, 0.13, 3 * k)
    local lift = 1.2 * sa
    rect(bx + 1.5 * k, Y(77 + lift * 0.3), bw - 3 * k, (25 - lift * 0.3) * k, g, 0.62, 2 * k)
    rect(bx + 1.5 * k, Y(77 + lift * 0.3), bw - 3 * k, 12 * k, l, 0.40, 2 * k)
    rect(bx + 1.5 * k, Y(74.5 + lift * 0.3), bw - 3 * k, 6 * k, l, 0.95, 3 * k)
    rect(X(225 + 7 * ca) - 11 * k, Y(76 + lift * 0.3), 22 * k, 2.6 * k, { 1, 1, 1 }, 0.75, 1.3 * k)
    for i = 0, 3 do -- streaks that go round with the stick
        local a = stir.a - i * 0.9
        local sw = (10 - i * 1.6) * k * (0.45 + 0.55 * math.abs(math.sin(a)))
        rect(X(225 + 16 * math.cos(a)) - sw / 2, Y(83 + i * 4.4), sw, 1.7 * k, { 1, 1, 1 }, 0.60 - i * 0.11, 0.8 * k)
    end
    for i = 1, 11 do
        local a, b = (i * 0.6180339) % 1, (i * 0.7548777) % 1
        local up = (b + stir.a * (0.10 + 0.08 * a)) % 1
        local d = (1.6 + 2.6 * a) * k
        rect(X(204 + 40 * a), Y(100 - 23 * up), d, d, { 1, 1, 1 }, 0.75 * math.sin(up * 3.14159), d / 2)
    end
    for i = 0, 3 do
        rect(X(243.5), Y(82 + i * 5), (if i % 2 == 0 then 5 else 3) * k, 1 * k, { 0.9, 0.95, 1 }, 0.7, 0)
    end
    local glass = { 0.88, 0.93, 1 }
    rect(bx, Y(63), 1.6 * k, 39 * k, glass, 0.85, 0)
    rect(bx + bw - 1.6 * k, Y(63), 1.6 * k, 22 * k, glass, 0.85, 0)
    rect(bx, Y(101.4), 44 * k, 1.8 * k, glass, 0.9, 0.9 * k)
    rect(bx - 2 * k, Y(61.6), bw + 4 * k, 2.6 * k, glass, 0.95, 1.3 * k)
    rect(bx + 5 * k, Y(68), 2 * k, 26 * k, { 1, 1, 1 }, 0.35, 1 * k)
    -- steam
    for i = 1, 8 do
        local a, b = (i * 0.6180339) % 1, (i * 0.7548777) % 1
        local up = (b + t * (0.10 + 0.06 * a) + stir.a * 0.012) % 1
        local d = (12 + 34 * up) * k
        local px = X(206 + 38 * a) + (math.sin(t * 0.8 + i * 2) * 10 + react.vx * 30 + (if a < 0.6 then -62 else 66)) * up * k - d / 2
        local py = Y(68 - 60 * up) - d / 2
        for q = 0, 2 do
            local z = d * (1 - 0.26 * q)
            local top = math.max(oy, py + (d - z) / 2)
            rect(px + (d - z) / 2, top, z, z, STEAM, (0.055 + 0.04 * react.heat) * math.sin(up * 3.14159), z / 2)
        end
    end
end

-- Inside the header: frame, leaves, money, smoke, chrome dripping.
local function hood_header(x: number, y: number, w: number, h: number, s: number)
    local t = xmas_time()
    local kx, ky = w / HOOD_W, h / HOOD_HEAD
    local g, l = PURP[3], PURP[2]
    smoke(x, y, w, h, 6, 0.010, t, STEAM)
    streaks(x, y, w, h, s, 12, 0.34, t, { 0.62, 0.65, 0.72 }, l, 2)
    for i = 4, 6 do
        hood_part("hood_" .. i, x, y - HOOD_TOP * ky, kx, ky)
    end
    local pulse = 0.7 + 0.3 * math.sin(t * 1.7) + 0.5 * react.heat
    rect(x + 6 * kx, y - 1.5 * ky, 360 * kx, 5 * ky, g, 0.30 * pulse, 2.5 * ky)
    rect(x + 14 * kx, y + 89 * ky, 420 * kx, 6 * ky, g, 0.30 * pulse, 3 * ky)
    for i, d in ipairs({ { 70, 18 }, { 88, 25 }, { 334, 14 }, { 398, 18 } }) do
        local q = (t * 0.45 + i * 0.31) % 1
        local z = 2.6 * kx
        if q < 0.75 then
            local v = q / 0.75
            rect(x + d[1] * kx - z / 2, y + (d[2] + (88 - d[2]) * v * v) * ky, z, z * 1.9, { 0.85, 0.87, 0.92 }, 0.95, z / 2)
        else
            local v = (q - 0.75) / 0.25
            local sw = z * (1.5 + 3.5 * v)
            rect(x + d[1] * kx - sw / 2, y + 89.5 * ky, sw, 1.3 * ky, { 0.93, 0.95, 1 }, 1 - v, 0)
        end
    end
end

-- Weed Mode. The girl over the header; y = the header's upper edge, k = scale. She hits her blunt: hand up,
-- pull (the tip glows), hand down, smoke out. She does not hit it more often when the menu is busy: while it
-- is, she keeps pulling, so the hit gets longer and harder and the tip glows redder. When the menu calms down
-- after such a hit she coughs the smoke out.
local toke = { t = 0, p = 0.5, hit = 0.2, cough = false, high = 0 }
local WEED_PART = { "weed_1", "weed_2", "weed_3", "weed_4", "weed_5", "weed_6" }
local function weed_scene(x: number, y: number, k: number)
    purp_colours()
    local t = xmas_time()
    if t - toke.t > 0.7 or t < toke.t then
        toke.high, toke.p, toke.hit, toke.cough = 0, 0.6, 0.2, false -- the menu was closed: she starts fresh
    end
    local dt = math.clamp(t - toke.t, 0, 0.05)
    toke.t = t
    local busy = math.min(1, react.heat * 1.3)
    local was = toke.p
    local rate = 0.12
    if was >= 0.16 and was < 0.34 then
        -- at her lips: she keeps pulling for as long as the menu is busy, harder and harder
        rate = 0.12 * (1 - 0.92 * busy)
        toke.hit = math.min(1, toke.hit + dt * (0.07 + 0.6 * busy))
    end
    if toke.cough and was >= 0.40 and was < 0.46 then
        rate = 0.03 -- a big one: she sits still for a moment before it comes out
    end
    toke.p = (was + dt * rate) % 1
    if toke.p < was then
        toke.hit, toke.cough = 0.2, false -- the next hit starts as a light one
    elseif was < 0.36 and toke.p >= 0.36 then
        toke.cough = toke.hit > 0.7 -- that was a big one
        toke.high = math.min(1, toke.high + 0.10 + 0.25 * toke.hit)
    end
    local p = toke.p
    -- 0..0.14 hand up, ..0.36 pulling, ..0.48 hand down, 0.46..0.92 blowing out
    local up = if p < 0.14 then p / 0.14 elseif p < 0.36 then 1 elseif p < 0.48 then 1 - (p - 0.36) / 0.12 else 0
    up = up * up * (3 - 2 * up)
    local pull = if p >= 0.14 and p < 0.36 then math.min(1, math.sin((p - 0.14) / 0.22 * 3.14159) * 1.7) else 0
    local blow = if p >= 0.46 and p < 0.92 then (p - 0.46) / 0.46 else -1
    local cough = if toke.cough and blow >= 0 then math.abs(math.sin(blow * 3.14159 * 5)) * (1 - blow) else 0
    local g, l = PURP[3], PURP[2]
    local oy = y - HOOD_TOP * k
    local function X(v: number): number
        return x + v * k
    end
    local function Y(v: number): number
        return oy + v * k
    end
    for i = 1, 3 do
        hood_part(WEED_PART[i], x, oy, k, k)
    end
    -- the neon leaf lights the wall
    local pulse = 0.7 + 0.3 * math.sin(t * 1.7) + 0.5 * react.heat
    for i = 1, 4 do
        local d = (12 + i * 8) * k
        local top = math.max(oy, Y(42) - d)
        rect(X(138) - d, top, d * 2, Y(42) + d - top, g, 0.045 * pulse, d * 0.7)
    end
    -- soft light behind her head
    for i = 1, 4 do
        local d = (22 + i * 8) * k
        local top = math.max(oy, Y(34) - d)
        rect(X(237) - d, top, d * 2, Y(62) - top, i % 2 == 0 and STEAM or l, 0.045 + 0.03 * react.heat, math.min(d, (Y(62) - top) / 2))
    end
    -- bubbles in the bong and in the rig: more of them while she pulls
    for i = 1, 9 do
        local a, b = (i * 0.6180339) % 1, (i * 0.7548777) % 1
        local rise = (b + t * (0.35 + 0.3 * a) * (1 + 2.5 * pull)) % 1
        local d = (1.3 + 1.7 * a) * k
        local bx, by = if i <= 6 then 19 + 28 * a else 308 + 20 * a, if i <= 6 then 100 - 18 * rise else 100 - 13 * rise
        rect(X(bx), Y(by), d, d, { 1, 1, 1 }, 0.6 * math.sin(rise * 3.14159), d / 2)
    end
    -- the torch on the bucket now and then; the wax glows after it
    local burn = t % 11
    if t > 0 and burn < 2.6 then
        local fl = (1.5 + math.sin(t * 31) + 0.6 * math.sin(t * 53)) * k
        rect(X(347) - fl, Y(63.2), 10 * k + fl, 4 * k, { 0.25, 0.55, 1 }, 0.85, 2 * k)
        rect(X(351) - fl * 0.5, Y(64.2), 6 * k, 2 * k, { 0.85, 0.95, 1 }, 0.95, 1 * k)
    end
    local hot = if burn < 2.6 then burn / 2.6 else math.max(0, 1 - (burn - 2.6) / 3)
    if t > 0 and hot > 0.02 then
        rect(X(341), Y(66), 15 * k, 12 * k, { 1, 0.55, 0.12 }, 0.30 * hot, 6 * k)
    end
    -- the pen's light
    rect(X(392), Y(95.4), 11 * k, 2.4 * k, g, 0.45 + 0.45 * math.sin(t * 2.6), 1.2 * k)
    rect(X(393), Y(96), 9 * k, 1.2 * k, { 1, 1, 1 }, 0.5 + 0.4 * math.sin(t * 2.6), 0)
    -- her head: back a little while she blows
    local tilt = if blow >= 0 then math.sin(math.min(1, blow * 1.4) * 3.14159) else 0
    local hx0 = X(205) + 0.7 * k * math.sin(t * 0.7) + 1.3 * k * cough * math.sin(t * 38)
    local hy0 = Y(3) - 1.8 * k * tilt + 0.6 * k * math.sin(t * 1.1) - 0.8 * k * pull + 3.2 * k * cough
    hood_part("weed_head", hx0, hy0, k, k)
    -- her eyes: wide and white at first; every hit leaves them a little lower and redder (toke.high). Shut
    -- while she pulls. They start over when the menu was closed.
    if pull < 0.5 then
        local red = math.min(1, toke.high + (if toke.cough and p >= 0.36 then 0.3 else 0))
        local eh = (5.2 - 2.9 * toke.high) * k
        for _, e in ipairs({ 24.7, 39.3 }) do
            local ex1, bottom = hx0 + (e - 4.3) * k, hy0 + 32.5 * k
            rect(ex1, bottom - eh, 8.6 * k, eh, { 1, 0.97 - 0.66 * red, 0.96 - 0.68 * red }, 1, math.min(eh / 2, 2.4 * k))
            local ih = math.min(eh, 3.8 * k)
            rect(hx0 + (e - 1.7) * k, bottom - ih, 3.4 * k, ih, { 0.20, 0.11, 0.07 }, 1, math.min(ih / 2, 1.7 * k))
            rect(hx0 + (e - 0.2) * k, bottom - ih + 0.5 * k, 1.1 * k, 1.1 * k, { 1, 1, 1 }, 0.9, 0.55 * k)
            rect(ex1 - 0.4 * k, bottom - eh - 0.9 * k, 9.4 * k, 1.3 * k, { 0.14, 0.08, 0.07 }, 1, 0.6 * k)
        end
    end
    -- arm: sleeve, forearm, hand, the blunt in it
    local ex, ey = 197 + 3 * up, 97 - 4 * up
    local hx, hy = 177 + (228 - 177) * up, 92 + (56 - 92) * up
    local dx, dy = -0.39 + (-0.92 + 0.39) * up, -0.92 + (0.39 + 0.92) * up
    local dl = math.sqrt(dx * dx + dy * dy)
    dx, dy = dx / dl, dy / dl
    local skin, shade = { 0.894, 0.706, 0.565 }, { 0.79, 0.59, 0.455 }
    local hoodie, fold = { 0.478, 0.502, 0.549 }, { 0.36, 0.38, 0.43 }
    line(X(200), Y(79), X(ex), Y(ey), hoodie, 14 * k)
    rect(X(ex) - 7 * k, Y(ey) - 7 * k, 14 * k, 14 * k, hoodie, 1, 7 * k)
    line(X(193.5), Y(80), X(ex - 6.5), Y(ey - 1), fold, 1.2 * k)
    line(X(ex), Y(ey), X(hx), Y(hy + 3), hoodie, 11 * k)
    line(X(ex), Y(ey + 4.6), X(hx), Y(hy + 7.6), fold, 1.4 * k)
    local bx0, by0 = hx - dx * 8.5, hy - dy * 8.5 - 2 * up
    local tx, ty = hx + dx * 9.5, hy + dy * 9.5 - 2 * up
    line(X(bx0), Y(by0), X(tx), Y(ty), { 0.42, 0.27, 0.16 }, 3.6 * k)
    line(X(bx0) - 0.5 * k, Y(by0) - 0.6 * k, X(tx) - 0.5 * k, Y(ty) - 0.6 * k, { 0.58, 0.39, 0.25 }, 1.1 * k)
    rect(X(hx - 6), Y(hy - 5), 12 * k, 11 * k, skin, 1, 3.6 * k)
    rect(X(hx - 5), Y(hy - 4.2), 10 * k, 3.6 * k, { 0.95, 0.78, 0.65 }, 1, 1.8 * k)
    rect(X(hx - 4.6), Y(hy + 0.8), 8 * k, 1 * k, shade, 1, 0)
    rect(X(hx - 4.6), Y(hy + 3.4), 8 * k, 1 * k, shade, 1, 0)
    -- the tip: orange while it rests, red and bigger the harder she pulls
    local em = 0.30 + 0.10 * math.sin(t * 3.1) + 0.70 * pull * toke.hit
    local red = math.min(1, pull * toke.hit * 1.1)
    local ember = { 1, 0.55 - 0.40 * red, 0.14 - 0.08 * red }
    for q = 1, 3 do
        local d = (1.6 + q * 2.6 * (0.45 + em)) * k
        rect(X(tx) - d, math.max(oy, Y(ty) - d), d * 2, d * 2, ember, (0.34 + 0.4 * em) / q, d)
    end
    rect(X(tx) - 1.7 * k, Y(ty) - 1.7 * k, 3.4 * k, 3.4 * k, { 1, 0.9 - 0.3 * red, 0.62 - 0.4 * red }, 1, 1.7 * k)
    -- a thin thread of smoke from the tip
    for i = 1, 6 do
        local a, b = (i * 0.6180339) % 1, (i * 0.7548777) % 1
        local rise = (b + t * (0.22 + 0.1 * a)) % 1
        local d = (2.4 + 8 * rise) * k
        local px = X(tx) + (math.sin(t * 1.3 + i * 2) * 5 + react.vx * 30) * rise * k - d / 2
        local py = Y(ty) - 44 * rise * k - d / 2
        if py >= oy then
            rect(px, py, d, d, STEAM, (0.10 + 0.06 * react.heat) * math.sin(rise * 3.14159) * (1 - 0.6 * up), d / 2)
        end
    end
    -- and what she blows out: to the side and up, wider as it goes
    if blow >= 0 then
        local mx, my = hx0 + 33 * k, hy0 + 45.5 * k
        local big = 0.6 + 0.9 * toke.hit
        for i = 1, 12 do
            local a = (i * 0.6180339) % 1
            -- a steady stream, or three bursts when she coughs
            local u = if toke.cough then (blow - ((i - 1) // 4) * 0.2) * 2.6 - ((i - 1) % 4) * 0.035 else blow * 1.7 - i * 0.055
            if u > 0 and u < 1 then
                local d = (4 + 30 * u) * k * big
                local px = mx + (u * (62 + 30 * a) + math.sin(t * 1.1 + i) * 5 * u + react.vx * 30 * u) * k - d / 2
                local py = my - (u * u * (30 + 26 * a)) * k - d / 2
                local al = (0.10 + 0.14 * toke.hit) * (1 - u) ^ 1.3
                for q = 0, 1 do
                    local z = d * (1 - 0.3 * q)
                    local top = math.max(oy, py + (d - z) / 2)
                    rect(px + (d - z) / 2, top, z, z, if i % 3 == 0 then l else STEAM, al, z / 2)
                end
            end
        end
    end
end

-- Inside the Weed Mode header: frame, leaves, joints, smoke, sap dripping.
local function weed_header(x: number, y: number, w: number, h: number, s: number)
    local t = xmas_time()
    local kx, ky = w / HOOD_W, h / HOOD_HEAD
    local g, l = PURP[3], PURP[2]
    smoke(x, y, w, h, 6, 0.012, t, STEAM)
    streaks(x, y, w, h, s, 12, 0.30, t, { 0.45, 0.72, 0.5 }, l, 3)
    for i = 4, 6 do
        hood_part(WEED_PART[i], x, y - HOOD_TOP * ky, kx, ky)
    end
    local pulse = 0.7 + 0.3 * math.sin(t * 1.7) + 0.5 * react.heat
    rect(x + 6 * kx, y - 1.5 * ky, 360 * kx, 5 * ky, g, 0.30 * pulse, 2.5 * ky)
    rect(x + 14 * kx, y + 89 * ky, 420 * kx, 6 * ky, g, 0.30 * pulse, 3 * ky)
    for i, d in ipairs({ { 70, 18 }, { 88, 25 }, { 334, 14 }, { 398, 18 } }) do
        local q = (t * 0.4 + i * 0.31) % 1
        local z = 2.6 * kx
        if q < 0.75 then
            local v = q / 0.75
            rect(x + d[1] * kx - z / 2, y + (d[2] + (88 - d[2]) * v * v) * ky, z, z * 1.9, { 0.96, 0.72, 0.22 }, 0.95, z / 2)
        else
            local v = (q - 0.75) / 0.25
            local sw = z * (1.5 + 3.5 * v)
            rect(x + d[1] * kx - sw / 2, y + 89.5 * ky, sw, 1.3 * ky, { 1, 0.84, 0.43 }, 1 - v, 0)
        end
    end
end

-- The crown of the picture: three points on a band.
local function crown(x: number, y: number, w: number, h: number, colour: { number }?)
    local rows = math.max(6, math.floor(h))
    local step = h / rows
    local ca = if colour ~= nil then colour[4] or 1 else 1
    local l, g = colour or PURP[2], colour or PURP[3]
    for i = 0, rows - 1 do
        local v = (i + 0.5) / rows
        local ry = y + i * step
        local k = 1 - v
        local col = { l[1] * k + g[1] * v, l[2] * k + g[2] * v, l[3] * k + g[3] * v }
        if v > 0.88 or (v > 0.62 and v < 0.80) then
            rect(x + w * 0.12, ry, w * 0.76, step, col, ca, 0)
        elseif v <= 0.62 then
            local c = v / 0.62 * 0.2
            rect(x + w * (0.5 - c), ry, w * c * 2, step, col, ca, 0)
            if v > 0.2 then
                local e = (v - 0.2) / 0.42
                rect(x + w * 0.12 * e, ry, w * 0.26 * e, step, col, ca, 0)
                rect(x + w * (1 - 0.38 * e), ry, w * 0.26 * e, step, col, ca, 0)
            end
        end
    end
end

crown_draw = crown

-- "Christmas mode" / "Purple drank mode" on a small sign above the header: the letters ride a wave and change
-- colour, and a light runs along the sign.
local function mode_sign(x: number, y: number, w: number, s: number)
    local words = if UI.xmas then "Christmas mode" elseif UI.purp then "Purple drank mode" elseif UI.hood then "Hood Mode" elseif UI.weed then "Weed Mode" else nil
    if words == nil then
        return
    end
    local t = xmas_time()
    local f = fonts.body
    local tw = 0
    for i = 1, #words do
        tw += measure(string.sub(words, i, i), f)
    end
    local sw, sh = tw + 30 * s, 25 * s
    local sx, sy = x + (w - sw) / 2, y - sh - 5 * s
    if sy < 0 then
        return -- the menu sits at the top of the screen: no room
    end
    local edge = if UI.xmas then changing(0, t) else PURP[3]
    local own = (T :: any).sign
    local sa = 1
    if own ~= nil then
        edge, sa = own, own[4] or 1
    end
    local glow = (0.7 + 0.3 * math.sin(t * 2.4)) * sa
    rect(sx - 3 * s, sy - 3 * s, sw + 6 * s, sh + 6 * s, edge, 0.22 * glow, sh / 2 + 3 * s)
    rect(sx - 1.2 * s, sy - 1.2 * s, sw + 2.4 * s, sh + 2.4 * s, edge, 0.95 * sa, sh / 2 + 1.2 * s)
    rect(sx, sy, sw, sh, T.subheader_bg, 1, sh / 2)
    if t > 0 then
        local run = (t * 0.35) % 1.4
        if run < 1 then
            local lw = 26 * s
            rect(sx + sh / 2 + run * (sw - sh - lw), sy + 2 * s, lw, sh - 4 * s, { 1, 1, 1 }, 0.10 * math.sin(run * 3.14159), 8 * s)
        end
    end
    local lx = sx + 15 * s
    for i = 1, #words do
        local ch = string.sub(words, i, i)
        local up = if t > 0 then math.sin(t * 4.5 - i * 0.55) else 0
        local col
        if own ~= nil then
            col = own
        elseif UI.xmas then
            col = changing(i, t * 1.6)
        else
            local a = 0.5 + 0.5 * math.sin(t * 2.2 - i * 0.45)
            local l = PURP[2]
            col = { l[1] + (1 - l[1]) * a * 0.75, l[2] + (1 - l[2]) * a * 0.75, l[3] + (1 - l[3]) * a * 0.75 }
        end
        text(lx, sy + sh / 2 - up * 2.6 * s, ch, col, f)
        lx += measure(ch, f)
    end
end

-- One soft colour for the whole text that slowly drifts through the colour wheel (20 s a round), unlike the
-- footer's rainbow, which gives every letter its own colour. `shift` 0..1 sets it apart from other texts.
local function fade_colour(shift: number, base: { number }): { number }
    if UI.layout.animations == false or UI.layout.fade_title == false or (base :: any).own then
        return base
    end
    if UI.weed then -- pale green that takes on the colour of the look
        local a = 0.5 + 0.5 * math.sin((clock_now() / 8 + shift) * 6.28)
        local l = PURP[2]
        return { 0.86 + (l[1] - 0.86) * a * 0.75, 0.98 + (l[2] - 0.98) * a * 0.75, 0.88 + (l[3] - 0.88) * a * 0.75, base[4] or 1 }
    end
    if UI.hood then -- silver that takes on the colour of the pot
        local a = 0.5 + 0.5 * math.sin((clock_now() / 8 + shift) * 6.28)
        local l = PURP[2]
        return { 0.93 + (l[1] - 0.93) * a * 0.75, 0.94 + (l[2] - 0.94) * a * 0.75, 0.97 + (l[3] - 0.97) * a * 0.75, base[4] or 1 }
    end
    if UI.purp then -- only from lilac over pink to light blue
        local a = 0.5 + 0.5 * math.sin((clock_now() / 9 + shift) * 6.28)
        return { 0.62 + 0.38 * a, 0.62 + 0.06 * a, 1, base[4] or 1 }
    end
    local hue = (clock_now() / 20 + shift) % 1 * 6
    local function ch(o: number): number
        return 0.45 + 0.55 * math.clamp(math.abs((hue + o) % 6 - 3) - 1, 0, 1)
    end
    return { ch(0), ch(4), ch(2), base[4] or 1 }
end

-- The title moves a little to the radio: UI.beat is set by the menu's radio code while a station plays
-- (on, bpm). The game does not tell scripts the beat of a song, so each station has a tempo of its own.
UI.beat = { on = false, bpm = 104 }
local function beat_now(): number
    local b = UI.beat
    if b == nil or b.on ~= true or UI.layout.animations == false then
        return 0
    end
    local ph = (clock_now() * (b.bpm or 104) / 60) % 1
    return math.exp(-ph * 5.5) -- a kick on every beat that dies away
end

local coastDraw = { rect = rect, line = line, grad = grad, image = image, alias = ALIAS, T = T,
    fonts = fonts, text = text, measure = measure, fit = fit, wrap = wrap_lines, height = line_height }
local coastTime, coastClock = 0, nil :: number?
local function picture(index: number, x: number, y: number, w: number, h: number): string
    if UI.picture ~= nil then
        local ok, result = pcall(UI.picture, index, x + opening.dx, y, w, h, opening.a)
        if ok then return result end
    end
    return "theme"
end

local function coastHeader(x: number, y: number, w: number, h: number, rad: number, s: number, title: string, bg: string)
    if bg == "theme" and UI.layout.show_header_images then
        Afterglow.scene(coastDraw, T, UI.scene, x, y, w, h, rad, coastTime, UI.lean_mem)
    elseif bg ~= "custom" then
        grad(x, y, w, h, T.header_a, T.header_c, gdir("header_a"), rad, 0)
    end
    local wide = UI.scene.layout == 1
    local left = x + (if wide then 28 else 18) * s
    local link = UI.layout.show_link and h >= 64 * s and #UI.LINK_TEXT > 0
    local cy = y + h * (if link then 0.386 else 0.5)
    local nw = math.min(w * 0.49, h * 4.3, 345 * s)
    if UI.FONT_TITLE == "@art" and title == UI.TITLE_TEXT then
        local ink = T.sep_text
        if UI.layout.fade_title and not (ink :: any).own then
            local a = 0.16 + 0.16 * math.sin(coastTime * 1.5)
            ink = { lerp(ink[1], 1, a), lerp(ink[2], 1, a), lerp(ink[3], 1, a), ink[4] }
        end
        Afterglow.wordmark(line, left, cy, nw, T.title, ink)
    else
        local f = if measure(title, fonts.title) <= w * 0.58 then fonts.title else fonts.second
        text(left, cy, fit(title, w * 0.58, f), T.title, f)
    end
    if link then
        local f = if UI.FONT_LINK == "@art" then fonts.caption else fonts.link
        local ln = UI.scene.tag
        if #ln == 0 then ln = string.upper("Afterglow   /   " .. Afterglow.names[UI.scene.palette]) end
        local ly = y + h * 0.696
        for i = 0, 6 do
            local a = (3.6 + 2.6 * math.sin(coastTime * 4 + i * 1.4)) * s
            rect(left + (i*4+2)*s, ly-a, 2.4*s, 2*a, T.sep_text, nil, s)
        end
        text(left + 37*s, ly, fit(ln, w * 0.53 - 37*s, f), T.link, f)
    end
end

local function draw_header(x: number, y: number, w: number, h: number, rad: number, s: number, title: string)
    local L = UI.layout
    local bg = picture(1, x, y, w, h)
    if UI.afterglow then
        coastHeader(x, y, w, h, rad, s, title, bg)
        return
    end
    if bg ~= "custom" then
        grad(x, y, w, h, T.header_a, T.header_c, gdir("header_a"), rad, 0)
    end
    -- the pictures keep their shape at any menu width: crocodile on the left edge, palms on
    -- the right edge (their art covers only 0-55 % and 70-100 % of the 536 px picture, so at
    -- narrower widths the transparent parts overlap and nothing is squashed)
    local mw = h * 536 / 116
    local illustrate = bg == "theme" and L.show_header_images ~= false
    if UI.xmas and illustrate then
        xmas_header(x, y, w, h, s)
    elseif UI.hood and illustrate then
        hood_header(x, y, w, h, s)
    elseif UI.weed and illustrate then
        weed_header(x, y, w, h, s)
    elseif UI.purp and illustrate then
        purp_header(x, y, w, h, rad, s)
    elseif UI.clean and illustrate then
        local ph = h * 0.92
        local pw = ph * 130 / 87
        vec_draw("palms_vice.png", x + w - pw + 4 * s, y + h - ph, pw, ph, T.palms, 1)
        ph = h * 0.66
        pw = ph * 130 / 87
        vec_draw("palms_vice.png", x - 4 * s, y + h - ph, pw, ph, T.croc, 1, true)
    end
    if UI.modern and not UI.clean and illustrate then
        -- the sun sets behind the palms, on the header's lower edge
        image("sunset.png", x + w - h * 1.3, y + h * 0.16, h * 1.12, h * 0.84, T.selected)
        image("palms_vice.png", x + w - h * 130 / 87, y, h * 130 / 87, h, T.palms)
    end
    if not UI.modern and illustrate then
        image("header_croc_mask_2x.png", x, y, mw, h, T.croc)
        image("header_palm_mask_2x.png", x + w - mw, y, mw, h, T.palms)
    end
    local k = h / 87 -- 1080p px per header unit
    local beat = beat_now()
    if beat > 0.02 then
        y -= 2.2 * k * beat -- the title and the line under it hop on the beat
        local gw = 150 * k * (0.8 + 0.3 * beat)
        rect(x + w / 2 - gw / 2, y + 22 * k, gw, 30 * k, T.title, 0.10 * beat, 15 * k)
    end
    local tw, th = 172.5 * k, 43.5 * k
    local tx = x + w / 2 + 3 * k - tw / 2
    local ty = y + 15.9 * k
    local link_x = tx
    local drawn = false
    if UI.FONT_TITLE == "@art" and title == UI.TITLE_TEXT then
        local nw = math.min(201 * k, w * 0.51)
        link_x = x + (w - nw) / 2
        Afterglow.wordmark(line, link_x, y + 31 * k, nw, fade_colour(0, T.title), fade_colour(0.08, T.title))
        drawn = true
    elseif UI.FONT_TITLE == "@art" and title == "Leonida" then
        if UI.modern then
            image("title_leonida_2x.png", tx + 2.5 * k, ty + 2.5 * k, tw, th, T.croc, 0.85)
        end
        drawn = image("title_leonida_2x.png", tx, ty, tw, th, T.title)
    end
    if not drawn then
        local f = fonts.title
        local tw2 = measure(title, f)
        local cx = x + w / 2 + 3 * k
        local lx = cx - tw2 / 2
        local cy = y + (if L.show_link ~= false and string.find(UI.LINK_TEXT, "\n", 1, true) ~= nil then 30 else 39.2) * k -- higher over a link of two lines
        if f ~= nil and f.path ~= UI.FONT_TITLE_FALLBACK and UI.FONT_TITLE == "@art" then
            text(lx + 1, cy, title, fade_colour(0, T.title), f) -- no heavy italic font: a bolder stroke
        end
        if UI.modern then
            text(lx + 2.5 * k, cy + 2.5 * k, title, T.croc, f, 0.9)
        end
        text(lx, cy, title, fade_colour(0, T.title), f)
        link_x = lx
    end
    if L.show_link ~= false and #UI.LINK_TEXT > 0 then
        local ldrawn = false
        if UI.FONT_LINK == "@art" and UI.LINK_TEXT == "https://goodfeelings.cc" then
            ldrawn = image("link_goodfeelings_2x.png", link_x, y + 59.4 * k, 162 * k, 24 * k, T.link)
        end
        if not ldrawn then
            local lines = string.split(UI.LINK_TEXT, "\n")
            for i, ln in ipairs(lines) do
                local name = string.match(ln, "^%-(.+)%-$")
                ln = name or ln
                local lw = measure(ln, fonts.link)
                local lx = x + (w - lw) / 2
                local cy = y + (if #lines > 1 then 44 + 14.5 * i else 71.4) * k
                if fonts.link ~= nil and fonts.link.vec == nil then
                    text(lx + 1, cy + 1, ln, { 0, 0, 0, 0.6 }, fonts.link) -- readable on any header
                end
                text(lx, cy, ln, fade_colour(0.35, T.link), fonts.link)
                if name ~= nil then
                    local hw, hh = 12 * k, 14.5 * k
                    local col = if (T.heart :: any).own then T.heart elseif (T.link :: any).own then T.link else fade_colour(0.35, T.heart)
                    heart(lx - 7 * k - hw, cy, hw, hh, col)
                    heart(lx + lw + 7 * k, cy, hw, hh, col)
                end
            end
        end
    end
end

local function draw_subheader(view: any, x: number, y: number, w: number, h: number, s: number)
    local L = UI.layout
    grad(x, y, w, h, T.subheader_bg, T.subheader_bg_end, gdir("subheader_bg"), 0, 0)
    if UI.modern and not UI.clean then
        -- neon line under the header with a glint that runs along it
        local lh = math.max(2, 2 * s)
        rect(x, y, w, lh, CYAN, 0.95)
        rect(x, y + lh, w, 3 * s, CYAN, 0.16)
        if L.animations ~= false then
            local gw = w * 0.22
            local gx = x + (clock_now() * 0.28 % 1) * (w - gw)
            image("grad_hr.png", gx, y, gw / 2, lh, T.selected, 0.9)
            image("grad_h.png", gx + gw / 2, y, gw / 2, lh, T.selected, 0.9)
        end
    end
    local f = fonts.second
    local cy = y + h / 2
    local pad = L.pad * s
    if UI.afterglow then
        local index = string.format("%02d  /  %02d", view.sel_pos or 0, view.sel_count or 0)
        local pw = measure(index, fonts.small)
        local left = x + 18 * s
        local t = fit(view.page_title or "", w - 50 * s - pw, f)
        text(left, cy, t, T.subheader_text, f)
        text(x + w - 18 * s - pw, cy, index, T.position_text, fonts.small)
        if UI.scene.progress and (view.sel_count or 0) > 0 then
            rect(x, y + h - 2 * s, w, 2 * s, T.sep_line)
            rect(x, y + h - 2 * s, w * (view.sel_pos or 0) / view.sel_count, 2 * s, T.position_text)
        end
        return
    end
    local left = 0
    local ver = UI.VERSION_TEXT or ""
    if L.show_version ~= false and #ver > 0 then
        text(x + pad, cy, ver, T.version_text, f)
        left = measure(ver, f)
    end
    local pos_n = math.floor(tonumber(view.sel_pos or view.pos) or 0)
    local pos_c = math.floor(tonumber(view.sel_count or view.count) or 0)
    local pos = string.format("%d/%d", pos_n, pos_c)
    local pw = measure(pos, f)
    text(x + w - 13.5 * s - pw, cy, pos, T.position_text, f)
    -- centred in the bar; a long title is centred between the version and the position instead
    local gap_l = x + pad + left + 12 * s
    local gap_r = x + w - 13.5 * s - pw - 12 * s
    local pt = fit(view.page_title or "", math.max(30 * s, gap_r - gap_l), f)
    local ptw = measure(pt, f)
    local ptx = x + (w - ptw) / 2
    if ptx < gap_l or ptx + ptw > gap_r then
        ptx = gap_l + math.max(0, (gap_r - gap_l - ptw) / 2)
    end
    text(ptx, cy, pt, T.subheader_text, f)
end

-- Selection bar slide (v0.7 animates it between rows).
local anim = { pos = -1, key = "", t = -1 }

local function bar_slot(view: any, sel: number?): number?
    if sel == nil then
        anim.pos = -1
        return nil
    end
    local key = tostring(view.page_title) .. "|" .. tostring(view.first)
    local now = -1
    local vt = (vise :: any).time
    if type(vt) == "table" and type(vt.clock) == "function" then
        local okc, c = pcall(vt.clock)
        if okc and type(c) == "number" then
            now = c
        end
    end
    -- only a step to a row close by slides (2: over a divider line); a longer way (first <-> last row)
    -- would flash the bar over every row in between
    if UI.layout.animations == false or anim.pos < 0 or key ~= anim.key or math.abs(sel - anim.pos) > 2.05 then
        anim.pos = sel
    else
        local k = 0.35
        if now >= 0 and anim.t >= 0 then
            local dt = math.clamp(now - anim.t, 0, 0.1)
            k = 1 - math.exp(-dt * 32)
        end
        anim.pos += (sel - anim.pos) * k
        if math.abs(sel - anim.pos) < 0.06 then
            anim.pos = sel
        end
    end
    anim.key = key
    anim.t = now
    return anim.pos
end

-- What moves behind the rows of the animated looks (Christmas, Purp Drank, Hood Mode); the "how to open" box
-- has the same behind its text. tall = the height the pieces are spread over, k = share of the usual number.
local function gui_backdrop(x: number, y: number, w: number, h: number, s: number, tall: number, k: number)
    if not (UI.xmas or UI.purp or UI.hood or UI.weed) then
        return
    end
    local t = xmas_time()
    if UI.lean_mem == true then
        k *= 0.45 -- Memory & FPS Menu > Save memory, or the menu is close to its limit: fewer pieces
    end
    local function n(v: number): number
        return math.max(2, math.ceil(v * k))
    end
    if UI.xmas then
        streaks(x, y, w, h, s, n(14), 0.13, t, { 1, 0.35, 0.38 }, { 0.75, 1, 0.8 }, 3)
        snowfall(x, y, w, h, s, n(30), 0.20, t, tall)
    elseif UI.purp then
        purp_colours()
        streaks(x, y, w, h, s, n(20), 0.26, t, PURP[3], PURP[2], 1)
        smoke(x, y, w, h, n(4), 0.018, t)
        sparks(x, y, w, h, s, n(18), 0.45, t, tall)
    elseif UI.weed then
        purp_colours()
        streaks(x, y, w, h, s, n(16), 0.20, t, { 0.42, 0.70, 0.48 }, PURP[2], 3)
        smoke(x, y, w, h, n(5), 0.008, t, STEAM)
        leaves(x, y, w, h, s, n(12), 0.55, t, tall)
        if k >= 1 then
            plants(x, y, w, h, s, t)
        end
    else
        purp_colours()
        streaks(x, y, w, h, s, n(20), 0.22, t, { 0.62, 0.66, 0.74 }, PURP[2], 2)
        smoke(x, y, w, h, n(5), 0.005, t, STEAM)
        sparks(x, y, w, h, s, n(9), 0.35, t, tall)
        if k >= 1 then
            guns(x, y, w, h, s, t)
        end
    end
end

-- The colour of the look that is on: its lights, drink or pot, else the theme's selection bar.
local function gui_accent(): { number }
    if UI.xmas then
        return changing(0, xmas_time())
    elseif UI.purp or UI.hood or UI.weed then
        purp_colours()
        return PURP[3]
    end
    return T.bar
end

local function draw_rows(view: any, x: number, y: number, w: number, s: number): number
    local L = UI.layout
    local f = fonts.body
    local row_h = L.row_h * s
    local pad = (if UI.afterglow then 19 else L.pad) * s
    local rows = view.rows or {}
    local n = #rows
    local list_h = math.max(1, n) * row_h
    rect(x, y, w, list_h, T.list_bg)
    gui_backdrop(x, y, w, list_h, s, math.max(list_h, L.max_rows * row_h), 1)
    if UI.modern and not UI.clean then
        for i = 2, n, 2 do
            rect(x, y + (i - 1) * row_h, w, row_h, T.selected, 0.035)
        end
    end
    local th = math.max(1, 1.6 * s) -- line glyph stroke
    -- selection bar (under the text)
    local sel: number? = nil
    for i, r in ipairs(rows) do
        if r.selected and r.kind ~= "separator" then
            sel = i - 1
        end
    end
    local slot = bar_slot(view, sel)
    if slot ~= nil then
        if UI.afterglow then
            local bx, by, bw = x + 8 * s, y + slot * row_h + s, w - 16 * s
            local bh, r = row_h - 2 * s, 5 * s
            if UI.scene.focus == 1 then
                grad(bx, by, bw, bh, T.bar, T.bar_end, gdir("bar"), r, r)
                local phase = (coastTime / 3.4) % 1
                local glow = 0.53 * math.sin(phase * math.pi)
                local gx = bx + r + (bw - 2 * r) * phase
                local span = math.min(44 * s, gx - bx - r, bx + bw - gx - r)
                if span > 0 then
                    image("grad_hr.png", gx - span, by, span, 1.4 * s, T.selected, glow)
                    image("grad_h.png", gx, by, span, 1.4 * s, T.selected, glow)
                end
            elseif UI.scene.focus == 2 then
                rect(bx, by, bw, bh, T.bar, nil, r)
            else
                rect(bx, by, bw, bh, T.sep_text, 0.11, r)
            end
            rect(bx, by + 5 * s, 3 * s, bh - 10 * s, T.sep_text, nil, 1.5 * s)
        else
            grad(x, y + slot * row_h, w, row_h, T.bar, T.bar_end, gdir("bar"), 0, 0)
        end
        if UI.modern and not UI.clean then
            rect(x, y + slot * row_h, 4 * s, row_h, CYAN, 1)
        end
    end
    bursts(x, y, w, list_h, s, row_h)
    for i, r in ipairs(rows) do
        local ry = y + (i - 1) * row_h
        local cy = ry + row_h / 2
        if r.kind == "separator" then
            local label = r.label or ""
            local gap = 9.75 * s
            local lth = math.max(1, 3 * s)
            if UI.afterglow then
                local title = fit(string.upper(label), w - 2 * pad - 14 * s, fonts.caption)
                local start = x + pad + measure(title, fonts.caption) + (if title == "" then 0 else 12 * s)
                text(x + pad, cy, title, T.sep_text, fonts.caption)
                rect(start, cy, x + w - pad - start, math.max(1, s), T.sep_line)
            elseif #label > 0 then
                label = fit(label, w - 2 * pad - 40 * s, f)
                local lw = measure(label, f)
                local lx = x + (w - lw) / 2
                fade_line(x + pad, lx - gap, cy, lth, T.sep_line, true)
                fade_line(lx + lw + gap, x + w - pad, cy, lth, T.sep_line, false)
                text(lx, cy, label, T.sep_text, f)
            else
                rect(x + pad, cy - lth / 2, w - 2 * pad, lth, T.sep_line)
            end
        else
            local tc = if r.disabled then T.disabled elseif r.selected then T.selected else T.option
            local vc = if r.disabled then T.disabled elseif r.selected then T.selected_value else T.value
            local right = x + w - pad
            local label_x = x + pad
            if r.icon ~= nil and L.show_row_icons ~= false then
                local icon = tostring(r.icon)
                text(x + 14.4 * s, cy, icon, if r.disabled then T.disabled else T.row_icon, f)
                label_x = x + (if UI.afterglow then 49 else 45) * s
            elseif (r.icon_img ~= nil or r.icon_dot) and L.show_row_icons ~= false then
                -- a v0.7 row icon: its picture (16.5 px at 14.4, as the v0.7 glyph), else a small dot
                local ic = if r.disabled then T.disabled else T.row_icon
                local drawn = false
                if r.icon_img ~= nil then
                    local nm = tostring(r.icon_img)
                    if UI.modern and not (UI.afterglow and UI.scene.mono) and not (T.row_icon :: any).own then -- the coloured pictures
                        local e = 22 * s
                        drawn = emoji_draw(nm, x + (if UI.afterglow then 17 else 11.5) * s, cy - e / 2, e, if r.disabled then 0.4 else 1)
                    end
                    if not drawn and EMO[nm] ~= nil and ALIAS[nm] ~= nil then
                        nm = ALIAS[nm]
                    end
                    local path = icon_paths[nm]
                    if path == nil then
                        path = ICON_DIR .. nm .. ".png"
                        icon_paths[nm] = path
                    end
                    local isz = (if UI.modern then 20 else 16.5) * s
                    if UI.icon_tints and not r.disabled and not r.selected then
                        ic = TINTS[nm] or CYAN
                    end
                    if UI.afterglow and r.selected and not r.disabled and not (ic :: any).own then ic = T.selected end
                    drawn = drawn or image(path, x + (if UI.afterglow then 18 elseif UI.modern then 12.5 else 14.4) * s, cy - isz / 2, isz, isz, ic)
                end
                if not drawn and r.icon_img ~= nil and UI.modern then
                    local e = 22 * s
                    drawn = emoji_draw(tostring(r.icon_img), x + (if UI.afterglow then 17 else 11.5) * s, cy - e / 2, e, if r.disabled then 0.4 else 1)
                end
                if not drawn then
                    local d = 6 * s
                    rect(x + 18 * s, cy - d / 2, d, d, ic, nil, d / 2)
                end
                label_x = x + (if UI.afterglow then 49 else 45) * s
            end
            local label_end = right -- where the label must stop
            local value = r.value
            if r.kind == "toggle" then
                local pw, ph = 28.5 * s, 13.5 * s
                local px = x + w - (if UI.afterglow then pad else 8.25 * s) - pw
                local c = if r.on then T.toggle_on else T.toggle_off
                if r.disabled then
                    c = T.disabled
                end
                rect(px, cy - ph / 2, pw, ph, c, nil, ph / 2)
                if UI.modern then
                    local kd = ph - 3 * s
                    local kx = if r.on then px + pw - kd - 1.5 * s else px + 1.5 * s
                    rect(kx, cy - kd / 2, kd, kd, T.selected, if r.disabled then 0.5 else 1, kd / 2)
                end
                label_end = px - 8 * s
                if value ~= nil and #value > 0 then
                    local v = fit(value, (w - 2 * pad) * 0.4, f)
                    local vw = measure(v, f)
                    text(px - 10 * s - vw, cy, v, vc, f)
                    label_end = px - 10 * s - vw - 8 * s
                end
            elseif r.kind == "slider" and r.frac ~= nil then
                local v = value or ""
                local vw = measure(v, f)
                local vcx = x + w - 32.25 * s
                local vx = vcx - vw / 2
                if vx + vw > right then
                    vx = right - vw
                end
                local tx = x + (if UI.afterglow then w * 0.53 else 193.5 * s)
                local tend = math.min(if UI.afterglow then right - 59*s else x + 328.5 * s, vx - 12 * s)
                local tw, tth = tend - tx, (if UI.afterglow then 5 else 9) * s
                if tw < 40 * s then
                    -- no room for the bar: value only
                    text(right - vw, cy, v, vc, f)
                    label_end = right - vw - 8 * s
                else
                    local ty = cy - tth / 2
                    local track = if r.selected then T.slider_track_sel else T.slider_track
                    if r.disabled then
                        track = T.disabled
                    end
                    local rim = math.max(1, math.floor(s + 0.5))
                    rect(tx + rim, ty - rim, tw, tth, T.slider_frame, nil, tth / 2) -- rim: top and right
                    rect(tx, ty, tw, tth, track, nil, tth / 2)
                    local fw = tw * math.clamp(r.frac :: number, 0, 1)
                    if fw > 0.5 and not r.disabled then
                        rect(tx, ty, math.max(fw, math.min(tth, tw)), tth, T.slider_fill, nil, tth / 2)
                    end
                    local kc = T.slider_knob
                    if kc ~= nil and (kc[4] or 0) > 0 then
                        local kd = 13.5 * s
                        rect(tx + fw - kd / 2, cy - kd / 2, kd, kd, kc, nil, kd / 2)
                    end
                    text(vx, cy, v, vc, f)
                    label_end = tx - 8 * s
                end
            elseif r.kind == "list" then
                local ac = if r.disabled then T.disabled else T.list_arrows
                local aw, ah = 6 * s, 12 * s
                local lcx = x + w - 53.25 * s -- "<" centre (1167 at 720p)
                local rcx = x + w - 24.75 * s -- ">" centre (1186 at 720p)
                chevron(lcx, cy, aw, ah, false, ac, th)
                chevron(rcx, cy, aw, ah, true, ac, th)
                local vend = lcx - (if UI.afterglow then 16 else 40.5) * s -- counter ends at 1140 (720p)
                if r.list_n ~= nil then
                    local a = tostring(r.list_i)
                    local slash = "/"
                    local b = tostring(r.list_n)
                    local bw = measure(b, f)
                    -- "1 / 11": the slash sits 2.25 px from each number (narrower than spaces)
                    local sw = measure(slash, f) + 4.5 * s
                    local aw2 = measure(a, f)
                    local cx1 = vend - bw
                    text(cx1, cy, b, vc, f)
                    text(cx1 - sw + 2.25 * s, cy, slash, if r.disabled then T.disabled else T.list_slash, f)
                    text(cx1 - sw - aw2, cy, a, vc, f)
                    local item_end = cx1 - sw - aw2 - 14.25 * s
                    local item = fit(r.list_label or "", math.max(20 * s, (item_end - label_x) * 0.6), f)
                    local iw = measure(item, f)
                    text(item_end - iw, cy, item, vc, f)
                    label_end = item_end - iw - 8 * s
                elseif value ~= nil and #value > 0 then
                    local v = fit(value, math.max(20 * s, (vend - label_x) * 0.6), f)
                    local vw = measure(v, f)
                    text(vend - vw, cy, v, vc, f)
                    label_end = vend - vw - 8 * s
                else
                    label_end = lcx - aw - 8 * s
                end
            elseif r.kind == "submenu" then
                local cw, ch = 5.25 * s, 11.25 * s
                chevron(right - cw / 2, cy, cw, ch, true, if r.disabled then T.disabled else T.menu_arrows, th)
                label_end = right - cw - 8 * s
                if value ~= nil and #value > 0 then
                    local v = fit(value, (w - 2 * pad) * 0.45, f)
                    local vw = measure(v, f)
                    text(label_end - vw, cy, v, vc, f)
                    label_end = label_end - vw - 8 * s
                end
            elseif r.kind == "action" and value == "on" then
                local sz = 12 * s
                tick(right - sz / 2, cy, sz, if r.disabled then T.disabled else T.menu_arrows, th)
                label_end = right - sz - 8 * s
            elseif value ~= nil and #value > 0 then
                local v = fit(value, (w - 2 * pad) * 0.55, f)
                local vw = measure(v, f)
                text(right - vw, cy, v, vc, f)
                label_end = right - vw - 10 * s
            end
            if type(r.swatch) == "table" then
                local a, b = (T :: any)[r.swatch[1]], (T :: any)[r.swatch[2] or r.swatch[1]]
                if a ~= nil and b ~= nil then
                    local bw, bh = 30 * s, 13 * s
                    local bx, by = label_end - bw, cy - bh / 2
                    rect(bx - 1.2 * s, by - 1.2 * s, bw + 2.4 * s, bh + 2.4 * s, { 1, 1, 1 }, 0.55, 0)
                    rect(bx, by, bw, bh, { 0.1, 0.1, 0.1 }, 1, 0)
                    for i = 0, 4 do
                        local q = i / 4
                        rect(bx + bw * i / 5, by, bw / 5, bh, { a[1] + (b[1] - a[1]) * q, a[2] + (b[2] - a[2]) * q, a[3] + (b[3] - a[3]) * q }, (a[4] or 1) + ((b[4] or 1) - (a[4] or 1)) * q, 0)
                    end
                    label_end = bx - 8 * s
                end
            end
            local label = fit(r.label or "", math.max(20 * s, label_end - label_x), f)
            if type(r.parts) == "table" and not r.disabled and label == r.label then
                local px = label_x
                for _, q in ipairs(r.parts) do
                    text(px, cy, q[1], q[2] or tc, f)
                    px += measure(q[1], f)
                end
            else
                text(label_x, cy, label, tc, f)
            end
        end
    end
    -- scrollbar
    local count = view.count or 0
    if L.show_scrollbar ~= false and count > n and n > 0 then
        local sw = math.max(2, (if UI.afterglow then 2.5 else 4.5) * s)
        local track_x = x + w - sw
        rect(track_x, y + 2 * s, sw, list_h - 4 * s, T.scroll_track, nil, sw / 2)
        local thumb_h = math.max(12 * s, (list_h - 4 * s) * n / count)
        local first = (view.first or 1) - 1
        local max_first = math.max(1, count - n)
        local thumb_y = y + 2 * s + (list_h - 4 * s - thumb_h) * math.clamp(first / max_first, 0, 1)
        rect(track_x, thumb_y, sw, thumb_h, T.scroll_thumb, nil, sw / 2)
    end
    return list_h
end

-- Text whose colours run through the rainbow, one colour per letter.
UI.rainbow_footer = true
-- The colour of letter i of n in the footer's rainbow (0 and n + 1: the hearts beside it).
local function rainbow(i: number, n: number): { number }
    local shift = if UI.layout.animations ~= false then clock_now() * 0.22 else 0
    local h = (i / n * 0.9 - shift) % 1 * 6
    -- bright pastel-free colours: the weakest channel stays at 0.25 so they read on dark
    local function chan(o: number): number
        local q = (h + o) % 6
        return 0.25 + 0.75 * math.clamp(math.abs(q - 3) - 1, 0, 1)
    end
    return { chan(0), chan(4), chan(2), 1 }
end

local function rainbow_text(x: number, cy: number, t: string, f: Font?, s: number)
    for i = 1, #t do
        local ch = string.sub(t, i, i)
        if ch ~= " " then
            local cx = x + (if i > 1 then measure(string.sub(t, 1, i - 1), f) else 0)
            if f ~= nil and f.vec == nil then
                text(cx + 1.2 * s, cy + 1.2 * s, ch, { 0, 0, 0, 1 }, f, 0.7)
            end
            text(cx, cy, ch, rainbow(i, #t), f)
        end
    end
end

local function draw_footer(x: number, y: number, w: number, h: number, rad: number, s: number, view: any)
    local bg = picture(2, x, y, w, h)
    if bg ~= "custom" then
        grad(x, y, w, h, T.footer_bg, T.footer_bg_end, gdir("footer_bg"), 0, rad)
    end
    if UI.afterglow then
        if UI.scene.layout == 1 then
            Deck.footer(coastDraw, view, x, y, w, h, s, UI.VERSION_TEXT, UI.scene.controls)
            return
        end
        local label = if UI.scene.controls and view.hint then view.hint else UI.FOOTER_TEXT
        local f = if UI.FONT_FOOTER == "" then fonts.small else fonts.footer
        local version = if UI.layout.show_version then UI.VERSION_TEXT else ""
        local vw = measure(version, fonts.caption)
        rect(x, y, w, s, T.sep_line)
        text(x + 18 * s, y + h / 2, fit(label, w - 48 * s - vw, f), T.footer_text, f)
        text(x + w - 18 * s - vw, y + h / 2, version, T.version_text, fonts.caption)
        return
    end
    if bg == "theme" and UI.layout.show_header_images ~= false then
        local mw = h * 536 / 51
        image("footer_palm_left_mask_2x.png", x, y, mw, h, T.footer_left)
        image("footer_palm_right_mask_2x.png", x + w - mw, y, mw, h, T.footer_right)
    end
    local k = h / 38
    local f = fonts.footer
    local t = UI.FOOTER_TEXT
    local tw = measure(t, f)
    local tx = x + (w - tw) / 2
    local own = (T.footer_text :: any).own
    if UI.rainbow_footer and not own then
        rainbow_text(tx, y + 19.8 * k, t, f, s)
    else
        text(tx, y + 19.8 * k, t, T.footer_text, f)
    end
    local hw, hh = 18.75 * k, 23.25 * k
    -- level with the text, the same gap on both sides, in the colours running through it
    local cy, gap = y + 19.8 * k, 15 * k
    local left, right = nil, nil
    if (T.heart :: any).own then
        left, right = T.heart, T.heart
    elseif own then -- they go with the text
        left, right = T.footer_text, T.footer_text
    elseif UI.rainbow_footer then
        left, right = rainbow(0, #t), rainbow(#t + 1, #t)
    end
    heart(tx - gap - hw, cy, hw, hh, left)
    heart(tx + tw + gap, cy, hw, hh, right)
end

local function draw_textbox(box: any, x: number, y: number, w: number, s: number)
    local fb = fonts.body
    local fs = fonts.small
    local pad = UI.layout.pad * s
    local th = line_height(fb)
    local sh = line_height(fs)
    local hints = wrap_lines(box.hint or "", w - 2 * pad, fs, 2)
    local field_h = th + 10 * s
    local h = 4 * s + pad + th + pad * 0.75 + field_h + pad * 0.75 + #hints * (sh + 2 * s) + pad * 0.5
    local rad = 6 * s
    rect(x, y, w, h, T.box_bg, nil, rad)
    grad(x, y, w, 4 * s, T.header_a, T.header_c, 1, 0, 0)
    local cy = y + 4 * s + pad + th / 2
    text(x + pad, cy, fit(box.label or "", w - 2 * pad, fb), T.title, fb)
    local fy = cy + th / 2 + pad * 0.75
    rect(x + pad, fy, w - 2 * pad, field_h, T.box_field, nil, 4 * s)
    local shown = (box.text or "") .. "_"
    text(x + pad + 6 * s, fy + field_h / 2, fit(shown, w - 2 * pad - 12 * s, fb), T.title, fb)
    local hy = fy + field_h + pad * 0.75 + sh / 2
    for i, l in ipairs(hints) do
        text(x + pad, hy + (i - 1) * (sh + 2 * s), l, T.hint_text, fs)
    end
end

local function draw_toasts(toasts: { any }, tx: number, ty: number, s: number, align_right: boolean, right_x: number)
    if #toasts == 0 then
        return
    end
    local f = fonts.small
    local pad = 10 * s
    local w = UI.layout.toast_w * s
    local x = if align_right then right_x - w else tx
    local y = ty
    local th = line_height(f)
    for _, t in ipairs(toasts) do
        local a = math.clamp(t.alpha or 1, 0, 1)
        local lines = wrap_lines(t.text or "", w - 2 * pad - 6 * s, f, 4)
        local h = pad * 2 + #lines * (th + 2 * s)
        rect(x, y, w, h, T.toast_bg, ((T.toast_bg or {})[4] or 1) * a, 6 * s)
        rect(x, y, 4 * s, h, T.toast_accent, a, 0)
        for i, l in ipairs(lines) do
            text(x + pad + 6 * s, y + pad + (i - 1) * (th + 2 * s) + th / 2, l, T.toast_text, f, a)
        end
        y += h + 6 * s
    end
end

-- The small "how to open" pop-up in the screen's top right corner (menu closed).
UI.HINT_TITLE = UI.TITLE_TEXT .. "  /  " .. UI.VERSION_TEXT
UI.hint_keys = nil :: string?
UI.hint_pad = nil :: { string }? -- the combo's buttons; nil on the keyboard
-- names in pictures_vec.luau: the game's own button icons
local PAD_ICON: { [string]: string } = {
    RS = "btn_r3", R3 = "btn_r3", LS = "btn_l3", L3 = "btn_l3", LB = "btn_lb", RB = "btn_rb", LT = "btn_lt", RT = "btn_rt",
    A = "btn_a", B = "btn_b", X = "btn_x", Y = "btn_y", BACK = "btn_view", VIEW = "btn_view", START = "btn_menu", MENU = "btn_menu",
    DPAD_UP = "btn_dpad_up", DPAD_DOWN = "btn_dpad_down", DPAD_LEFT = "btn_dpad_left", DPAD_RIGHT = "btn_dpad_right",
}

-- The icon names of the combo, or nil when one is missing (then the button names are written).
local function hint_icons(): { string }?
    local pad = UI.hint_pad
    if pad == nil or #pad == 0 then
        return nil
    end
    local out = {}
    for _, b in ipairs(pad) do
        local n = PAD_ICON[b]
        if n == nil or VEC[n] == nil then
            return nil
        end
        table.insert(out, n)
    end
    return out
end

local function draw_hint(vw: number, s: number)
    local f = fonts.small
    local a, b = "Press ", " to open"
    local wa, wb = measure(a, f), measure(b, f)
    local pad = 10 * s
    local th = line_height(f)
    local ih = math.floor(30 * s + 0.5) -- icon / key height
    local gap = 6 * s
    local wp = measure("+", f)
    local icons = hint_icons()
    local keys = UI.hint_keys or ""
    local wk: number
    if icons ~= nil then
        wk = #icons * ih + (#icons - 1) * (2 * gap + wp)
    else
        wk = math.max(measure(keys, f) + 16 * s, ih)
    end
    local w = math.max(measure(UI.HINT_TITLE, f), wa + wk + wb) + 2 * pad + 4 * s
    local h = th + ih + 2 * pad + 6 * s
    local x, y = vw - w - 24 * s, 24 * s
    -- the look that is on: its colour as the outline (with a soft glow outside it), its list background
    -- and what moves on it behind the text
    local ac = gui_accent()
    local oc = { ac[1], ac[2], ac[3], 1 }
    local glow = 0.75 + 0.25 * math.sin(xmas_time() * 2.2)
    local o = math.max(2, 2.5 * s)
    rect(x - o - 3 * s, y - o - 3 * s, w + 2 * o + 6 * s, h + 2 * o + 6 * s, oc, 0.26 * glow, 11 * s)
    rect(x - o, y - o, w + 2 * o, h + 2 * o, oc, 1, 8 * s)
    local bg = T.list_bg or T.toast_bg or { 0.05, 0.05, 0.07, 1 }
    rect(x, y, w, h, { bg[1], bg[2], bg[3], 1 }, nil, 6 * s)
    gui_backdrop(x + 3 * s, y + 3 * s, w - 6 * s, h - 6 * s, s, h, 0.35)
    local ink = T.option or T.toast_text
    local tx = x + 4 * s + pad
    text(tx, y + pad + th / 2, UI.HINT_TITLE, ink, f)
    local cy = y + pad + th + 6 * s + ih / 2
    text(tx, cy, a, ink, f, 0.85)
    local kx = tx + wa
    if icons ~= nil then
        for i, n in ipairs(icons) do
            if i > 1 then
                text(kx + gap, cy, "+", ink, f, 0.85)
                kx += 2 * gap + wp
            end
            vec_draw(n, kx, cy - ih / 2, ih, ih, { 1, 1, 1, 1 }, 1)
            kx += ih
        end
    else
        -- a key in the look of the game's prompts: white cap, dark letters
        rect(kx, cy - ih / 2, wk, ih, { 0.62, 0.62, 0.66, 1 }, nil, 5 * s)
        rect(kx, cy - ih / 2, wk, ih - 3 * s, { 1, 1, 1, 1 }, nil, 5 * s)
        text(kx + (wk - measure(keys, f)) / 2, cy - 1.5 * s, keys, { 0.08, 0.08, 0.1, 1 }, f)
        kx += wk
    end
    text(kx, cy, b, ink, f, 0.85)
end

----------------------------------------------------------------------------- entry

-- The first error of a draw part (kept for the debug page / log; drawing goes on).
UI.last_error = nil :: string?

local function part(name: string, ok: boolean, err: any)
    if not ok and UI.last_error == nil then
        UI.last_error = name .. ": " .. tostring(err)
    end
end

-- Paints the menu (when view.open) and the toasts. Render thread only. Never raises: each
-- part runs in its own pcall, so a failing part leaves the others on screen.
-- The picture box beside the menu (car spawner): view.car = { name, data = buffer }.
-- data: a 402 x 200 picture. 40 backdrop rows of 9 colours (27 bytes), then 10 bytes
-- per strip: x (2), y, h, w (2) and the 565 colours at its left and right end.
-- Drawn from its own HUD callback (leonida_menu.luau), so it has its own time budget.
UI.show_car_pictures = true
local menu_box = { x = 0, y = 0, w = 0, s = 1, frame = -1 }

function UI.draw_car(car: any)
    if type(car) ~= "table" or not UI.show_car_pictures or menu_box.frame ~= frame_no then
        return
    end
    local s = menu_box.s
    local w, bar = 402 * s, 32 * s
    local h = w * 200 / 402
    local x = menu_box.x - w - 14 * s
    if x < 0 then
        x = menu_box.x + menu_box.w + 14 * s
    end
    local floor = math.floor
    x = floor(x)
    local ox, oa = opening.dx, opening.a -- it comes in together with the menu
    local y = floor(menu_box.y)
    rect(x, y, w, bar, T.header_a, 1)
    text(x + 11 * s, y + bar / 2, tostring(car.name), T.title, fonts.body)
    y = floor(y + bar)
    local d = car.data
    if d == nil then
        rect(x, y, w, 40 * s, T.help_bg)
        text(x + 11 * s, y + 20 * s, "No picture of this one", T.hint_text, fonts.option)
        return
    end
    local u8, u16, grad, plain = buffer.readu8, buffer.readu16, vise.ui.draw_rect_gradient, vise.ui.draw_rect
    local kx, ky = w / 402, h / 200
    for i = 0, 39 do
        local y0, y1 = floor(y + i * 5 * ky), floor(y + (i * 5 + 5) * ky)
        for k = 0, 7 do
            local o = i * 27 + k * 3
            local x0, x1 = floor(x + w * k / 8), floor(x + w * (k + 1) / 8)
            local r, g, b = u8(d, o) / 255, u8(d, o + 1) / 255, u8(d, o + 2) / 255
            if not grad(x0 + ox, y0, x1 - x0, y1 - y0, r, g, b, oa, u8(d, o + 3) / 255, u8(d, o + 4) / 255, u8(d, o + 5) / 255, oa, 0) then
                plain(x0 + ox, y0, x1 - x0, y1 - y0, r, g, b, oa, 0)
            end
        end
    end
    for i = 1080, buffer.len(d) - 10, 10 do
        local gx, gy = u16(d, i), u8(d, i + 2)
        local x0, y0 = floor(x + gx * kx), floor(y + gy * ky)
        local x1, y1 = floor(x + (gx + u16(d, i + 4)) * kx), floor(y + (gy + u8(d, i + 3)) * ky)
        local a, b = u16(d, i + 6), u16(d, i + 8)
        local r, g, bl = a // 2048 / 31, a // 32 % 64 / 63, a % 32 / 31
        if a == b then
            plain(x0 + ox, y0, x1 - x0, y1 - y0, r, g, bl, oa, 0)
        elseif not grad(x0 + ox, y0, x1 - x0, y1 - y0, r, g, bl, oa, b // 2048 / 31, b // 32 % 64 / 63, b % 32 / 31, oa, 0) then
            plain(x0 + ox, y0, x1 - x0, y1 - y0, r, g, bl, oa, 0)
        end
    end
end

----------------------------------------------------------------------------- colour effects

-- Settings > Theme > Colors: the parts with a colour of their own. Each: keys = the theme colours it sets,
-- c = { f = effect, s / e = first / second colour (0..255, [4] = opacity 0..100), v = speed 1..10 }.
local FLASH = { { 1, 0.15, 0.15 }, { 1, 0.55, 0.1 }, { 1, 0.92, 0.2 }, { 0.2, 1, 0.35 }, { 0.2, 0.9, 1 }, { 0.25, 0.4, 1 }, { 0.7, 0.25, 1 }, { 1, 0.3, 0.75 } }
local XMAS3 = { { 0.95, 0.1, 0.12 }, { 0.1, 0.8, 0.25 }, { 1, 0.82, 0.25 } }

-- Colour of effect f at time t. second = the far end of a gradient. Returns r, g, b, opacity.
local function fx_colour(f: number, t: number, a: { number }, b: { number }, second: boolean, wide: boolean): (number, number, number, number)
    local at = if second then 1 else 0
    if f == 2 or f == 3 or f == 9 then -- flashing kinds: at most 3 changes a second
        local n = math.floor(t)
        if f == 2 then
            local c = FLASH[(n + at) % #FLASH + 1]
            return c[1], c[2], c[3], 1
        elseif f == 3 then
            local c = if (n + at) % 2 == 0 then a else b
            return c[1], c[2], c[3], 1
        end
        if (n + at) % 2 == 0 then
            return 1, 0.1, 0.15, 1
        end
        return 0.12, 0.3, 1, 1
    elseif f == 4 or f == 8 then
        local r, g, bl = hue(t * (if f == 4 then 0.07 else -0.2) + at * (if f == 4 then 0.1 else 0.45))
        return r, g, bl, 1
    elseif f == 5 then
        local k = 0.5 - 0.5 * math.cos(t * 1.4 + at * 3.14159)
        return a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k, 1
    end
    local c = if second and wide then b else a
    if f == 6 then
        return c[1], c[2], c[3], 0.55 + 0.45 * math.cos(t * 1.8)
    elseif f == 7 then
        local k = 0.7 + 0.3 * math.cos(t * 2.6)
        return c[1] * k, c[2] * k, c[3] * k, 1
    elseif f == 10 then
        local p = t * 0.7 + at
        local n = math.floor(p)
        local k = math.clamp((p - n) * 3 - 2, 0, 1)
        local x, y = XMAS3[n % 3 + 1], XMAS3[(n + 1) % 3 + 1]
        return x[1] + (y[1] - x[1]) * k, x[2] + (y[2] - x[2]) * k, x[3] + (y[3] - x[3]) * k, 1
    elseif f == 11 then
        local k = 0.5 + 0.25 * math.sin(t * 3.1 + at * 2) + 0.25 * math.sin(t * 5.3 + at)
        return 1, 0.18 + 0.55 * k, 0.04 + 0.12 * k, 1
    elseif f == 12 then
        local k = 0.5 + 0.5 * math.sin(t * 1.1 + at * 1.6)
        return 0.48 + 0.48 * k, 0.14 + 0.28 * k, 0.95 - 0.05 * k, 1
    end
    return c[1], c[2], c[3], 1
end

UI.fx = {} :: { any }
UI.fx_base = {} :: { [string]: { number } } -- the theme's colours under the effects
local fx_out: { [string]: any } = {}
local fa, fb = { 1, 1, 1 }, { 1, 1, 1 }
local function fx_step()
    local now = xmas_time()
    table.clear(UI.fx_base)
    UI.fx_count = #UI.fx
    for _, e in ipairs(UI.fx) do
        local c = e.c
        for o = 1, 3 do
            fa[o], fb[o] = c.s[o] / 255, c.e[o] / 255
        end
        local f = c.f
        local t = now * 2 ^ ((c.v - 5) / 2.5)
        if f == 2 or f == 3 or f == 9 then
            t = now * math.min(3, 1.5 * 2 ^ ((c.v - 5) / 2.5))
        end
        local opacity = c.s[4] / 100
        for i, k in ipairs(e.keys) do
            local out = fx_out[k]
            if out == nil then
                out = { 1, 1, 1, 1, own = true }
                fx_out[k] = out
            end
            local r, g, b, a = fx_colour(f, t, fa, fb, e.grad and i == 2, e.grad)
            if e.text and f == 6 then
                a = 0.2 + 0.8 * a
            end
            out[1], out[2], out[3], out[4] = r, g, b, a * opacity
            out.wave = if f == 8 then t * 0.2 else nil
            UI.fx_base[k] = e.base[k]
            ;(T :: any)[k] = out
        end
    end
end

function UI.draw(view: any, toasts: { any })
    frame_no += 1
    UI.last_slow = nil
    if type(view) ~= "table" then
        return
    end
    if type(toasts) ~= "table" then
        toasts = {}
    end
    -- last frame's count decides how much text the picked font may draw in this one
    local all = load_.used + (if load_.lean >= 1 then load_.small else 0) + (if load_.lean >= 2 then load_.body else 0)
    load_.lean = if all <= LOAD_MAX then 0 elseif all - load_.small <= LOAD_MAX then 1 else 2
    load_.used, load_.body, load_.small = 0, 0, 0
    if UI.probe_pictures then pcall(UI.probe_pictures) end
    local shown = opening_step(view.open == true)
    local hint = not shown and UI.layout.show_hint ~= false and UI.hint_keys ~= nil
    local idle = not shown and #toasts == 0 and not hint
    if idle and (frame_no < PRELOAD_FONTS_AT or (preload.done and fonts.key.s > 0)) then
        return -- nothing to draw and nothing left to preload
    end
    local ok_v, vw, vh = pcall(vise.ui.viewport_size)
    if not ok_v or type(vw) ~= "number" or type(vh) ~= "number" then
        return
    end
    -- zero (offline / minimised), NaN or absurd viewports draw nothing
    if not (vw >= 320 and vh >= 200 and vw <= 65536 and vh <= 65536) then
        return
    end
    local L = UI.layout
    local s = math.clamp(vh / 1080, 0.4, 3.0) * math.clamp(tonumber(view.scale) or L.scale, 0.5, 2) * MENU_ZOOM
    -- Reserve a stable full page of rows so scrolling and changing help text
    -- never resize the menu. Fit high zoom / tall layouts inside the viewport.
    local overUnits = if (UI.hood or UI.weed) and L.show_header_images then HOOD_TOP * L.w / HOOD_W else 0
    local topSpace = if overUnits > 0 then overUnits + 34 else 0
    local wide = UI.afterglow and UI.scene.layout == 1
    local home = wide and view.grid
    local panelWidth = L.w + (if wide then 292 else 0)
    local header = if wide then math.min(198, L.header_h * 1.61) else L.header_h
    local body = if wide then math.max(368,L.sub_h + L.row_h * L.max_rows) else L.sub_h + L.row_h * L.max_rows
    local pageHeight = header + body + (if L.show_footer then L.footer_h else 0)
        + (if view.banner and #view.banner > 0 then L.row_h else 0)
        + (if wide then 0 else 100) + (if view.textbox then 165 else 0)
    s = math.min(s, vw / panelWidth, vh / (pageHeight + topSpace))
    if UI.afterglow and shown then
        local now = clock_now()
        if coastClock and L.animations then
            coastTime += math.clamp(now - coastClock, 0, 0.1) * UI.scene.speed / 100
        end
        coastClock = now
    end
    local kh = math.clamp((tonumber(L.header_h) or 87) / 87, 0.5, 3)
    part("fonts", pcall(load_fonts, s, kh))
    -- one background picture load every other frame (not in a frame that just loaded fonts)
    if not preload.done and frame_no >= PRELOAD_ART_AT and frame_no % 2 == 0 and UI.last_slow == nil then
        part("preload", pcall(preload_step))
    end
    if idle then
        return
    end
    part("colour effects", pcall(fx_step))
    -- panel position (1080p units, anchored to a screen side; same look at any height)
    local sw, sh = vw / s, vh / s
    local pw = math.clamp(panelWidth, 100, 2000)
    local ox, oy = tonumber(L.offset_x) or 0, tonumber(L.offset_y) or 0
    local a = L.anchor or 1
    local px: number
    if a == 2 then
        px = (sw - pw) / 2 + ox
    elseif a == 3 then
        px = (tonumber(L.margin_x) or 116) + ox
    else
        px = sw - pw - (tonumber(L.margin_x) or 116) + ox
    end
    px = math.clamp(px, 0, math.max(0, sw - pw))
    local py = math.clamp((tonumber(L.top) or 182) + oy, 0, math.max(0, sh - pageHeight))
    local x, y, w = px * s, py * s, pw * s
    local rad = math.max(0, (tonumber(L.radius) or 8) * 0.75 * s)
    -- Hood Mode stands on the header: the menu moves down when there is no room for it
    local over = if (UI.hood or UI.weed) and L.show_header_images ~= false then HOOD_TOP * w / HOOD_W else 0
    if over > 0 then
        y = math.max(y, over + 34 * s)
    end

    -- toasts: beside the open menu, at its place when it is closed
    if #toasts > 0 then
        local tw = (tonumber(L.toast_w) or 380) * s
        if not shown then
            part("toasts", pcall(draw_toasts, toasts, x, y, s, true, x + w))
        elseif a == 3 then
            part("toasts", pcall(draw_toasts, toasts, x + w + 16 * s, y, s, false, 0))
        else
            part("toasts", pcall(draw_toasts, toasts, math.max(8 * s, x - tw - 16 * s), y, s, false, 0))
        end
    end
    if not shown then
        if hint then
            part("hint", pcall(draw_hint, vw, s))
        end
        return
    end

    menu_box.x, menu_box.y, menu_box.w, menu_box.s, menu_box.frame = x, y, w, s, frame_no
    opening_apply(s, a == 3)
    local hh = header * s
    part("reaction", pcall(react_step, view))
    if over > 0 then
        part("scene", pcall(if UI.weed then weed_scene else hood_scene, x, y, w / HOOD_W))
    end
    part("header", pcall(draw_header, x, y, w, hh, if over > 0 then 0 else rad, s, tostring(view.title or UI.TITLE_TEXT)))
    part("mode sign", pcall(mode_sign, x, y - over, w, s))
    y += hh
    local subh = (tonumber(L.sub_h) or 32) * s
    if not wide then
        part("2nd header", pcall(draw_subheader, view, x, y, w, subh, s))
        y += subh
    end
    local row_h = (tonumber(L.row_h) or 32) * s
    -- status banner when the menu cannot act (NO PLAYER, LOADING ...)
    local banner = view.banner
    if type(banner) == "string" and #banner > 0 then
        part("banner", pcall(function()
            rect(x, y, w, row_h, T.banner_bg)
            local fb = fonts.body
            local b = fit(banner, w - 2 * L.pad * s, fb)
            local bw = measure(b, fb)
            text(x + (w - bw) / 2, y + row_h / 2, b, T.banner_text, fb)
        end))
        y += row_h
    end
    if home then
        part("directory", pcall(Deck.home, coastDraw, view, x, y, w, body*s, s, coastTime, clock_now(), UI))
        y += body*s
    elseif wide then
        local side = 231*s
        local rx, rw = x + side, w - side
        part("context", pcall(Deck.side, coastDraw, view, x, y, side, body*s, s, coastTime, clock_now(), UI))
        part("section", pcall(draw_subheader, view, rx, y, rw, subh, s))
        local ok, rowsH = pcall(draw_rows, view, rx, y+subh, rw, s)
        part("rows", ok, rowsH)
        if ok then rect(rx, y+subh+rowsH, rw, body*s-subh-rowsH, T.list_bg) end
        y += body*s
    else
        local ok_r, list_h = pcall(draw_rows, view, x, y, w, s)
        part("rows", ok_r, list_h)
        if ok_r and type(list_h) == "number" then
            y += list_h
        else
            y += math.max(1, if type(view.rows) == "table" then #view.rows else 1) * row_h
        end
    end
    if L.show_footer ~= false then
        local fh = (tonumber(L.footer_h) or 38) * s
        part("footer", pcall(draw_footer, x, y, w, fh, rad, s, view))
        y += fh
    end
    -- help line for the selected row / notices (press again to confirm); PC only
    local help = view.help
    if not wide and type(help) == "string" and #help > 0 then
        local ok_h, hb = pcall(function(): number
            local fs = fonts.small
            local pad = L.pad * s
            local lh = line_height(fs)
            local lines = wrap_lines(help, w - 2 * pad, fs, 3)
            local h = pad + #lines * (lh + 3 * s)
            local hy = y + 6 * s
            rect(x, hy, w, h, T.help_bg, nil, rad)
            for i, l in ipairs(lines) do
                text(x + pad, hy + pad / 2 + (i - 1) * (lh + 3 * s) + lh / 2, fit(l, w - 2 * pad, fs), T.help_text, fs)
            end
            return h + 6 * s
        end)
        part("help", ok_h, hb)
        if ok_h and type(hb) == "number" then
            y += hb
        end
    end
    if type(view.textbox) == "table" then
        part("text box", pcall(draw_textbox, view.textbox, x, y + 6 * s, w, s))
    end
end

return UI
