-- Nightwave artwork and layout. A 64 x 48 canvas per glyph, with separate
-- paths for the neon strokes. Every tile is drawn live at the user's scale.
local Deck = {}
local art = {
    self = {{32,44,6,20,6,10,12,4,23,4,32,13,41,4,52,4,58,10,58,20,32,44},
        {3,24,21,24,26,19,31,31,38,16,42,24,61,24}},
    player_model = {{21,3,12,6,2,16,11,25,17,20,17,45,47,45,47,20,53,25,62,16,52,6,43,3,39,10,32,13,25,10,21,3},
        {23,4,27,7,32,8,37,7,41,4},{17,39,47,39},{37,22,43,22,43,28,40,30,37,28,37,22}},
    stats = {{5,14,59,14,59,42,5,42,5,14},{10,9,54,9},{17,4,47,4},{13,28,16,28},{48,28,51,28},
        {32,17,32,39},{38,21,29,21,26,24,29,28,35,28,38,32,35,35,26,35}},
    wanted = {{32,3,42,8,54,6,54,23,49,34,32,45,15,34,10,23,10,6,22,8,32,3},
        {32,12,35,20,44,20,37,26,39,34,32,29,25,34,27,26,20,20,29,20,32,12}},
    vehicle = {{3,23,13,18,19,7,45,7,51,18,61,23,61,37,3,37,3,23},
        {13,18,51,18},{7,24,18,26,20,30,8,29},{57,24,46,26,44,30,56,29},
        {24,32,27,28,37,28,40,32},{6,38,6,43,16,43,16,38},{48,38,48,43,58,43,58,38}},
    teleport = {{32,40,18,21,18,12,24,5,32,3,40,5,46,12,46,21,32,40},
        {27,13,32,10,37,13,37,19,32,22,27,19,27,13},{19,32,10,34,6,38,12,42,32,45,52,42,58,38,54,34,45,32}},
    weapon = {{4,10,59,10,59,20,35,20,32,28,24,28,19,42,6,42,13,21,4,18,4,10},{13,21,35,20},{21,21,24,28},{25,11,22,16},{18,11,15,16}},
    world = {{4,30,60,30},{12,30,12,22,17,14,25,9,39,9,47,14,52,22,52,30},
        {12,36,52,36},{21,42,43,42},{11,24,53,24},{15,18,49,18}},
    spooner = {{32,3,57,15,57,34,32,46,7,34,7,15,32,3},{7,15,32,27,57,15},{32,27,32,46},{19,9,44,21,44,30}},
    bodyguards = {{28,4,36,4,42,11,41,21,36,27,28,27,23,21,22,11,28,4},{8,44,9,36,23,30,32,43,41,30,55,36,56,44},{20,13,44,13},{23,18,29,18,32,15,35,18,41,18}},
    animations = {{21,35,21,9,52,3,52,30},{21,16,52,10},{21,35,15,31,7,34,6,41,13,44,21,41,21,35},{52,30,46,26,38,29,37,36,44,39,52,36,52,30}},
    particles = {{27,3,32,18,48,23,32,28,27,44,22,28,6,23,22,18,27,3},{50,3,50,14},{44,8,56,8},{52,32,52,43},{46,37,58,37}},
    game_mods = {{4,12,60,12,60,43,4,43,4,12},{8,12,39,2},{14,21,24,21,29,26,29,33,24,38,14,38,9,33,9,26,14,21},{36,20,54,20},{36,27,54,27},{36,34,46,34}},
    xml_community = {{5,43,5,6,25,6,31,13,53,13,53,20},{5,43,13,20,60,20,52,43,5,43}},
    misc = {{4,14,19,14,24,6,40,6,45,14,60,14,60,43,4,43,4,14},{22,23,28,18,36,18,42,23,42,32,36,38,28,38,22,32,22,23},{49,20,54,20}},
    memory = {{4,8,60,8,60,37,4,37,4,8},{11,25,20,25,25,14,33,30,38,20,42,25,53,25},{32,37,32,44},{21,44,43,44}},
    settings = {{7,10,18,10},{26,10,57,10},{18,6,26,6,26,14,18,14,18,6},{7,24,40,24},{48,24,57,24},{40,20,48,20,48,28,40,28,40,20},{7,38,25,38},{33,38,57,38},{25,34,33,34,33,42,25,42,25,34}},
    debug = {{20,11,6,24,20,37},{44,11,58,24,44,37},{38,5,26,43}},
}
local hues = {
    {1,0.39,0.64}, {0.69,0.48,1}, {0.23,0.92,0.82},
    {1,0.67,0.29}, {0.34,0.73,1}, {1,0.4,0.85},
}
local white = {1,1,1}
local dark = {0.066,0.062,0.125}
local function glyph(d, id, cx, cy, k, c)
    local paths = art[id] or art.particles
    for pass = 1, 2 do
        for _, path in ipairs(paths) do
            for i = 1, #path-2, 2 do
                d.line(cx + (path[i]-32)*k, cy + (path[i+1]-24)*k,
                    cx + (path[i+2]-32)*k, cy + (path[i+3]-24)*k,
                    c, (if pass == 1 then 6 else 2.4)*k, if pass == 1 then 0.15 else 1)
            end
        end
    end
