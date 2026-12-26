local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local failures = 0
local expected_palettes = { 2, 1, 3, 3, 2, 2, 0, 2, 0, 2, 2, 3, 1, 2, 3, 0 }

local MAP = H.label("map")
local Z = H.label("player_z")
local CACHE = H.label("attribute_cache")

local function attribute_addr(index)
    return 0x23C0 + math.floor(index / 5) * 8 + (index % 5)
end

local function expected_attribute(index, palette)
    local attr_x = index % 5
    local attr_y = math.floor(index / 5)
    local result = 0
    for quadrant = 0, 3 do
        local tx = attr_x * 4 + (quadrant % 2) * 2 - 2
        local ty = attr_y * 4 + math.floor(quadrant / 2) * 2 - 2
        if tx >= 0 and ty >= 0 then result = result | (palette << (quadrant * 2)) end
    end
    return result
end

local function setup_monster(monster_type)
    local z = monster_type >= 8 and 1 or 0
    emu.write(Z, z, emu.memType.nesMemory)
    local cell = 0x80 | 0x40 | ((monster_type & 7) << 3) | 3
    for i = 0, 35 do emu.write(MAP + z * 36 + i, cell, emu.memType.nesMemory) end
    held = { select = true, a = true }
    pulse = 2
end

local function check_monster(monster_type)
    local palette = expected_palettes[monster_type + 1]
    local ok = true
    for i = 0, 24 do
        local expected = expected_attribute(i, palette)
        if emu.read(attribute_addr(i), emu.memType.nesPpuDebug) ~= expected or emu.read(CACHE + i, emu.memType.nesDebug) ~= expected then
            ok = false
            failures = failures + 1
        end
    end
    print(string.format("%s monster type=%d palette=%d", ok and "PASS" or "FAIL", monster_type, palette))
end

emu.addEventCallback(function()
    if pulse > 0 then
        emu.setInput(held, 0)
        pulse = pulse - 1
        if pulse == 0 then held = {} end
    else
        emu.setInput({ select = false, a = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        setup_monster(0)
    elseif frame >= 160 and frame <= 760 and (frame - 160) % 40 == 0 then
        local monster_type = math.floor((frame - 160) / 40)
        check_monster(monster_type)
        if monster_type < 15 then
            setup_monster(monster_type + 1)
        else
            print(string.format("RESULT failures=%d", failures))
            emu.stop(failures)
        end
    end
end, emu.eventType.endFrame)
