local frame = 0
local pulse = 0
local held = {}
local failures = 0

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

local function check(monster_type)
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local addr = 0x2000 + 32 * (3 + 3 * y) + 3 + 3 * x
    local base = monster_type == 16 and 0xE0 or (0xA0 + (monster_type & 7) * 2 + (monster_type >= 8 and 0x20 or 0))
    local nw = emu.read(addr, emu.memType.nesPpuDebug)
    local ne = emu.read(addr + 1, emu.memType.nesPpuDebug)
    local sw = emu.read(addr + 32, emu.memType.nesPpuDebug)
    local se = emu.read(addr + 33, emu.memType.nesPpuDebug)
    local ok = nw == base and ne == base + 1 and sw == base + 16 and se == base + 17
    if not ok then failures = failures + 1 end
    print(string.format("%s type=%d tiles=%02X,%02X,%02X,%02X", ok and "PASS" or "FAIL", monster_type, nw, ne, sw, se))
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
