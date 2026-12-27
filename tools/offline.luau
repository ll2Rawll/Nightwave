-- Runs only in the Luau CLI. sources and advance are supplied by check.py.
local cache, store, now = {}, {}, 0
local function noop() end
local function off() return false end
local vw, vh = 1920, 1080
local draw, pressed, pad, ops, peak = false, nil, nil, 0, 0
local function emit(op, ...)
    ops += 1
    if draw then print(op, ...) end
    return true
end
local function measure(s, px)
    local n = 0
    for _, cp in utf8.codes(s) do n += advance[cp] or 0.55 end
    return n * px, px * 1.2
end
local env = setmetatable({}, { __index = getfenv() })
local ready = false
env.vise = {
    hot = { take = noop, keep = noop }, on_tick = noop, on_unload = noop,
    native = { available = off, call = off }, input = {
        is_down = function(k) return pressed == k end,
        pad_connected = function() return pad ~= nil end,
        pad_is_down = function(k) return pad == k end, is_key_down = off,
    },
    storage = {
        get = function(k) return store[k] end,
        set = function(k, v) store[k] = v return true end,
        remove = function(k) store[k] = nil return true end,
        keys = function() return {} end,
    },
    memory = { read = noop },
    perf = { now_ms = function() return now * 1000 end },
    time = { clock = function() return now end },
    log = function(s)
        print("LOG", s)
        if string.find(s, "ready: 16/16") then ready = true end
    end,
    ui = {
        on_hud = noop, viewport_size = function() return vw, vh end,
        measure_text_px = measure, measure_text = function(s) return measure(s,16) end,
        draw_rect = function(...) return emit("R", ...) end,
        draw_line = function(...) return emit("L", ...) end,
        draw_text_px = function(...) return emit("T", ...) end,
        draw_image = function(...) return emit("I", ...) end,
    },
}
function env.require(key)
    if cache[key] == nil then
        assert(sources[key], "missing module " .. key)
        local fn, err = loadstring(sources[key], "=" .. key)
        assert(fn, err)
        cache[key] = setfenv(fn, env)() or true
    end
    return cache[key]
end
local function boot()
    table.clear(cache)
    ready = false
    env.require("entry")
    local L = env.require("leonida/core")
    for i = 1, 22 do L.main_tick(1/60) end
    L.input.device = "keyboard"
    L.open()
    return L
end
local L = boot()
local UI = L.ui
local original = UI.draw
local view
UI.draw = function(v) view = v end
local function tick()
    L.main_tick(1 / 60)
    L.hud()
    assert(view and view.open)
    view.banner = nil -- simulated host has no script hook
end
local function frame(name, time)
    now = time
    if name then print("FRAME", name) end
    draw = name ~= nil
    ops = 0
    original(view, {})
    peak = math.max(ops,peak)
    assert(ops > 0 and ops < 8192,ops)
    assert(not UI.last_error, UI.last_error)
    draw = false
end
tick()
print("PAGE",view.page_title,view.count, view.hint, view.help)
for _,r in ipairs(view.rows) do print("ROW", r.label, r.icon_img, r.kind, r.icon) end
for i=1,20 do frame(nil,i/60) end
frame("home",0.6)

assert(ready and UI.afterglow and view.sel_count == 18)
local function row(page, label)
    for _, r in ipairs(L.get_page(page).rows) do
        if r.label == label or r.uid == page .. ":" .. label then return r end
    end
    error("missing " .. page .. " / " .. label)
end
local function scene(label) return row("set_afterglow", label) end
local function choice(label, v)
    L.set(scene(label),v)
    tick()
end
local function selectRow(page,label)
    assert(L.select_row(row(page,label)))
    tick()
end
local function settle(name, t)
    for i=1,15 do frame(nil,t - (15-i)/60) end
    frame(name,t)
end
local function tap(k, controller)
    if controller then pad = k else pressed = k end
    tick()
    pressed, pad = nil, nil
    tick()
