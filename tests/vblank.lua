local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local monitor = false
local visible_writes = 0
local visible_oam = 0
local latest_scanline = -1
local MAP = H.label("map")
local X = H.label("player_x")
local Y = H.label("player_y")
local Z = H.label("player_z")
local ARTEFACTS = H.label("artefacts")
local ACTION = H.label("action")
local TO_REDRAW = H.label("to_redraw")
local ATTR_CURSOR = H.label("attribute_cursor")

local function press_right()
    held = { right = true }
    pulse = 2
end

emu.addMemoryCallback(function(address, value)
    if monitor and (address == 0x2005 or address == 0x2007) then
        local state = emu.getState()
        local scanline = state["ppu.scanline"]
        if scanline >= 0 and scanline < 240 then
            visible_writes = visible_writes + 1
            if scanline > latest_scanline then latest_scanline = scanline end
            if visible_writes <= 12 then
                print(string.format("VISIBLE write=%04X scanline=%d cycle=%d action=%d left=%d attr=%d", address, scanline, state["ppu.cycle"], emu.read(ACTION, emu.memType.nesDebug), emu.read(TO_REDRAW, emu.memType.nesDebug), emu.read(ATTR_CURSOR, emu.memType.nesDebug)))
            end
        end
    end
end, emu.callbackType.write, 0x2000, 0x2007)

emu.addMemoryCallback(function(address, value)
    if monitor then
        local state = emu.getState()
        local scanline = state["ppu.scanline"]
        if scanline >= 0 and scanline < 240 then
            visible_oam = visible_oam + 1
            print(string.format("VISIBLE_OAM scanline=%d cycle=%d", scanline, state["ppu.cycle"]))
        end
    end
end, emu.callbackType.write, 0x4014, 0x4014)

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
        local x = emu.read(X, emu.memType.nesDebug)
        local y = emu.read(Y, emu.memType.nesDebug)
        local z = emu.read(Z, emu.memType.nesDebug)
        for i = 0, 35 do emu.write(MAP + i, 0x80, emu.memType.nesMemory) end
        monitor = true
        press_right()
    elseif frame == 150 then
        press_right()
    elseif frame == 180 then
        press_right()
    elseif frame == 210 then
        print(string.format("RESULT visible_writes=%d visible_oam=%d latest_scanline=%d", visible_writes, visible_oam, latest_scanline))
        emu.stop(visible_writes + visible_oam)
    end
end, emu.eventType.endFrame)
