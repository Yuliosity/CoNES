local frame = 0
local pulse = 0
local held = {}
local failures = 0

local function label(name)
    return emu.getLabelAddress(name .. "@0").address
end
local MAP = label("map")
local X = label("player_x")
local Y = label("player_y")
local Z = label("player_z")
local RNG = label("rng_state")

local function position()
    return emu.read(X, emu.memType.nesDebug), emu.read(Y, emu.memType.nesDebug), emu.read(Z, emu.memType.nesDebug)
end

local function current_index()
    local x, y, z = position()
    return z * 36 + y * 6 + x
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

local function glyph(tile)
    if tile == 0 then return " " end
    if tile >= 1 and tile <= 26 then return string.char(64 + tile) end
    return string.format("<%02X>", tile)
end

local function read_command(addr)
    local result = ""
    for i = 0, 7 do result = result .. glyph(emu.read(addr + i, emu.memType.nesPpuDebug)) end
    return (result:gsub("%s+$", ""))
end

local function assert_result(ok, text)
    if not ok then failures = failures + 1 end
    print(string.format("%s %s", ok and "PASS" or "FAIL", text))
end

local function check_commands(expected, text)
    local actual1 = read_command(0x22C5)
    local actual2 = read_command(0x22E5)
    local ok = actual1 == expected and actual2 == "FLARE"
    assert_result(ok, string.format("%s | %s / %s", text, actual1, actual2))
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
        enter_next_cell(0x01)
    elseif frame == 170 then
        check_commands("OPEN", "chest entry command")
        emu.write(RNG, 2, emu.memType.nesMemory)
        emu.write(RNG + 1, 64, emu.memType.nesMemory)
        press({ a = true })
    elseif frame == 220 then
        assert_result(emu.read(MAP + current_index(), emu.memType.nesDebug) == 0x80, "chest consumed")
        check_commands("", "chest consumption clears OPEN")
        enter_next_cell(0x02)
    elseif frame == 270 then
        check_commands("READ", "book entry command")
        emu.write(RNG, 2, emu.memType.nesMemory)
        emu.write(RNG + 1, 64, emu.memType.nesMemory)
        press({ a = true })
    elseif frame == 320 then
        assert_result(emu.read(MAP + current_index(), emu.memType.nesDebug) == 0x80, "book consumed")
        check_commands("", "book consumption clears READ")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    elseif frame > 350 then
        print("RESULT timeout")
        emu.stop(1)
    end
end, emu.eventType.endFrame)
