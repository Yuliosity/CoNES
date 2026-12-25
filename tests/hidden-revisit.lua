local frame = 0
local pulse = 0
local held = {}
local failures = 0
local cursed_x = 0
local cursed_y = 0
local cursed_z = 0

local function label(name)
    return emu.getLabelAddress(name .. "@0").address
end
local MAP = label("map")
local X = label("player_x")
local Y = label("player_y")
local Z = label("player_z")
local CURSES = label("curses")

local function press(buttons)
    held = buttons
    pulse = 2
end

local function position()
    return emu.read(X, emu.memType.nesDebug), emu.read(Y, emu.memType.nesDebug), emu.read(Z, emu.memType.nesDebug)
end

local function cell_index(x, y, z)
    return z * 36 + y * 6 + x
end

local function cell_addr(x, y)
    return 0x2000 + 32 * (3 + 3 * y) + 3 + 3 * x
end

local function assert_result(ok, text)
    if not ok then failures = failures + 1 end
    print(string.format("%s %s", ok and "PASS" or "FAIL", text))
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
        local x, y, z = position()
        emu.write(CURSES, 0x01, emu.memType.nesMemory)
        for i = 0, 35 do emu.write(MAP + z * 36 + i, 0, emu.memType.nesMemory) end
        emu.write(MAP + cell_index((x + 1) % 6, y, z), 0x01, emu.memType.nesMemory)
        press({ right = true })
    elseif frame == 170 then
        cursed_x, cursed_y, cursed_z = position()
        assert_result(emu.read(MAP + cell_index(cursed_x, cursed_y, cursed_z), emu.memType.nesDebug) == 0x01, "Blind room remains unknown")
        press({ right = true })
    elseif frame == 220 then
        local cell = emu.read(MAP + cell_index(cursed_x, cursed_y, cursed_z), emu.memType.nesDebug)
        local addr = cell_addr(cursed_x, cursed_y)
        local nw = emu.read(addr, emu.memType.nesPpuDebug)
        local ne = emu.read(addr + 1, emu.memType.nesPpuDebug)
        local sw = emu.read(addr + 32, emu.memType.nesPpuDebug)
        local se = emu.read(addr + 33, emu.memType.nesPpuDebug)
        assert_result(cell == 0x01, "leaving a Blind room does not reveal its contents")
        assert_result(nw == 0x2E and ne == 0x2F and sw == 0x3E and se == 0x3F,
            string.format("unknown room restores hidden tiles %02X %02X %02X %02X", nw, ne, sw, se))
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    elseif frame > 250 then
        print("RESULT timeout")
        emu.stop(1)
    end
end, emu.eventType.endFrame)
