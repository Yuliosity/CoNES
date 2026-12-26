local frame = 0
local pulse = 0
local held = {}
local failures = 0
local start_x = 0
local start_y = 0
local start_z = 0

local function label(name)
    return emu.getLabelAddress(name .. "@0").address
end
local MAP = label("map")
local X = label("player_x")
local Y = label("player_y")
local Z = label("player_z")
local ACTION = label("action")

local function press(buttons)
    held = buttons
    pulse = 2
end

local function position()
    return emu.read(X, emu.memType.nesDebug), emu.read(Y, emu.memType.nesDebug), emu.read(Z, emu.memType.nesDebug)
end

local function assert_result(ok, text)
    if not ok then failures = failures + 1 end
    print(string.format("%s %s", ok and "PASS" or "FAIL", text))
end

local function start_full_redraw()
    press({ select = true, a = true })
end

emu.addEventCallback(function()
    if pulse > 0 then
        emu.setInput(held, 0)
        pulse = pulse - 1
        if pulse == 0 then held = {} end
    else
        emu.setInput({ select = false, a = false, right = false, down = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        start_x, start_y, start_z = position()
        local z = start_z
        for i = 0, 35 do emu.write(MAP + z * 36 + i, 0x80, emu.memType.nesMemory) end
        start_full_redraw()
    elseif frame == 125 then
        assert_result(emu.read(ACTION, emu.memType.nesDebug) ~= 0, "first redraw keeps input blocked")
        press({ right = true })
    elseif frame == 180 then
        local x, y, z = position()
        assert_result(x == (start_x + 1) % 6 and y == start_y and z == start_z,
            string.format("short press during redraw moves once: %d,%d,%d", x, y, z))
        start_full_redraw()
    elseif frame == 185 then
        assert_result(emu.read(ACTION, emu.memType.nesDebug) ~= 0, "second redraw keeps input blocked")
        press({ select = true, down = true })
    elseif frame == 250 then
        local x, y, z = position()
        assert_result(x == (start_x + 1) % 6 and y == start_y and z == (start_z + 1) % 6,
            string.format("Select modifier survives until deferred input: %d,%d,%d", x, y, z))
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    elseif frame > 280 then
        print("RESULT timeout")
        emu.stop(1)
    end
end, emu.eventType.endFrame)
