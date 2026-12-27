-- Leonida Menu (PC) - pictures for the rows that carry no icon of their own (PC addition, v0.7.1-pc.1).
-- The picture is picked from the words of the row's label, then of its page's title. First match wins,
-- so special words stand above general ones. Pictures: scripts\lib\leonida\art\icons\<name>.png.
-- A rule word matches at the start of a word (" car" matches "Cars", not "Scar").

local M = {}

-- Emoji names with no plain picture: what the older one-colour looks draw instead.
M.ALIAS = {
    devil = "skull", zombie = "skull", ghost = "eye", ufo = "plane", money = "chest", bank = "chest", rocket = "meteor",
    siren = "shield", beer = "cocktail", dancer = "person", alien = "person", robot = "computer", angel = "heart",
    crown = "star", sword = "pistol", parachute = "plane", jump = "shoe", run = "shoe", swim = "droplet", bike = "car",
    heli = "plane", dog = "paw", cow = "paw", phone = "computer", save = "computer", rainbow = "spray", tornado = "umbrella",
    cloud = "umbrella", wave = "droplet", fire_truck = "droplet", handshake = "two_people", brain = "bolt", magnet = "bolt",
    laser = "crosshair", globe = "map", theater = "person", headphones = "note", party = "star", sleep = "moon", boom = "bomb",
    medal = "star", palm = "leaf",
}

-- Rows whose picture is fixed by their exact label (before their icon hash).
M.EXACT = {
    ["World Menu"] = "globe", ["Object Spooner Menu"] = "boxes", ["Bodyguard Menu"] = "badge", ["Wanted Level Menu"] = "siren",
    ["Player Model Menu"] = "theater", ["Self Menu"] = "person", ["Animations Menu"] = "dancer", ["Settings Menu"] = "gear",
    ["Debug Menu"] = "wrench", ["Misc Menu"] = "toolbox", ["Game Mods Menu"] = "joystick",
}

