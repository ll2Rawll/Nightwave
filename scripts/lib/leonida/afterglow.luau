-- Nightwave / Afterglow. Rendered with the same HUD primitives and art as the
-- main menu. No game calls, external assets or timers on the render thread.
local A = {}

local function rgb(n: number): { number }
    return { bit32.extract(n, 16, 8), bit32.extract(n, 8, 8), bit32.extract(n, 0, 8) }
end

-- Store palette indices in append-only order. Each scene has a separate set
-- of darks so the controls stay legible regardless of the colour of the sun.
local function palette(name, sky, horizon, sun, sea, accent, bar, shade)
    return {
        name = name, sky = rgb(sky), horizon = rgb(horizon), sun = rgb(sun),
        sea = rgb(sea), accent = rgb(accent), bar = rgb(bar), shade = rgb(shade),
    }
end
local palettes = {
    palette("Miami dusk", 0x291257, 0xFF428A, 0xFFE887, 0x412273, 0xFF92C5, 0x9C336E, 0x382550),
    palette("Lagoon", 0x052344, 0x18BBBD, 0xE7FFBF, 0x11577D, 0x67F8E1, 0x146064, 0x16334F),
    palette("Tangerine", 0x441535, 0xFF643C, 0xFFF4AE, 0x702958, 0xFFB27B, 0x9A412B, 0x452537),
    palette("Ultraviolet", 0x1E1258, 0x9547FF, 0xFFA1ED, 0x342894, 0xC8A2FF, 0x673ABC, 0x302753),
    palette("Moonlight", 0x0F1F47, 0x427FC5, 0xF3FBFF, 0x193E6E, 0x99D5FF, 0x295A93, 0x1E3050),
}
A.names = {}
for i, p in ipairs(palettes) do
    A.names[i] = p.name
    for _, key in ipairs({ "sky", "horizon", "sun", "sea" }) do
        local v = p[key]
        p[key .. "Ink"] = { v[1] / 255, v[2] / 255, v[3] / 255 }
    end
end

function A.theme(index)
    local p = palettes[index] or palettes[1]
    local accent, panel = p.accent, rgb(0x161625)
    return {
        header_a = p.sky, header_c = p.horizon, croc = rgb(0x100D28), palms = rgb(0x0B0B1C),
        title = rgb(0xFFFFFF), link = rgb(0xF3E8FF),
        subheader_bg = panel, subheader_bg_end = panel, position_text = accent,
        footer_bg = panel, footer_bg_end = panel, footer_text = rgb(0xCFCEDE), version_text = accent,
        list_bg = { 12, 12, 24, 0.97 }, option = rgb(0xF1F0F8), value = accent, disabled = rgb(0x9293A7),
        bar = p.bar, bar_end = p.shade, sep_text = accent, sep_line = { 160, 158, 204, 0.24 },
        menu_arrows = rgb(0xA4A3BA), row_icon = rgb(0xC0BFD6), list_arrows = accent,
        slider_fill = accent, slider_track = rgb(0x38384F), slider_track_sel = rgb(0x201E34),
        slider_frame = { 0, 0, 0, 0 }, slider_knob = rgb(0xFFFFFF),
        toggle_on = p.bar, toggle_off = rgb(0x4A4B62), list_slash = rgb(0xB6B5CC),
        scroll_thumb = accent, scroll_track = { 255, 255, 255, 0.07 },
        help_bg = { 16, 16, 30, 0.97 }, help_text = rgb(0xD4D3E4), hint_text = accent,
        toast_bg = panel, toast_accent = accent, box_bg = panel,
    }
end

