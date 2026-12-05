local frame = 0
local pulse = 0
local held = {}
local failures = 0
local names = { "GOBLIN", "IMP", "SKELETON", "RAT", "SNAKE", "GREMLIN", "KOBOLD", "ZOMBIE", "DRIDER", "HYDRAL", "ORC", "VAMPIRE", "CHIMERA", "OGRE", "ENCHARMOR", "DRAGON", "NIKOLAI" }

local function label(name)
    return emu.getLabelAddress(name .. "@0").address
end
local MAP = label("map")
local X = label("player_x")
local Y = label("player_y")
local Z = label("player_z")
local IN_BATTLE = label("in_battle")

local function setup(monster_type)
    local z = monster_type < 16 and (monster_type >= 8 and 1 or 0) or emu.read(Z, emu.memType.nesDebug)
    local cell = monster_type == 16 and 0x1F or (0x40 | ((monster_type & 7) << 3) | 1)
    emu.write(Z, z, emu.memType.nesMemory)
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    emu.write(MAP + z * 36 + y * 6 + ((x + 1) % 6), 0x80 | cell, emu.memType.nesMemory)
    held = { right = true }
    pulse = 2
end

local function glyph(tile)
    if tile == 0 then return " " end
    if tile >= 1 and tile <= 26 then return string.char(64 + tile) end
    return string.format("<%02X>", tile)
end

local function read_name()
    local result = ""
    for i = 0, 15 do result = result .. glyph(emu.read(0x2362 + i, emu.memType.nesPpuDebug)) end
    return (result:gsub("%s+$", ""))
end

local function check(monster_type)
    local actual = read_name()
    local ok = actual == names[monster_type + 1] and emu.read(IN_BATTLE, emu.memType.nesDebug) == 1
    if not ok then failures = failures + 1 end
    print(string.format("%s type=%d name=%s", ok and "PASS" or "FAIL", monster_type, actual))
    emu.write(IN_BATTLE, 0, emu.memType.nesMemory)
end

emu.addEventCallback(function()
    if pulse > 0 then
        emu.setInput(held, 0)
        pulse = pulse - 1
        if pulse == 0 then held = {} end
    else
        emu.setInput({ right = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        setup(0)
    elseif frame >= 150 and frame <= 600 and (frame - 150) % 30 == 0 then
        local monster_type = math.floor((frame - 150) / 30)
        check(monster_type)
        setup(monster_type + 1)
    elseif frame == 630 then
        check(16)
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
