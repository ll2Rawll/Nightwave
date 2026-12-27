--!nonstrict
-- No Limits (PC) - section "memory": the Memory & FPS Menu (a Main Menu page, V8.2.1).
--   * How much script memory the menu uses, and a limit of your own for it. VISE gives its scripts at most
--     32 MB (vise.ini, max_memory_bytes); a script that runs out is stopped. Under your limit the menu stops
--     loading what it can do without (car pictures first) and draws its backgrounds with fewer pieces.
--   * The limit slider says what it means for the things that are switched on right now: not enough, may be
--     unstable, most likely suitable. The more animated things are on, the more the menu needs.
--   * How the game itself is doing: frame rate, stutters. A script cannot ask Windows how much memory is free,
--     so the installer writes down what the PC has (lib/leonida/pc_info.luau: RAM, graphics memory); how the
--     game copes with it is measured here, and the menu says so when it is time to lower the graphics settings.
-- No natives.

local S = {}
local L: any = nil
local UI: any = nil
local R: any = {}

local HARD_MB = 32 -- the most VISE gives its scripts
local ok_pc, PC = pcall(require, "leonida/pc_info")
if not ok_pc or type(PC) ~= "table" then
    PC = nil
end

local st = {
    n = 0, sum = 0, fps = 0, low = 0, -- frames of this second, the last second's rate, the lowest of the last 20
    secs = {} :: { number }, -- the frame rates of the last 20 s
    stut = {} :: { number }, -- when the stutters of the last minute happened
    next_warn = 90, -- no warning in the first minute and a half: the game is still loading
    told = 0,
}

local function used_mb(): number
    return gcinfo() / 1024
end

-- What the things that are on need (MB), how many animated things that is, and what they are.
local function need(): (number, number, string)
    local mb, things, what = 13, 0, {}
    if UI.xmas or UI.purp or UI.hood or UI.weed then
        mb += 2.5
        things += 1
        table.insert(what, "animated look")
    end
    if UI.layout.animations ~= false then
        mb += 0.5
        things += 1
        table.insert(what, "moving background")
    end
    local own = 0
    for _, f in ipairs({ UI.FONT_TITLE, UI.FONT_BODY, UI.FONT_SECOND, UI.FONT_FOOTER, UI.FONT_LINK }) do
        if type(f) == "string" and f ~= "" and f ~= "@art" then
            own += 1
        end
    end
    if own > 0 then
        mb += 1.5
        things += 1
        table.insert(what, "own font")
    end
    if type(UI.fx_count) == "number" and UI.fx_count > 0 then
        mb += 0.5
        things += 1
        table.insert(what, "colour effects")
    end
    if L.mem.save ~= true then
        mb += 3
        table.insert(what, "car pictures")
    end
    return mb, things, table.concat(what, ", ")
end

local function zone(limit: number): (string, number)
    local mb = need()
    if limit < mb then
        return "Not enough", 0
    elseif limit < mb + 3 then
        return "May be unstable", 1
    end
    return "Most likely suitable", 2
end

local function avg_fps(): number
    if #st.secs == 0 then
        return 0
    end
    local s = 0
    for _, v in ipairs(st.secs) do
        s += v
    end
    return s / #st.secs
end

-- 0 = fine, 1 = getting tight, 2 = struggling
local function health(): (number, string)
    local a = avg_fps()
    if #st.secs < 8 then
        return 0, "Measuring ..."
    end
    if a < 22 then
        return 2, "Struggling: lower your graphics settings"
    elseif a < 30 or #st.stut > 12 then
        return 1, "Getting tight: lower a setting or two"
    end
    return 0, "Looks stable"
end

local function tier(): string
    if PC == nil or type(PC.vram_gb) ~= "number" then
        return "mid"
    end
    return if PC.vram_gb >= 12 and (PC.ram_gb or 16) >= 32 then "high" elseif PC.vram_gb >= 8 then "mid" else "low"
end

local TIPS = {
    low = "Under 8 GB of graphics memory: 1080p with DLSS or FSR on Performance, textures Low, shadows and reflections Low, no ray tracing, traffic and people density down. Expect about 30 FPS.",
    mid = "8 GB of graphics memory: 1080p with DLSS or FSR on Quality or Balanced, textures Medium (High fills the 8 GB and the frame rate falls after a while), shadows Medium, reflections Medium, no ray tracing, frame generation on if you have it. 45 to 60 FPS.",
    high = "12 GB of graphics memory or more: 1440p with DLSS or FSR on Quality, textures High, shadows High, ray tracing Low or off, frame generation on. 60 FPS and up.",
}

