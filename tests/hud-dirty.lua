local frame = 0
local pulse = 0
local held = {}
local failures = 0
local monitor = false
local draw_count = 0

local function label(name)
    return emu.getLabelAddress(name .. "@0").address
end
local MAP = label("map")
local X = label("player_x")
local Y = label("player_y")
local Z = label("player_z")
local GOLD = label("gold")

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
    if not ok then failures = failures + 1 end
    print(string.format("%s %s", ok and "PASS" or "FAIL", text))
end

local function read_hud(addr)
    return (emu.read(addr, emu.memType.nesPpuDebug) - 0x30) * 10 + emu.read(addr + 1, emu.memType.nesPpuDebug) - 0x30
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
        assert_result(read_hud(0x2218) == 12, "changed gold reaches HUD")
        assert_result(draw_count == 1, string.format("only changed HUD field is drawn: %d", draw_count))
        draw_count = 0
        press_right()
    elseif frame == 220 then
        assert_result(read_hud(0x2218) == 12, "unchanged gold remains correct")
        assert_result(draw_count == 0, string.format("unchanged HUD skips digit drawing: %d", draw_count))
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    elseif frame > 250 then
        print("RESULT timeout")
        emu.stop(1)
    end
end, emu.eventType.endFrame)
