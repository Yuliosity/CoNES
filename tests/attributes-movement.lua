local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local failures = 0
local MAP = H.label("map")
local CACHE = H.label("attribute_cache")
local Z = H.label("player_z")

local function attribute_addr(index)
    return 0x23C0 + math.floor(index / 5) * 8 + (index % 5)
end

local function press(buttons)
    held = buttons
    pulse = 2
end

local function expected(index)
    local attr_x = index % 5
    local attr_y = math.floor(index / 5)
    local z = emu.read(Z, emu.memType.nesDebug)
    local result = 0
    for quadrant = 0, 3 do
        local tx = attr_x * 4 + (quadrant % 2) * 2 - 2
        local ty = attr_y * 4 + math.floor(quadrant / 2) * 2 - 2
        local palette = 0
        if tx >= 0 and ty >= 0 then
            local cell_index = math.floor(tx / 3) + math.floor(ty / 3) * 6
            local cell = emu.read(MAP + z * 36 + cell_index, emu.memType.nesDebug)
            if (cell & 0x80) == 0 then
                palette = 3
            elseif (cell & 0x7F) == 0 then
                palette = 0
            else
                palette = 1
            end
        end
        result = result | (palette << (quadrant * 2))
    end
    return result
end

local function check(label)
    local ok = true
    for i = 0, 24 do
        local wanted = expected(i)
        local actual = emu.read(attribute_addr(i), emu.memType.nesPpuDebug)
        local cached = emu.read(CACHE + i, emu.memType.nesDebug)
        if actual ~= wanted or cached ~= wanted then
            ok = false
            failures = failures + 1
            print(string.format("FAIL %s attr=%d expected=%02X actual=%02X cache=%02X", label, i, wanted, actual, cached))
        end
    end
    print(string.format("%s %s", ok and "PASS" or "FAIL", label))
end

emu.addEventCallback(function()
    if pulse > 0 then
        emu.setInput(held, 0)
        pulse = pulse - 1
        if pulse == 0 then held = {} end
    else
        emu.setInput({ select = false, a = false, right = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        local z = emu.read(Z, emu.memType.nesDebug)
        for i = 0, 35 do emu.write(MAP + z * 36 + i, (i % 2 == 0) and 0x83 or 0x28, emu.memType.nesMemory) end
        press({ select = true, a = true })
    elseif frame == 170 then
        press({ select = true, a = true })
    elseif frame == 220 then
        check("mixed before movement")
        press({ right = true })
    elseif frame == 250 then
        check("mixed after first move")
        press({ right = true })
    elseif frame == 280 then
        check("mixed after second move")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
