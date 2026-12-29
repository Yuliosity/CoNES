local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local failures = 0
local gold_before = 0
local monitor_failure = false
local intelligence_zeroed = false

local MAP = H.label("map")
local X = H.label("player_x")
local Y = H.label("player_y")
local Z = H.label("player_z")
local INTELLIGENCE = H.label("intelligence")
local STRENGTH = H.label("strength")
local GOLD = H.label("gold")
local IN_BATTLE = H.label("in_battle")
local IN_SPELL_MENU = H.label("in_spell_menu")
local GAME_OVER = H.label("game_over_active")

local function position()
    return emu.read(X, emu.memType.nesDebug), emu.read(Y, emu.memType.nesDebug), emu.read(Z, emu.memType.nesDebug)
end

local function current_address()
    local x, y, z = position()
    return MAP + z * 36 + y * 6 + x
end

local function press(buttons)
    held = buttons
    pulse = 2
end

local function set_next_cell(cell)
    local x, y, z = position()
    emu.write(MAP + z * 36 + y * 6 + ((x + 1) % 6), 0x80 | cell, emu.memType.nesMemory)
    press({ right = true })
end

local function assert_result(ok, text)
    if not H.assert_result(ok, text) then failures = failures + 1 end
end

emu.addMemoryCallback(function(address, value)
    if monitor_failure and value == 0 then intelligence_zeroed = true end
end, emu.callbackType.write, INTELLIGENCE, INTELLIGENCE)

emu.addEventCallback(function()
    if pulse > 0 then
        emu.setInput(held, 0)
        pulse = pulse - 1
        if pulse == 0 then held = {} end
    else
        emu.setInput({ a = false, b = false, left = false, right = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        emu.write(INTELLIGENCE, 4, emu.memType.nesMemory)
        gold_before = emu.read(GOLD, emu.memType.nesDebug)
        set_next_cell(0x57)
    elseif frame == 150 then
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "IQ encounter starts battle")
        assert_result(H.read_hud(0x2313) == 4, "IQ equality encounter has four monster IQ")
        press({ b = true })
    elseif frame == 180 then
        assert_result(emu.read(IN_SPELL_MENU, emu.memType.nesDebug) == 1 and H.read_text(0x2342) == "WEB", "spell menu starts on Web")
        press({ right = true })
    elseif frame == 210 then
        assert_result(H.read_text(0x2342) == "FIREBALL", "right selects Fireball")
        press({ right = true })
    elseif frame == 240 then
        assert_result(H.read_text(0x2342) == "IQ", "right selects IQ")
        press({ a = true })
    elseif frame == 290 then
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 0 and emu.read(current_address(), emu.memType.nesDebug) == 0x80, "equal INT and monster IQ clears monster")
        assert_result(emu.read(INTELLIGENCE, emu.memType.nesDebug) == 4 and H.read_hud(0x22FC) == 4, "successful IQ costs no intelligence")
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 20, "successful IQ prevents counterattack")
        assert_result(emu.read(GOLD, emu.memType.nesDebug) > gold_before, "successful IQ grants reward")
        assert_result(H.read_text(0x2342) == "YOU DEFEATED A MONSTER", "successful IQ shows defeat message")
        assert_result(H.read_hud(0x22D3) == 0, "successful IQ clears enemy HUD")

        emu.write(INTELLIGENCE, 4, emu.memType.nesMemory)
        set_next_cell(0x7F)
    elseif frame == 340 then
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1 and H.read_hud(0x2313) == 14, "failure encounter has fourteen monster IQ")
        press({ b = true })
    elseif frame == 370 then
        assert_result(H.read_text(0x2342) == "WEB", "second spell menu starts on Web")
        press({ left = true })
    elseif frame == 400 then
        assert_result(H.read_text(0x2342) == "IQ", "left from Web wraps to IQ")
        monitor_failure = true
        press({ a = true })
    elseif frame == 450 then
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 1, "insufficient INT causes game over")
        assert_result(intelligence_zeroed, "failed IQ writes zero intelligence before game over")
        assert_result(H.read_text(0x2342) == "GAME OVER", "failed IQ shows game-over message")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    elseif frame > 480 then
        print("RESULT timeout")
        emu.stop(1)
    end
end, emu.eventType.endFrame)
