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
local GOLD = H.label("gold")

local draw_symbol = emu.getLabelAddress("draw_u2@0_1")
local draw_address = emu.convertAddress(draw_symbol.address, draw_symbol.memType)
emu.addMemoryCallback(function()
    if monitor then draw_count = draw_count + 1 end
end, emu.callbackType.exec, draw_address.address, draw_address.address)

local function press_right()
    held = { right = true }
    pulse = 2
end

local function assert_result(ok, text)
    if not H.assert_result(ok, text) then failures = failures + 1 end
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
        local z = emu.read(Z, emu.memType.nesDebug)
        for i = 0, 35 do emu.write(MAP + z * 36 + i, 0x80, emu.memType.nesMemory) end
        emu.write(GOLD, 12, emu.memType.nesMemory)
        draw_count = 0
        monitor = true
        press_right()
    elseif frame == 170 then
        assert_result(H.read_hud(0x2218) == 12, "changed gold reaches HUD")
        assert_result(draw_count == 1, string.format("only changed HUD field is drawn: %d", draw_count))
        draw_count = 0
        press_right()
    elseif frame == 220 then
        assert_result(H.read_hud(0x2218) == 12, "unchanged gold remains correct")
        assert_result(draw_count == 0, string.format("unchanged HUD skips digit drawing: %d", draw_count))
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    elseif frame > 250 then
        print("RESULT timeout")
        emu.stop(1)
    end
end, emu.eventType.endFrame)
