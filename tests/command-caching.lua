local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local failures = 0
local monitor = false
local draw_count = 0

local MAP = H.label("map")
local X = H.label("player_x")
local Y = H.label("player_y")
local Z = H.label("player_z")
local RNG = H.label("rng_state")

local draw_symbol = emu.getLabelAddress("draw_command@0_1")
local draw_address = emu.convertAddress(draw_symbol.address, draw_symbol.memType)
emu.addMemoryCallback(function()
    if monitor then draw_count = draw_count + 1 end
end, emu.callbackType.exec, draw_address.address, draw_address.address)

local function position()
    return emu.read(X, emu.memType.nesDebug), emu.read(Y, emu.memType.nesDebug), emu.read(Z, emu.memType.nesDebug)
end

local function press(buttons)
    held = buttons
    pulse = 2
end

local function enter_next_cell(cell)
    local x, y, z = position()
    emu.write(MAP + z * 36 + y * 6 + ((x + 1) % 6), 0x80 | cell, emu.memType.nesMemory)
    press({ right = true })
end



local function assert_result(ok, text)
    if not H.assert_result(ok, text) then failures = failures + 1 end
end

local function check_commands(expected, expected_draws, text)
    local actual1 = H.read_command(0x22C5)
    local actual2 = H.read_command(0x22E5)
    assert_result(actual1 == expected and actual2 == "FLARE" and draw_count == expected_draws,
        string.format("%s | %s / %s draws=%d", text, actual1, actual2, draw_count))
end

emu.addEventCallback(function()
    if pulse > 0 then
        emu.setInput(held, 0)
        pulse = pulse - 1
        if pulse == 0 then held = {} end
    else
        emu.setInput({ a = false, right = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        local z = select(3, position())
        for i = 0, 35 do emu.write(MAP + z * 36 + i, 0x80, emu.memType.nesMemory) end
        draw_count = 0
        monitor = true
        enter_next_cell(0x01)
    elseif frame == 170 then
        check_commands("OPEN", 1, "only changed chest command is drawn")
        emu.write(RNG, 2, emu.memType.nesMemory)
        emu.write(RNG + 1, 64, emu.memType.nesMemory)
        press({ a = true })
    elseif frame == 220 then
        check_commands("", 2, "consuming chest changes only first command")
        draw_count = 0
        enter_next_cell(0x00)
    elseif frame == 270 then
        check_commands("", 0, "unchanged command pair skips rendering")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    elseif frame > 300 then
        print("RESULT timeout")
        emu.stop(1)
    end
end, emu.eventType.endFrame)
