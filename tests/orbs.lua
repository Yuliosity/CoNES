local frame = 0
local pulse = 0
local held = {}
local failures = 0
local before = { 0, 0, 0 }
local visible_writes = 0
local monitor = false

local function label(name)
    return emu.getLabelAddress(name .. "@0").address
end
local MAP = label("map")
local X = label("player_x")
local Y = label("player_y")
local Z = label("player_z")
local RNG = label("rng_state")
local STATS = { label("strength"), label("intelligence"), label("dexterity") }
local GAME_OVER = label("game_over")

local function press_a()
    held = { a = true }
    pulse = 2
end

local function current_index()
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local z = emu.read(Z, emu.memType.nesDebug)
    return z * 36 + y * 6 + x
end

local function setup(success)
    for i = 1, 3 do before[i] = emu.read(STATS[i], emu.memType.nesDebug) end
    for i = 0, 215 do
        emu.write(MAP + i, success and 0x30 or 0x80, emu.memType.nesMemory)
    end
    emu.write(MAP + current_index(), 0x88, emu.memType.nesMemory)
    emu.write(RNG, 1, emu.memType.nesMemory)
    emu.write(RNG + 1, 1, emu.memType.nesMemory)
    press_a()
end

local function glyph(tile)
    if tile == 0 then return " " end
    if tile >= 1 and tile <= 26 then return string.char(64 + tile) end
    if tile == 0x1B then return ":" end
    if tile == 0x1C then return "," end
    if tile == 0x1D then return "-" end
    if tile == 0x1E then return "." end
    if tile == 0x1F then return "?" end
    if tile >= 0x20 and tile <= 0x29 then return string.char(48 + tile - 0x20) end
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

local function orb_intact()
    return emu.read(MAP + current_index(), emu.memType.nesDebug) == 0x88
end

local function check_glyphs()
    local colon = { 0x00, 0x00, 0x18, 0x18, 0x00, 0x18, 0x18, 0x00, 0, 0, 0, 0, 0, 0, 0, 0 }
    local lightning = { 0x04, 0x08, 0x10, 0x3C, 0x08, 0x10, 0x20, 0x00, 0, 0, 0, 0, 0, 0, 0, 0 }
    local colon_ok = true
    local lightning_ok = true
    for i = 1, 16 do
        if emu.read(0x1B * 16 + i - 1, emu.memType.nesPpuDebug) ~= colon[i] then colon_ok = false end
        if emu.read(0x2A * 16 + i - 1, emu.memType.nesPpuDebug) ~= lightning[i] then lightning_ok = false end
    end
    assert_result(colon_ok, "colon glyph at $1B")
    assert_result(lightning_ok, "original lightning glyph preserved at $2A")
end

local function check_common(label_text)
    assert_result(emu.read(STATS[1], emu.memType.nesDebug) == before[1] - 1, label_text .. " strength cost")
    assert_result(read_hud(0x22DC) == before[1] - 1, label_text .. " strength HUD")
    assert_result(emu.read(STATS[2], emu.memType.nesDebug) == before[2] and emu.read(STATS[3], emu.memType.nesDebug) == before[3], label_text .. " other stats unchanged")
    assert_result(orb_intact(), label_text .. " orb remains reusable")
end

emu.addMemoryCallback(function(address, value)
    if monitor and (address == 0x2005 or address == 0x2007) then
        local scanline = emu.getState()["ppu.scanline"]
        if scanline >= 0 and scanline < 240 then visible_writes = visible_writes + 1 end
    end
end, emu.callbackType.write, 0x2000, 0x2007)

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
        check_glyphs()
        monitor = true
        setup(true)
    elseif frame == 170 then
        check_common("successful gaze")
        assert_result(read_text(0x2342) == "YOU GAZE INTO THE ORB", "successful gaze title")
        assert_result(read_text(0x2382) == "AND FEEL SLIGHTLY WEAKER", "successful gaze weakness message")
        local line = read_text(0x2362)
        local x, y, z = line:match("^YOU SEE NUMBERS: (%d), (%d), (%d)$")
        assert_result(x ~= nil, "successful gaze coordinates: " .. line)
        if x ~= nil then
            x, y, z = tonumber(x), tonumber(y), tonumber(z)
            local in_range = x >= 1 and x <= 6 and y >= 1 and y <= 6 and z >= 1 and z <= 6
            assert_result(in_range, "orb coordinates are one-based")
            if in_range then
                local cell = emu.read(MAP + (z - 1) * 36 + (y - 1) * 6 + x - 1, emu.memType.nesDebug) & 0x7F
                assert_result(cell >= 0x30 and cell <= 0x36, "orb coordinates locate an uncollected artefact")
            end
        end
        setup(false)
    elseif frame == 220 then
        check_common("failed gaze")
        assert_result(read_text(0x2342) == "YOU GAZE INTO THE ORB", "failed gaze title")
        assert_result(read_text(0x2362) == "YOU SEE NOTHING", "failed gaze result")
        assert_result(read_text(0x2382) == "AND FEEL SLIGHTLY WEAKER", "failed gaze weakness message")
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 0, "nonfatal gaze continues play")
        emu.write(STATS[1], 1, emu.memType.nesMemory)
        setup(false)
    elseif frame == 270 then
        assert_result(emu.read(STATS[1], emu.memType.nesDebug) == 0 and read_hud(0x22DC) == 0, "fatal gaze clamps strength to zero")
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 1, "fatal gaze causes game over")
        assert_result(read_text(0x2342) == "GAME OVER", "fatal gaze game-over message")
        assert_result(orb_intact(), "orb remains after game over")
        assert_result(visible_writes == 0, string.format("orb text visible_writes=%d", visible_writes))
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