-- Coordinates use the actual header, including short and extra-wide layouts.
-- The sky and water use a fixed budget independent of resolution and elapsed time.
function A.scene(d, T, opts, x, y, w, h, rad, t, lean)
    local rect, line, grad = d.rect, d.line, d.grad
    local p = palettes[opts.palette] or palettes[1]
    local unit = math.min(h / 87, w / 402)
    rad = math.min(rad,h*0.3)
    local shore, cx = y + h * 0.75, x + w * 0.745
    grad(x, y, w, h * 0.75, T.header_a, T.header_c, 2, rad, 0)
    grad(x, shore, w, h * 0.25, p.seaInk, T.croc, 2, 0, 0)
    if opts.stars and not lean then
        for i = 1, 26 do
            local sx = x + w * (0.04 + (i * 0.38197 % 1) * 0.91)
            local sy = y + h * (0.06 + (i * 0.173 % 1) * 0.36)
            local glow = 0.55 + 0.34 * math.sin(i * 19 + t * 2)
            rect(sx, sy, unit * 1.3, unit * 1.3, T.title, glow)
            if i % 6 == 0 then
                line(sx, sy - 2 * unit, sx, sy + 3 * unit, T.title, unit, glow)
                line(sx - 2 * unit, sy, sx + 3 * unit, sy, T.title, unit, glow)
            end
        end
        local phase = (t % 4.8) / 1.25
        if phase < 1 then
            local sx = x + w * (0.69 - 0.22 * phase)
            local sy = y + h * (0.09 + 0.41 * phase)
            for i = 0, 6 do
                local dx, dy = w * 0.01, h * 0.0186
                line(sx + dx * i, sy - dy * i, sx + dx * (i + 1), sy - dy * (i + 1),
                    T.title, unit, (1 - i / 7) * math.sin(phase * math.pi))
            end
        end
    end
    -- Sliced sun. Fixed stripe count keeps the edges stable on a resize.
    local r = unit * 27
    local cy = shore - r * (0.59 + 0.09 * math.sin(t * 0.86))
    for i = 1, 5 do
        local a = r * (1 + i * 0.124)
        rect(cx - a, cy - a, 2 * a, 2 * a, p.sunInk, 0.045, a)
    end
    for i = 0, 43 do
        local v = (i + 0.5) / 27 - 1
        local sy = cy + (i - 27) * unit
        if sy < shore and (i < 19 or i % 5 < (if i < 30 then 4 else 3)) then
            local dx = r * math.sqrt(1 - v * v)
            rect(cx - dx, sy, 2 * dx, math.min(unit + 0.35, shore - sy), p.sunInk, 1 - (i / 44)^2 * 0.63)
        end
    end
    -- Distant towers, then the lit waterfront. Keep a gap for the sun.
    if opts.scene ~= 3 then
        for i = 0, 36 do
            local bx = x + w * (0.32 + i * 0.018)
            local bw = 0.022 * w
            local bh = (4 + (i * 17) % 12) * unit
            if math.abs(bx - cx) < w * 0.085 then bh *= 0.24 end
            rect(bx, shore - bh, bw, bh, p.skyInk, 0.48)
        end
        for i = 0, 23 do
            local bx = x + w * (0.335 + i * 0.027)
            local bw = 0.028 * w
            local bh = (5 + (i * 13) % 23) * unit
            if i == 9 then bh = 38 * unit elseif i == 20 then bh = 32 * unit end
            if math.abs(bx + bw / 2 - cx) < w * 0.09 then bh *= 0.12 end
            local by = shore - bh
            rect(bx, by, bw, bh, T.croc)
            if bh > 24 * unit then
                rect(bx + bw * 0.2, by - 3 * unit, bw * 0.6, 3 * unit, T.croc)
                rect(bx + bw / 2, by - 9 * unit, unit, 7 * unit, T.croc)
                rect(bx + bw / 2, by - 9 * unit, unit, unit, T.title, 0.62 + 0.36 * math.sin(t * 3))
            end
            if not lean then
                for j = 1, math.floor(bh / (5 * unit)) do
                    local wx = bx + bw * (0.15 + ((j * 7 + i) % 3) * 0.24)
                    rect(wx, by + j * 4 * unit, 1.7 * unit, unit, T.sep_text, 0.42 + 0.3 * math.sin(i + j + t))
                end
            end
        end
    end
    rect(x, shore, w, unit, T.croc)
    if opts.water then
        for i = 1, (if lean then 9 else 26) do
            local depth = (i * 0.618) % 1
            local dx = (i * 29 % 47 - 23) * (1 - depth * 0.6) + math.sin(i + t * 2.2) * 5
            local length = (7 + 6 * math.sin(i + t * 1.9)) * unit
            rect(cx + dx * unit - length / 2, shore + h * (0.018 + depth * 0.207),
                length, unit, p.sunInk, (1 - depth * 0.7) * 0.74)
        end
    end
    if opts.scene == 1 then
        local ph = math.min(h * 0.98, w * 0.256)
        d.image("palms_vice.png", x + w - ph * 130 / 87, y + h - ph, ph * 130 / 87, ph, T.palms)
    end
    -- Fade into a dark field for the wordmark without covering the sunset.
    local fade = math.floor(x + w * 0.39 + 0.5) - x
    rect(x, y, 2*rad, 2*rad, T.croc, 0.85, rad)
    rect(x + rad, y, fade-rad, rad, T.croc, 0.85)
    rect(x, y + rad, fade, h-rad, T.croc, 0.85)
    if not d.image("grad_h.png", x + fade, y, 0.285*w, h, T.croc, 0.84) then
        for i=0,15 do
            local width = 0.285*w / 16
            rect(x + fade + width*i, y, width+0.3, h, T.croc, 0.84 * (1 - i/16))
        end
    end
    rect(x, y + h - unit, w, unit, T.sep_text, 0.72)
end

-- Original slanted display lettering. Each path is one continuous stroke.
-- This works on the text-only overlay too, with no font or PNG upload.
local letters = {
    {0,16, 0,0, 12,16, 12,0},
    {18,0, 18,16},
    {36,0, 27,0, 24,3, 24,13, 27,16, 36,16, 36,9, 31,9},
    {42,0, 42,16}, {42,8, 54,8}, {54,0, 54,16},
    {59,0, 73,0}, {66,0, 66,16},
    {77,0, 80,16, 86,6, 92,16, 95,0},
    {97,16, 104,0, 111,16}, {100,11, 108,11},
    {112,0, 119,16, 126,0},
    {143,0, 131,0, 131,16, 143,16}, {131,8, 141,8},
}

function A.wordmark(line, x, cy, width, ink, accent)
    local k = width / 151
    local function stroke(a, b, c, e, tint)
        line(x + (a + 5 - b * 0.23) * k, cy + (b - 8) * k,
            x + (c + 5 - e * 0.23) * k, cy + (e - 8) * k, tint, 3.35 * k)
    end
    for i, path in ipairs(letters) do
        for j = 1, #path - 2, 2 do
            local a, b, c, e = path[j], path[j+1], path[j+2], path[j+3]
            stroke(a, b, c, e, if i <= 8 then ink else accent)
        end
    end
end

return A