function S.init(core: any)
    L = core
    UI = L.ui
    local saved = L.store_get("memLimit")
    if type(saved) == "number" and saved >= 10 and saved <= HARD_MB then
        L.mem.limit = saved
    end
    L.mem.save = L.store_get("memSave") == true
    UI.lean_mem = L.mem.save

    L.main_entry("Memory & FPS", "memory", 1550, {
        help = "How much memory the menu may use and what that means for stability, your frame rate, and advice when the game struggles.",
    })
    local p = L.page("memory", "Memory & FPS")
    p:separator("Menu memory")
    p:info({
        label = "The menu uses",
        value_text = function(): string
            return string.format("%.1f of %d MB", used_mb(), HARD_MB)
        end,
        help = "The script memory the menu uses right now. VISE gives its scripts 32 MB at most; a script that runs out is stopped until the game restarts.",
    })
    p:info({
        label = "Most so far",
        value_text = function(): string
            return string.format("%.1f MB", math.max(L.mem.peak, gcinfo()) / 1024)
        end,
        help = "The most the menu has used since it was loaded.",
    })
    R.limit = p:slider({
        label = "Menu memory limit",
        min = 10,
        max = HARD_MB,
        step = 1,
        default = 28,
        unit = " MB",
        help = "Your own limit for the menu. Close to it the menu stops loading what it can do without (car pictures first) and draws its backgrounds with fewer pieces. Lower leaves more room for other scripts; too low and parts of the menu do not load. The row below says what your choice means right now.",
        on_change = function(v: number, _r: any)
            L.mem.limit = v
            L.store_set("memLimit", v)
        end,
    })
    R.limit.value = L.mem.limit
    p:info({
        label = "This limit is",
        value_text = function(): string
            return (zone(L.mem.limit))
        end,
        help = function(_r: any): string
            local mb, things, what = need()
            local z, k = zone(L.mem.limit)
            local tail = if k == 0
                then "Parts of the menu will not load: raise the limit, or switch something off."
                elseif k == 1
                then "It works, but with little room to spare: the menu may drop car pictures and background pieces."
                else "Room to spare."
            return string.format("%s. What is on needs about %d MB (%s). %s", z, math.ceil(mb), if what == "" then "nothing extra" else what, tail)
        end,
    })
    p:info({
        label = "Suggested",
        value_text = function(): string
            local mb, things = need()
            return string.format("%d MB or more", math.min(HARD_MB, math.ceil(mb) + 4))
        end,
        help = function(_r: any): string
            local _, things, what = need()
            return string.format("For what is on now: %d animated %s (%s). It changes with what you switch on: an animated look, the moving background, your own font and colour effects each need memory.", things, if things == 1 then "thing" else "things", if what == "" then "nothing extra" else what)
        end,
    })
    p:toggle({
        label = "Save memory",
        default = L.mem.save,
        help = "The menu does without car pictures and draws its backgrounds with fewer moving pieces. For a low limit, or when other scripts need the room.",
        on_change = function(on: boolean, _r: any)
            L.mem.save = on
            UI.lean_mem = on
            L.store_set("memSave", on)
        end,
    })
    p:separator("Game")
    p:info({
        label = "Frame rate",
        value_text = function(): string
            if st.fps <= 0 then
                return "measuring"
            end
            return string.format("%d FPS (lowest %d)", math.floor(st.fps + 0.5), math.floor(st.low + 0.5))
        end,
        help = "The frames the game really works out each second. With frame generation on, your screen shows two to four times as many.",
    })
    p:info({
        label = "Stutters, last minute",
        value_text = function(): string
            return tostring(#st.stut)
        end,
        help = "Frames that took longer than a tenth of a second.",
    })
    p:info({
        label = "Your PC",
        value_text = function(): string
            if PC == nil then
                return "not recorded"
            end
            return string.format("%d GB RAM, %d GB graphics memory", PC.ram_gb or 0, PC.vram_gb or 0)
        end,
        help = if PC ~= nil
            then string.format("Written down by the installer: %s, %s.", tostring(PC.gpu or "?"), tostring(PC.cpu or "?"))
            else "The installer writes down what your PC has. Run it again to fill this in.",
    })
    p:info({
        label = "The game",
        value_text = function(): string
            local _, s = health()
            return s
        end,
        help = function(_r: any): string
            local k = health()
            if k == 0 then
                return "The game keeps its frame rate. Nothing to do."
            end
            return "The game is not keeping up. Lower the graphics settings: textures first (they fill the graphics memory), then shadows and reflections; use DLSS or FSR. If it ran well earlier and got slow over time, the graphics memory is full: save and restart the game."
        end,
    })
    R.warn = p:toggle({
        label = "Tell me when the game struggles",
        default = true,
        help = "A message when the frame rate stays under 22 FPS: lower your graphics settings, or restart the game when it got slow over time. At most once in five minutes.",
    })
    p:action({
        label = "Graphics settings for my PC",
        instant = true,
        help = "Shows the graphics settings that fit your PC (from its graphics memory).",
        on_select = function(_r: any)
            L.notify(TIPS[tier()], { seconds = 14 })
        end,
    })
end

function S.on_tick(dt: number)
    if L == nil or type(dt) ~= "number" or dt <= 0 then
        return
    end
    L.mem.peak = math.max(L.mem.peak, gcinfo())
    local now = L.time()
    if dt > 0.1 and dt < 5 then
        table.insert(st.stut, now)
    end
    while #st.stut > 0 and now - st.stut[1] > 60 do
        table.remove(st.stut, 1)
    end
    st.n += 1
    st.sum += dt
    if st.sum >= 1 then
        st.fps = st.n / st.sum
        st.n, st.sum = 0, 0
        table.insert(st.secs, st.fps)
        if #st.secs > 20 then
            table.remove(st.secs, 1)
        end
        st.low = st.fps
        for _, v in ipairs(st.secs) do
            st.low = math.min(st.low, v)
        end
        -- the warning
        if R.warn ~= nil and R.warn.value == true and now >= st.next_warn and #st.secs >= 20 and avg_fps() < 22 then
            st.next_warn = now + 300
            L.notify(string.format("The game is at %d FPS. Lower your graphics settings (textures first), or save and restart the game if it got slow over time. Memory & FPS Menu has more.", math.floor(avg_fps() + 0.5)), { seconds = 12 })
        end
        -- near your limit: the menu slims down by itself until there is room again
        UI.lean_mem = L.mem.save == true or gcinfo() > L.mem.limit * 1024 * 0.94
    end
end

return S
