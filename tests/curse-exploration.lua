local frame = 0
local pulse = 0
local held = {}
local failures = 0
local gold_before = 0

local function label(name)
    return emu.getLabelAddress(name .. "@0").address
end
local MAP = label("map")
local X = label("player_x")
local Y = label("player_y")
local Z = label("player_z")
local CURSES = label("curses")
local ARTEFACTS = label("artefacts")
local FLARES = label("flares")
local GOLD = label("gold")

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

local function known(x, y)
    local z = select(3, position())
    return (emu.read(MAP + cell_index(x, y, z), emu.memType.nesDebug) & 0x80) ~= 0
end

local function clear_floor()
    local z = select(3, position())
    for i = 0, 35 do emu.write(MAP + z * 36 + i, 0, emu.memType.nesMemory) end
end

local function neighbours_known(x, y)
    return known((x + 1) % 6, y) and known((x + 5) % 6, y) and known(x, (y + 1) % 6) and known(x, (y + 5) % 6)
end

local function all_neighbours_known(x, y)
    if not neighbours_known(x, y) then return false end
    return known((x + 1) % 6, (y + 1) % 6) and known((x + 5) % 6, (y + 1) % 6)
        and known((x + 1) % 6, (y + 5) % 6) and known((x + 5) % 6, (y + 5) % 6)
end

local function floor_known_count()
    local z = select(3, position())
    local count = 0
    for i = 0, 35 do
        if (emu.read(MAP + z * 36 + i, emu.memType.nesDebug) & 0x80) ~= 0 then count = count + 1 end
    end
    return count
end

local function glyph(tile)
    if tile == 0 then return " " end
    if tile >= 1 and tile <= 26 then return string.char(64 + tile) end
    return string.format("<%02X>", tile)
end

local function read_text(addr)
    local result = ""
    for i = 0, 29 do result = result .. glyph(emu.read(addr + i, emu.memType.nesPpuDebug)) end
    return (result:gsub("%s+$", ""))
end

local function read_hud(addr)
    return (emu.read(addr, emu.memType.nesPpuDebug) - 0x30) * 10 + emu.read(addr + 1, emu.memType.nesPpuDebug) - 0x30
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
        emu.setInput({ a = false, b = false, right = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        emu.write(CURSES, 0x01, emu.memType.nesMemory)
        emu.write(ARTEFACTS, 0x80, emu.memType.nesMemory)
        emu.write(FLARES, 3, emu.memType.nesMemory)
        clear_floor()
        press({ right = true })
    elseif frame == 170 then
        local x, y = position()
        assert_result(not known(x, y) and not neighbours_known(x, y), "Blindness blocks current-room and lamp knowledge")
        assert_result(floor_known_count() == 0, "Blind movement leaves every room unknown")
        press({ b = true })
    elseif frame == 220 then
        assert_result(emu.read(FLARES, emu.memType.nesDebug) == 2 and read_hud(0x2278) == 2, "useless flare is consumed and HUD updates")
        assert_result(read_text(0x2342) == "FLARES ARE USELESS NOW", "Blindness flare message")
        assert_result(floor_known_count() == 0, "useless flare reveals nothing")

        emu.write(CURSES, 0x02, emu.memType.nesMemory)
        clear_floor()
        local x, y = position()
        emu.write(MAP + cell_index((x + 3) % 6, y, select(3, position())), 0x80, emu.memType.nesMemory)
        press({ right = true })
    elseif frame == 270 then
        local x, y, z = position()
        assert_result(known((x + 2) % 6, y), "Forgetfulness preserves previously known rooms")
        assert_result(not known(x, y) and not neighbours_known(x, y), "Forgetfulness blocks new map knowledge")

        emu.write(CURSES, 0, emu.memType.nesMemory)
        clear_floor()
        press({ right = true })
    elseif frame == 320 then
        local x, y = position()
        assert_result(known(x, y) and neighbours_known(x, y), "lamp reveals again after cleansing")
        emu.write(FLARES, 2, emu.memType.nesMemory)
        press({ b = true })
    elseif frame == 370 then
        local x, y = position()
        assert_result(emu.read(FLARES, emu.memType.nesDebug) == 1 and read_hud(0x2278) == 1, "working flare is consumed and HUD updates")
        assert_result(read_text(0x2342) == "YOU LIGHT A FLARE", "working flare message")
        assert_result(all_neighbours_known(x, y), "working flare reveals all eight neighbours")

        emu.write(CURSES, 0x01, emu.memType.nesMemory)
        emu.write(ARTEFACTS, 0, emu.memType.nesMemory)
        clear_floor()
        local z = select(3, position())
        emu.write(MAP + cell_index((x + 1) % 6, y, z), 0x24, emu.memType.nesMemory)
        gold_before = emu.read(GOLD, emu.memType.nesDebug)
        press({ right = true })
    elseif frame == 420 then
        local x, y, z = position()
        assert_result(emu.read(MAP + cell_index(x, y, z), emu.memType.nesDebug) == 0, "cursed pickup becomes empty without becoming known")
        assert_result(emu.read(GOLD, emu.memType.nesDebug) > gold_before, "cursed pickup still grants gold")

        emu.write(MAP + cell_index((x + 1) % 6, y, z), 0x30, emu.memType.nesMemory)
        press({ right = true })
    elseif frame == 470 then
        local x, y, z = position()
        assert_result(emu.read(CURSES, emu.memType.nesDebug) == 0, "Opal pickup cleanses Blindness")
        assert_result(emu.read(MAP + cell_index(x, y, z), emu.memType.nesDebug) == 0, "cleansing entry does not retroactively reveal the room")
        press({ right = true })
    elseif frame == 520 then
        local x, y, z = position()
        assert_result(emu.read(MAP + cell_index(x, y, z), emu.memType.nesDebug) == 0x80, "next room is remembered after cleansing")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
