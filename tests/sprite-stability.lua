local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local failures = 0
local MAP = H.label("map")
local X = H.label("player_x")
local Y = H.label("player_y")
local Z = H.label("player_z")
local ARTEFACTS = H.label("artefacts")

local function press_right()
    held = { right = true }
    pulse = 2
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
    if frame >= 120 then
        local state = emu.getState()
        local enabled = state["ppu.mask.spritesEnabled"]
        local ok = enabled
        for index = 0, 4, 4 do
            local y = emu.read(index, emu.memType.nesSpriteRam)
            local tile = emu.read(index + 1, emu.memType.nesSpriteRam)
            local attr = emu.read(index + 2, emu.memType.nesSpriteRam)
            if y == 0xFF or attr ~= 0 then ok = false end
            if index == 0 and tile ~= 0x05 then ok = false end
            if index == 4 and tile ~= 0x07 then ok = false end
        end
        for index = 24, 28, 4 do
            if emu.read(index, emu.memType.nesSpriteRam) ~= 0xFF then ok = false end
        end
        for index = 32, 224, 4 do
            local y = emu.read(index, emu.memType.nesSpriteRam)
            local tile = emu.read(index + 1, emu.memType.nesSpriteRam)
            local attr = emu.read(index + 2, emu.memType.nesSpriteRam)
            if y == 0xFF or tile ~= 0x13 or attr ~= 3 then ok = false end
        end
        for index = 228, 252, 4 do
            if emu.read(index, emu.memType.nesSpriteRam) ~= 0xFF then ok = false end
        end
        if not ok then
            failures = failures + 1
            print(string.format("FAIL sprite frame=%d enabled=%s y=%d tile=%02X cpu_y=%d cpu_tile=%02X", frame, tostring(enabled), emu.read(0, emu.memType.nesSpriteRam), emu.read(1, emu.memType.nesSpriteRam), emu.read(0x0200, emu.memType.nesDebug), emu.read(0x0201, emu.memType.nesDebug)))
        end
    end
    if frame == 120 then
        local x = emu.read(X, emu.memType.nesDebug)
        local y = emu.read(Y, emu.memType.nesDebug)
        local z = emu.read(Z, emu.memType.nesDebug)
        for i = 0, 35 do emu.write(MAP + z * 36 + i, 0x80, emu.memType.nesMemory) end
        press_right()
    elseif frame == 150 then
        press_right()
    elseif frame == 180 then
        press_right()
    elseif frame == 210 then
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