end

-- Moving perspective lines below each illustration.
local function floorGrid(d, x, y, w, h, c, t, a)
    local cx = x + w / 2
    for i = -4,4 do
        d.line(cx + i*w*0.072,y,cx + i*w*0.12,y+h,c,1,a)
    end
    for i = 0,3 do
        local p = ((i + t % 1) / 4)^2
        d.line(x,y + p*h,x+w,y + p*h,c,1,a * (1 - p))
    end
end

local function key(d, x, cy, s, name, label)
    local f = d.fonts.caption
    local w = d.measure(name,f) + 14*s
    d.rect(x,cy-10*s,w,20*s,d.T.footer_text,0.12,4*s)
    d.text(x+7*s,cy,name,d.T.footer_text,f)
    d.text(x+w+6*s,cy,label,d.T.footer_text,f)
    return x+w+22*s+d.measure(label,f)
end

function Deck.footer(d, view, x, y, w, h, s, version, controls)
    local k = view.keys
    local cy, left = y+h/2, x+20*s
    d.rect(x,y,w,s,d.T.sep_line)
    if controls and k then
        left = key(d,left,cy,s,k[1],"Select")
        left = key(d,left,cy,s,k[2],if view.grid then "Close" else "Back")
        if view.grid and view.count > 0 then
            local r = view.rows[view.pos - view.first + 1]
            key(d,left,cy,s,k[3],if r and r.pinned then "Unpin" else "Pin")
        end
    else
        d.text(left,cy,"Ported by MurdaMan",d.T.footer_text,d.fonts.footer)
    end
    d.text(x+w-20*s-d.measure(version,d.fonts.caption),cy,version,d.T.version_text,d.fonts.caption)
end

local lastKey, elapsed, lastTime = "", 0, 0
local function transition(id, now, motion)
    if lastKey ~= id then
        lastKey, elapsed = id, 0
    else
        elapsed += math.clamp(now - lastTime, 0.004, 0.05)
    end
    lastTime = now
    return if motion then 1 - math.min(1, elapsed / 0.28) else 0
end

