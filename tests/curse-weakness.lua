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
local CURSES = label("curses")
local WEAK_COUNT = label("weak_count")
local STRENGTH = label("strength")
local IN_BATTLE = label("in_battle")
local GAME_OVER = label("game_over")

local function move_right()
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local z = emu.read(Z, emu.memType.nesDebug)
    emu.write(MAP + z * 36 + y * 6 + ((x + 1) % 6), 0x80, emu.memType.nesMemory)
    held = { right = true }
    pulse = 2
end

local function read_hud(addr)
    return (emu.read(addr, emu.memType.nesPpuDebug) - 0x30) * 10 + emu.read(addr + 1, emu.memType.nesPpuDebug) - 0x30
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
        emu.setInput({ right = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        emu.write(CURSES, 0x08, emu.memType.nesMemory)
        emu.write(WEAK_COUNT, 18, emu.memType.nesMemory)
        emu.write(STRENGTH, 20, emu.memType.nesMemory)
        move_right()
    elseif frame == 170 then
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 20 and read_hud(0x22DC) == 20, "nineteenth move does not drain strength")
        assert_result(emu.read(WEAK_COUNT, emu.memType.nesDebug) == 19, "nineteenth move increments counter")
        move_right()
    elseif frame == 220 then
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 19 and read_hud(0x22DC) == 19, "twentieth move drains one strength and updates HUD")
        assert_result(emu.read(WEAK_COUNT, emu.memType.nesDebug) == 0, "twentieth move resets counter")
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 0, "nonfatal Weakness drain continues play")

        emu.write(CURSES, 0, emu.memType.nesMemory)
        emu.write(WEAK_COUNT, 10, emu.memType.nesMemory)
        emu.write(STRENGTH, 20, emu.memType.nesMemory)
        move_right()
    elseif frame == 270 then
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 20 and read_hud(0x22DC) == 20, "cleansed movement does not drain strength")
        assert_result(emu.read(WEAK_COUNT, emu.memType.nesDebug) == 10, "cleansing preserves the paused counter")

        emu.write(CURSES, 0x08, emu.memType.nesMemory)
        emu.write(WEAK_COUNT, 19, emu.memType.nesMemory)
        emu.write(STRENGTH, 1, emu.memType.nesMemory)
        move_right()
    elseif frame == 320 then
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 0 and read_hud(0x22DC) == 0, "fatal Weakness clamps strength and updates HUD")
        assert_result(emu.read(WEAK_COUNT, emu.memType.nesDebug) == 0, "fatal Weakness resets counter")
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 1 and emu.read(IN_BATTLE, emu.memType.nesDebug) == 0, "fatal Weakness causes game over")
        assert_result(read_text(0x2342) == "GAME OVER", "Weakness game-over message")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