end
for i=1,18 do
    assert(view.pos == i and view.first == ((i-1)//6)*6+1)
    assert(L.get_page(view.rows[i-view.first+1].target))
    if i == 7 or i == 13 then settle("page"..tostring((i-1)//6+1),i/8) end
    tap("RIGHT")
end
assert(view.pos==1)
tap("UP")
assert(view.pos==16)
tap("DOWN")
assert(view.pos==1)
tap("E")
assert(view.tab==2 and view.count==0)
settle("empty",2)
tap("Q")
tap("SPACE")
assert(view.rows[1].pinned and #store._nightwavePins==1)
tap("E")
assert(view.count==1)
tap("SPACE")
assert(view.count==0)
tap("Q")
selectRow("main","Menu Settings")
tap("RETURN")
assert(L.current_page()=="settings")
selectRow("settings","Afterglow")
tap("RETURN")
assert(L.current_page()=="set_afterglow")
tick()
choice("Palette",2)
choice("Scenery",2)
selectRow("set_afterglow","Palette")
settle("lagoon",2.5)
choice("Palette",3)
choice("Scenery",3)
choice("Selection",3)
selectRow("set_afterglow","Selection")
settle("tangerine",3.4)
choice("Palette",4)
choice("Scenery",1)
choice("Selection",2)
choice("Motion speed",150)
choice("Tinted icons",false)
selectRow("set_afterglow","Motion speed")
settle("violet",4.5)
choice("Palette",5)
choice("Selection",1)
choice("Tinted icons",true)
tap("BACK")
tap("BACK")
assert(view.grid)
tap("Q")
assert(view.tab==3 and view.count==1 and view.rows[1].target=="settings")
tap("E")
selectRow("main","Vehicles")
settle("moonlight",5.6)
for i=1,24 do tick() end
tap("DPAD_LEFT",true)
assert(view.pos==4 and view.keys[1]=="Cross")
tap("X",true)
tap("RB",true)
assert(view.tab==2 and view.count==1)
tap("LB",true)
tap("DPAD_DOWN",true)
assert(view.tab==1 and view.pos==4)
tap("DPAD_RIGHT",true)
tap("X",true)
tap("RB",true)
assert(view.tab==2 and view.count==2)
settle("favorites",6.3)
tap("LB",true)
assert(view.tab==1)
local function restart(data)
    store = data
    L = boot()
    assert(ready)
    UI = L.ui
    original = UI.draw
    UI.draw = function(v) view = v end
    tick()
end
choice("Motion speed",0)
choice("Reflections",false)
scene("Signature").value="West Coast"
scene("Signature").opts.on_submit()
scene("Save settings now").opts.on_select()
assert(store._look.gui_name=="Afterglow")
restart(store)
assert(UI.scene.tag=="West Coast" and UI.scene.palette==5 and not UI.scene.water and UI.scene.speed==0)
tap("E")
assert(view.count==2)
tap("E")
assert(view.count==0)
tap("E")
choice("Menu layout",2)
assert(not view.grid and view.count==23)
settle("compact",7)
local function layout(name,v)
    L.set(row("set_layout",name),v)
end
layout("Animations",false)
layout("Blur",true)
row("set_layout","Reset layout").opts.on_select()
assert(UI.layout.animations and not UI.layout.blur)
local function testTheme(name)
    row("set_gui",name).opts.on_select()
    tick()
    assert(not UI.afterglow and not view.grid)
    layout("Animations",false)
    assert(UI.layout.animations==false)
    frame(nil,8)
    assert(UI.opening.k==1)
end
for _,name in ipairs({"Purp Drank","Christmas","Hood Mode","Weed Mode"}) do testTheme(name) end
restart({_look={v=1,gui_name="Christmas",show={true,true,true,true,true,true,false,false}}})
assert(UI.xmas and not UI.layout.animations)
restart({_look={v=1,gui=22}})
assert(UI.purp)
restart({_look={v=1,scene={palette=746,speed=-3,stars="x",tag=3,layout=-8}}})
assert(UI.scene.palette==5 and UI.scene.speed==0 and UI.scene.stars and UI.scene.tag=="" and view.grid)
for _, resolution in ipairs({{1280,720},{1920,1080},{2560,1440},{3840,2160},{3440,1440}}) do
    vw,vh = resolution[1],resolution[2]
    for _, scale in ipairs({80,100,150}) do
        layout("Menu scale",scale)
        for _,a in ipairs({1,2,3}) do
            layout("Anchor",a)
            local bottom, headX
            UI.picture = function(i,x,y,w,h,alpha)
                if i==1 then headX=x else assert(x==headX) bottom=y+h end
                assert(x>=-0.01 and y>=0 and x+w<=vw+0.01)
                return "theme"
            end
            layout("Animations",false)
            frame(nil,9)
            assert(bottom <= vh+0.01)
        end
    end
end
vw,vh=1920,1080
restart({})
layout("Animations",false)
frame("paused1",12)
frame("paused2",17)
print("CHECK","PASS",peak)

if capture then
    restart({})
    -- 15 seconds at 24 fps. Simulate actual discrete keyboard presses.
    local events = {
        [29]="SPACE", [41]="DOWN", [50]="RIGHT", [59]="SPACE",
        [70]="DOWN", [88]="DOWN", [98]="DOWN", [108]="DOWN", [121]="RETURN",
        [132]="DOWN", [149]="RETURN", [167]="RIGHT", [189]="DOWN",
        [199]="RIGHT", [217]="UP", [224]="RIGHT", [237]="RIGHT",
        [252]="DOWN", [260]="LEFT", [271]="BACK", [278]="BACK",
        [294]="E", [317]="E", [336]="E",
    }
    for i=1,360 do
        if events[i] then tap(events[i]) end
        if i==155 then assert(L.current_page()=="set_afterglow") end
        if i==205 then assert(UI.scene.palette==2 and UI.scene.scene==2) end
        if i==300 then assert(view.tab==2 and view.count==2) end
        frame(string.format("clip%03d",i),20+i/24)
    end
end