local RULES: { { any } } = {
    { "zombie", "zombie" },
    { "devil", "chaos", "riot", "purge", "massacre", "pinball", "become nearest", "drunk mode", "possess", "hulk" },
    { "angel", "god mode", "invincib", "full heal" },
    { "ghost", "ghost", "invisib", "see through", "clip" },
    { "ufo", "ufo", "abduction" },
    { "bank", "bank" },
    { "money", "cash" },
    { "rocket", "rocket", "launch", "jetpack", "superman" },
    { "siren", "wanted", "police", "cops", "crimes" },
    { "parachute", "parachute", "sky drop" },
    { "magnet", "magnet", "black hole", "gravity" },
    { "brain", "psycho", "smash" },
    { "jump", "jump", "super jump", "bouncy" },
    { "run", "run speed", "super run", "walk", "movement" },
    { "swim", "swim", "breath" },
    { "wave", "water", "wave" },
    { "fire_truck", "fuel" },
    { "rainbow", "rainbow", "color", "colour", "theme", "palette" },
    { "cloud", "weather", "fog", "haze" },
    { "tornado", "wind", "storm", "lightning" },
    { "globe", "world", "language" },
    { "dancer", "anim", "scenario" },
    { "headphones", "radio on foot" },
    { "party", "firework", "fun" },
    { "save", "save", "saved", "preset" },
    { "laser", "laser", "headlight", "lamp" },
    { "cow", "cattle", "raining animals" },
    { "dog", "dog", "pet" },
    { "handshake", "relationship", "companion", "partner" },
    { "theater", "player model", "model changer", "disguise", "character" },
    { "crown", "max out" },
    { "medal", "stats", "stat" },
    { "beer", "drinks" },
    { "robot", "auto drive", "engine test", "plugin", "patches" },
    { "sleep", "sleep" },
    { "phone", "phone", "notification" },
    { "trash", "delete", "remove", "clear", "destroy", "empty", "disband", "dismiss" },
    { "wrench", "repair", "fix", "customize", "handling", "max out", "debug", "engine test" },
    { "clock", "hour", "minute", "time", "clock", "slow", "repeat every", "chaos every" },
    { "skull", "zombie", "kill", "suicide", "dead", "death", "massacre", "chaos", "riot", "purge", "explode myself", "attackers" },
    { "bomb", "expl", "nuke", "airstrike", "grenade", "firework", "bomb", "emp", "blackout", "smash" },
    { "meteor", "meteor", "black hole", "ufo", "space", "launch", "sky drop", "raining" },
    { "flame", "fire", "burn", "ghost rider", "flame", "exhaust", "boost", "nitro" },
    { "crosshair", "aim", "crosshair", "triggerbot", "laser", "target", "shoot", "snap line" },
    { "bullets", "bullet", "ammo", "reload", "recoil", "one shot", "one hit" },
    { "pistol", "weapon", "gun", "rapid", "melee", "loadout", "arm nearby", "rocket", "muzzle" },
    { "shield", "bodyguard", "guard", "god", "invincib", "armour", "protect", "police", "incognito", "forcefield", "seatbelt", "hulk" },
    { "star", "wanted", "favo", "star" },
    { "burger", "food", "hunger", "burger" },
    { "cocktail", "drink", "drunk", "thirst" },
    { "chest", "consumable", "inventory", "stash", "bag", "cash", "safe", "carry", "all objects", "secrets" },
    { "health", "health", "heal", "medical", "revive", "blood", "damage", "pain", "ouch" },
    { "person", "naked", "undress" },
    { "shoe", "walk", "run", "jump", "step", "shoe", "movement", "ragdoll", "stamina", "dash", "follow me", "clip" },
    { "plane", "fly", "flight", "flying", "air", "jetpack", "superman", "carpet", "parachute", "ufo" },
    { "droplet", "water", "wave", "swim", "breath", "sweat", "wet", "wash", "clean", "dirt", "fuel", "sink", "anchor", "waves" },
    { "umbrella", "weather", "rain", "storm", "lightning", "fog", "haze", "wind", "cloud" },
    { "snowflake", "snow", "freeze", "frozen" },
    { "moon", "night", "blur", "vignette", "dark" },
    { "sun", "sky", "light", "glow", "neon", "aura", "indicator", "lamp", "blend", "brightness" },
    { "wheel", "wheel", "tyre", "stance", "rim", "burst" },
    { "steering", "drive", "driving", "driver", "chauffeur", "speed", "traffic", "seat", "hydraulics", "stunt", "trick", "r1", "r2" },
    { "trailer", "trailer", "towing", "convoy" },
    { "garage", "personal vehicle", "saved vehicle", "garage" },
    { "car", "car", "cars", "vehicle", "engine", "door", "window", "lift", "neon", "spawn customized", "spawn inside", "plate", "horn" },
    { "paw", "animal", "pet", "dog", "cattle", "creature" },
    { "hanger", "outfit", "cloth", "wardrobe", "worn", "disguise", "wear", "dress", "accessor", "tattoo" },
    { "spray", "paint", "colo", "theme", "palette", "red", "green", "blue", "rainbow", "design", "style", "texture" },
    { "lipstick", "face", "skin", "hair", "makeup" },
    { "note", "radio", "song", "music", "station", "track", "playlist", "audio" },
    { "speaker", "sound", "volume", "mute", "noise", "voice" },
    { "tv", "tv", "channel", "airplay", "video", "overlay", "player on", "nightwave player" },
    { "play", "play", "anim", "scenario", "clip", "mission", "replay", "shuffle", "skip", "forward 30", "next", "previous", "stop" },
    { "camera", "camera", "cam", "view", "fov", "first person", "picture", "image", "photo", "zoom", "orbit", "preview" },
    { "eye", "visible", "invisib", "esp", "vision", "show", "see", "look", "transparen", "alpha", "names", "inspector" },
    { "pin", "teleport", "waypoint", "location", "position", "place", "coord", "tracker", "bring", "objective" },
    { "map", "map", "navigation", "blip", "world", "area", "altitude", "height", "distance", "ground" },
    { "two_people", "ped", "npc", "people", "clone", "companion", "partner", "fans", "passenger", "crowd", "allies", "possess", "relationship", "lucia", "jason" },
    { "person", "model", "body", "character", "self", "player", "become", "me", "ability", "abilities", "toast" },
    { "bolt", "power", "strength", "punch", "gravity", "magnet", "force", "psycho", "super", "pinball", "bouncy", "shake", "launch", "vfx", "fx", "effect", "particle" },
    { "lock", "lock", "unlock", "master key" },
    { "key", "key", "hotkey", "button" },
    { "house", "house", "interior", "door" },
    { "boxes", "object", "prop", "spawn", "entit", "attach", "detach", "duplicate", "collision", "slot", "amount", "count", "bone" },
    { "computer", "save", "load", "file", "folder", "m3u", "xml", "rescan", "language", "vi patches", "database" },
    { "gear", "setting", "option", "layout", "menu", "reset", "control", "scale", "size", "slider", "spacing", "step", "row", "font", "header", "gui", "toggle", "restore", "enable", "disable", "mode" },
    { "speech", "text", "type", "say", "notification", "notice", "message", "help", "ticker", "name", "search", "banner" },
    { "info", "about", "info", "status" },
    { "focus", "radius", "range", "max", "min", "level", "density", "direction", "rotate", "offset", "hold" },
}

-- What a row gets when no word of it or of its page is known.
local BY_KIND = { submenu = "book", toggle = "circle", slider = "focus", list = "multi", action = "diamond", input = "speech" }

local cache: { [string]: any } = {}

local function match(text: any): string?
    if type(text) ~= "string" or text == "" then
        return nil
    end
    local hit = cache[text]
    if hit == nil then
        hit = false
        local t = " " .. string.gsub(string.lower(text), "[^%w]+", " ")
        for _, rule in ipairs(RULES) do
            for i = 2, #rule do
                if string.find(t, " " .. rule[i], 1, true) ~= nil then
                    hit = rule[1]
                    break
                end
            end
            if hit then
                break
            end
        end
        cache[text] = hit
    end
    return if type(hit) == "string" then hit else nil
end

-- Lists can be thousands of rows long: the label cache is dropped when it grows (called by the core).
local picks = 0
function M.pick(kind: string, label: any, page_title: any): string?
    local fallback = (BY_KIND :: any)[kind]
    if fallback == nil then
        return nil -- separators and info lines
    end
    picks += 1
    if picks > 4000 then
        picks = 0
        table.clear(cache)
    end
    return match(label) or match(page_title) or fallback
end

return M
