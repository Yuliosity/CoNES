local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local failures = 0
local MAP = H.label("map")
local CACHE = H.label("attribute_cache")
local Z = H.label("player_z")
local types = { 0x03, 0x32, 0x02, 0x28, 0x31, 0x37, 0x36, 0x24, 0x34, 0x04, 0x05, 0x01, 0x09, 0x35, 0x33, 0x30 }
local palettes = { 1, 1, 1, 1, 1, 1, 1, 1, 2, 3, 3, 3, 0, 0, 0, 0 }
local names = { "VENDOR", "RUBY", "BOOK", "FLARE", "PEARL", "LAMP", "GOLDSIGN", "GOLD", "EMERALD", "UP", "DOWN", "CHEST", "POOL", "BLUEFIRE", "DIAMOND", "OPAL" }

local function attribute_addr(index)
    return 0x23C0 + math.floor(index / 5) * 8 + (index % 5)
end

local function fill_floor(cell_types, known)
    local z = emu.read(Z, emu.memType.nesDebug)
    for i = 0, 35 do
        local cell_type = type(cell_types) == "table" and cell_types[(i % #cell_types) + 1] or cell_types
        emu.write(MAP + z * 36 + i, (known and 0x80 or 0) | cell_type, emu.memType.nesMemory)
    end
end

local function redraw()
    held = { select = true, a = true }
    pulse = 2
end

local function expected_attribute(index, hidden, solid_palette)
    local attr_x = index % 5
    local attr_y = math.floor(index / 5)
    local result = 0
    for quadrant = 0, 3 do
        local tx = attr_x * 4 + (quadrant % 2) * 2 - 2
        local ty = attr_y * 4 + math.floor(quadrant / 2) * 2 - 2
        local palette = 0
        if tx >= 0 and ty >= 0 then
            if solid_palette ~= nil then
                palette = solid_palette
            elseif hidden then
                palette = 3
            else
                local cell = math.floor(tx / 3) + math.floor(ty / 3) * 6
                palette = cell % 4
            end
        end
        result = result | (palette << (quadrant * 2))
    end
    return result
end

local function check_grid(hidden)
    local ok = true
    for i = 0, 24 do
        local expected = expected_attribute(i, hidden)
        local actual = emu.read(attribute_addr(i), emu.memType.nesPpuDebug)
        local cached = emu.read(CACHE + i, emu.memType.nesDebug)
        if actual ~= expected or cached ~= expected then
            ok = false
            failures = failures + 1
            print(string.format("FAIL grid=%s attr=%d expected=%02X actual=%02X cache=%02X", tostring(hidden), i, expected, actual, cached))
        end
    end
    if ok then print("PASS " .. (hidden and "hidden grid" or "mixed interleaved grid")) end
end

local function check_solid(index)
    local ok = true
    for i = 0, 24 do
        local expected = expected_attribute(i, false, palettes[index])
        local actual = emu.read(attribute_addr(i), emu.memType.nesPpuDebug)
        local cached = emu.read(CACHE + i, emu.memType.nesDebug)
        if actual ~= expected or cached ~= expected then
            ok = false
            failures = failures + 1
            print(string.format("FAIL %s attr=%d expected=%02X actual=%02X cache=%02X", names[index], i, expected, actual, cached))
        end
    end
    print(string.format("%s %s palette=%d all attributes", ok and "PASS" or "FAIL", names[index], palettes[index]))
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
    if frame >= 120 then
        local state = emu.getState()
        if state["ppu.xScroll"] ~= 0 or state["ppu.tmpVideoRamAddr"] ~= 0 then
            failures = failures + 1
            print(string.format("FAIL scroll f=%d", frame))
        end
    end

    if frame == 120 then
        fill_floor({ 0x30, 0x31, 0x34, 0x01 }, true)
        redraw()
    elseif frame == 170 then
        check_grid(false)
        fill_floor(0x30, false)
        redraw()
    elseif frame == 220 then
        check_grid(true)
        fill_floor(types[1], true)
        redraw()
    elseif frame >= 260 and frame <= 860 and (frame - 260) % 40 == 0 then
        local index = math.floor((frame - 260) / 40) + 1
        check_solid(index)
        if index < #types then
            fill_floor(types[index + 1], true)
            redraw()
        else
            print(string.format("RESULT failures=%d", failures))
            emu.stop(failures)
        end
    end
end, emu.eventType.endFrame)
