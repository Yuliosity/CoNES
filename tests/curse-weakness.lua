local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local failures = 0

local MAP = H.label("map")
local X = H.label("player_x")
local Y = H.label("player_y")
local Z = H.label("player_z")
local CURSES = H.label("curses")
local WEAK_COUNT = H.label("weak_count")
local STRENGTH = H.label("strength")
local IN_BATTLE = H.label("in_battle")
local GAME_OVER = H.label("game_over_active")

local function move_right()
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local z = emu.read(Z, emu.memType.nesDebug)
    emu.write(MAP + z * 36 + y * 6 + ((x + 1) % 6), 0x80, emu.memType.nesMemory)
    held = { right = true }
    pulse = 2
end




local function assert_result(ok, text)
    if not H.assert_result(ok, text) then failures = failures + 1 end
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
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 20 and H.read_hud(0x22DC) == 20, "nineteenth move does not drain strength")
        assert_result(emu.read(WEAK_COUNT, emu.memType.nesDebug) == 19, "nineteenth move increments counter")
        move_right()
    elseif frame == 220 then
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 19 and H.read_hud(0x22DC) == 19, "twentieth move drains one strength and updates HUD")
        assert_result(emu.read(WEAK_COUNT, emu.memType.nesDebug) == 0, "twentieth move resets counter")
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 0, "nonfatal Weakness drain continues play")

        emu.write(CURSES, 0, emu.memType.nesMemory)
        emu.write(WEAK_COUNT, 10, emu.memType.nesMemory)
        emu.write(STRENGTH, 20, emu.memType.nesMemory)
        move_right()
    elseif frame == 270 then
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 20 and H.read_hud(0x22DC) == 20, "cleansed movement does not drain strength")
        assert_result(emu.read(WEAK_COUNT, emu.memType.nesDebug) == 10, "cleansing preserves the paused counter")

        emu.write(CURSES, 0x08, emu.memType.nesMemory)
        emu.write(WEAK_COUNT, 19, emu.memType.nesMemory)
        emu.write(STRENGTH, 1, emu.memType.nesMemory)
        move_right()
    elseif frame == 320 then
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 1 and emu.read(IN_BATTLE, emu.memType.nesDebug) == 0, "fatal Weakness causes game over")
        assert_result(H.read_text(0x2342) == "GAME OVER", "Weakness game-over message")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