local tabs = {"Directory", "Favorites", "Recent"}
local lastPage, pageTime, pageLast = "", 0, 0
function Deck.home(d, view, x, y, w, h, s, t, now, UI)
    local T, f = d.T, d.fonts
    local pageKey = view.tab .. ":" .. view.first
    if pageKey ~= lastPage then
        lastPage, pageTime = pageKey, 0
    else
        pageTime += math.clamp(now-pageLast,0.004,0.05)
    end
    pageLast = now
    local ease = transition(pageKey .. ":" .. view.pos, now, UI.layout.animations)
    d.rect(x,y,w,h,T.list_bg)
    local tx, cy = x+20*s, y+24*s
    tx = key(d,tx,cy,s,view.keys[4],"") - 9*s
    for i, name in ipairs(tabs) do
        local width = d.measure(name,f.small)
        d.text(tx,cy,name,if i == view.tab then T.selected else T.row_icon,f.small)
        if i == view.tab then d.rect(tx,y+42*s,width,2*s,T.sep_text) end
        tx += width+23*s
    end
    key(d,tx-7*s,cy,s,view.keys[5],"")
    if UI.scene.progress then
        local n = math.ceil(view.count / 6)
        for i=1,n do
            local active = (view.first - 1) // 6 + 1 == i
            d.rect(x+w-20*s-(n-i+1)*21*s,cy-2*s,16*s,4*s,T.scroll_thumb,if active then 1 else 0.18,2*s)
        end
    end
    local nLabel = string.format("%02d  /  %02d", view.pos, view.count)
    local margin = if UI.scene.progress then 33 + 21*math.ceil(view.count/6) else 20
    d.text(x+w-margin*s-d.measure(nLabel,f.caption),cy,nLabel,T.hint_text,f.caption)
    local gap = 12*s
    local gw, gh = (w - 40*s - 2*gap)/3, (h-122*s-gap)/2
    local start = y + 58*s
    if #view.rows == 0 then
        local msg = if view.tab == 2 then "Press " .. view.keys[3] .. " on a directory tile to pin it here." else "Open a section to see it here."
        glyph(d,if view.tab == 2 then "particles" else "xml_community",x+w/2,y+h/2-24*s,s,T.sep_text)
        d.text(x+(w-d.measure(msg,f.body))/2,y+h/2+24*s,msg,T.help_text,f.body)
    end
    for i, row in ipairs(view.rows) do
        local on = row.selected
        local a = if on then 1 - ease^3 else 0
        local arrive = if UI.layout.animations then (1-math.clamp((pageTime-(i-1)*0.022)/0.24,0,1))^3 else 0
        local bx = x + 20*s + ((i-1)%3)*(gw+gap)
        local by = start + ((i-1)//3)*(gh+gap) - 2*s*a + 10*s*arrive
        local c = if UI.scene.spectrum then hues[i] else T.sep_text
        local rad = 9*s
        if on then
            d.rect(bx-4*s,by-4*s,gw+8*s,gh+8*s,c,0.16,rad+3*s)
            d.rect(bx-2*s,by-2*s,gw+4*s,gh+4*s,c,1,rad+2*s)
        end
        d.rect(bx,by,gw,gh,dark,1,rad)
        d.rect(bx,by,gw,gh,c,0.105+0.15*a,rad)
        local cx = bx+gw/2
        local iy = by+gh*0.378+math.sin(t*2+0.47*i)*s*1.7
        if UI.scene.gridlines and not UI.lean_mem then
            floorGrid(d,bx+6*s,by+gh*0.49,gw-12*s,gh*0.24,c,if on then t*0.85 else 0,0.2+0.14*a)
        end
        if UI.layout.show_row_icons then
            glyph(d,row.target,cx,iy,s*(1+0.14*a-0.35*arrive),c)
        end
        d.text(bx+13*s,by+16*s,string.format("%02d",view.first+i-1),c,f.caption)
        if row.pinned then d.image("icons/star.png",bx+gw-30*s,by+10*s,16*s,16*s,T.selected) end
        local label = d.fit(row.label,gw-18*s,f.body)
        d.text(cx-d.measure(label,f.body)/2,by+gh*0.81,label,if on then T.selected else T.option,f.body)
        if on then
            local spot = math.sin(t*2.4)*gw*0.34
            d.rect(cx+spot-13*s,by-2*s,26*s,2*s,white,0.86,s)
        end
    end
    local help = view.help or ""
    if #help == 0 and view.count > 0 then
        help = "Press " .. view.keys[1] .. " to open the selected section."
    end
    local lines = d.wrap(help,w-52*s,f.small,2)
    local lh = d.height(f.small)+2*s
    for i, ln in ipairs(lines) do
        d.text(x+21*s,y+h-30*s+(i-(#lines+1)/2)*lh,d.fit(ln,w-44*s,f.small),T.help_text,f.small)
    end
end

-- The side panel follows the selected option, including confirmation prompts,
-- disabled reasons and value changes. It never invokes a row callback.
function Deck.side(d, view, x, y, w, h, s, t, now, UI)
    local T, f = d.T, d.fonts
    d.rect(x,y,w,h,T.help_bg)
    d.rect(x+w-s,y,s,h,T.sep_line)
    lastPage = ""
    local current = view.rows[view.pos - view.first + 1]
    local c = T.sep_text
    local ease = transition(view.page_title .. ":" .. view.pos,now,UI.layout.animations)
    local left, width = x+18*s,w-36*s
    local parent = string.upper(view.parent or "Nightwave")
    d.text(left,y+23*s,d.fit(parent,width,f.caption),c,f.caption)
    local ix,iy = x+w/2,y+83*s
    if UI.scene.gridlines then floorGrid(d,left,iy+9*s,width,28*s,c,t*0.7,0.22) end
    if current and UI.layout.show_row_icons then
        local k = s*(1-0.18*ease^2)
        if art[current.target] or not current.icon_img then
            glyph(d,current.target,ix,iy,k,c)
        else
            local side = 49*k
            if not d.image("icons/"..(d.alias[current.icon_img] or current.icon_img)..".png",ix-side/2,iy-side/2,side,side,c) then
                glyph(d,"particles",ix,iy,k,c)
            end
        end
    end
    local label = if current then current.label else view.page_title
    local cy = y+146*s
    for _, ln in ipairs(d.wrap(label,width,f.body,2)) do
        d.text(left,cy,d.fit(ln,width,f.body),T.selected,f.body)
        cy += d.height(f.body)+2*s
    end
    local lh = d.height(f.small)+3*s
    cy += 7*s
    local count = math.max(1,math.floor((y+h-cy-12*s)/lh)+1)
    for _, ln in ipairs(d.wrap(view.help or "",width,f.small,count)) do
        d.text(left,cy,d.fit(ln,width,f.small),T.help_text,f.small)
        cy += lh
    end
end

return Deck
