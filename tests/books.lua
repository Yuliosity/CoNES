local frame = 0
local pulse = 0
local held = {}
local failures = 0
local before = { 0, 0, 0 }
local seeds = { [0] = { 2, 1 }, { 1, 64 }, { 2, 128 }, { 1, 192 }, { 1, 1 }, { 2, 64 }, { 1, 128 } }

local function label(name)
    return emu.getLabelAddress(name .. "@0").address
end
local MAP = label("map")
local X = label("player_x")
local Y = label("player_y")
local Z = label("player_z")
local RNG = label("rng_state")
local STATS = { label("strength"), label("intelligence"), label("dexterity") }
local HUD = { 0x22DC, 0x22FC, 0x231C }
local CURSES = label("curses")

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

local function setup(outcome)
    for i = 1, 3 do before[i] = emu.read(STATS[i], emu.memType.nesDebug) end
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local z = emu.read(Z, emu.memType.nesDebug)
    emu.write(MAP + z * 36 + y * 6 + x, 0x82, emu.memType.nesMemory)
    emu.write(RNG, seeds[outcome][1], emu.memType.nesMemory)
    emu.write(RNG + 1, seeds[outcome][2], emu.memType.nesMemory)
    held = { a = true }
    pulse = 2
end

local function cell_consumed()
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local z = emu.read(Z, emu.memType.nesDebug)
    return emu.read(MAP + z * 36 + y * 6 + x, emu.memType.nesDebug) == 0x80
end

local function check_common(line2, line3)
    assert_result(read_text(0x2342) == "YOU READ THE BOOK", "read-book title")
    assert_result(read_text(0x2362) == line2 and read_text(0x2382) == line3, "book text: " .. line2)
    assert_result(cell_consumed(), "book cell consumed")
end

local function check_manual(stat, line2, line3, minimum, maximum)
    local actual = emu.read(STATS[stat], emu.memType.nesDebug)
    local gain = actual - before[stat]
    local ok = actual >= minimum and actual <= maximum and (actual == 40 or (gain >= 5 and gain <= 10))
    assert_result(ok, "stat gain " .. line2 .. "=" .. actual)
    assert_result(read_hud(HUD[stat]) == actual, "stat HUD=" .. actual)
    check_common(line2, line3)
end

local function check_unchanged()
    for i = 1, 3 do
        assert_result(emu.read(STATS[i], emu.memType.nesDebug) == before[i], "unchanged stat " .. i)
    end
end

emu.addEventCallback(function()
    if pulse > 0 then
        emu.setInput(held, 0)
        pulse = pulse - 1
        if pulse == 0 then held = {} end
    else
        emu.setInput({ a = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        setup(0)
    elseif frame == 150 then
        check_manual(1, "MANUAL OF STRENGTH", "STRENGTH INCREASED", 25, 30)
        emu.write(STATS[1], 38, emu.memType.nesMemory)
        setup(0)
    elseif frame == 180 then
        check_manual(1, "MANUAL OF STRENGTH", "STRENGTH INCREASED", 40, 40)
        setup(1)
    elseif frame == 210 then
        check_manual(2, "MANUAL OF INTELLIGENCE", "INTELLIGENCE INCREASED", 25, 30)
        setup(2)
    elseif frame == 240 then
        check_manual(3, "MANUAL OF DEXTERITY", "DEXTERITY INCREASED", 25, 30)
        setup(4)
    elseif frame == 270 then
        check_unchanged()
        check_common("IT IS SOME USELESS POETRY", "")
        setup(3)
    elseif frame == 300 then
        check_unchanged()
        check_common("THIS BOOK IS CURSED", "NOW YOU ARE UNLUCKY")
        assert_result(emu.read(CURSES, emu.memType.nesDebug) == 0x10, "unlucky curse uses emerald bit")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
