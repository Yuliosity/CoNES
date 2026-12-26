local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local MAP = H.label("map")
local X = H.label("player_x")
local Y = H.label("player_y")
local Z = H.label("player_z")
local ARTEFACTS = H.label("artefacts")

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
        for i = 0, 35 do emu.write(MAP + z * 36 + i, 0, emu.memType.nesMemory) end
        emu.write(MAP + z * 36 + 15, 0xE3, emu.memType.nesMemory)
        emu.write(ARTEFACTS, 0x80, emu.memType.nesMemory)
        held = { right = true }
        pulse = 2
    elseif frame == 180 then
        local byte = emu.read(0x23D3, emu.memType.nesPpuDebug)
        local top = byte & 3
        local bottom = (byte >> 4) & 3
        local ok = top == 2 and bottom == 2
        print(string.format("%s cell 3,2 attr=%02X top=%d bottom=%d", ok and "PASS" or "FAIL", byte, top, bottom))
        emu.stop(ok and 0 or 1)
    end
end, emu.eventType.endFrame)
