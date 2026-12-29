local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
H.auto_select_character = false
local frame = 0
local pulse = 0
local held = {}
local failures = 0

local MAP = H.label("map")
local X = H.label("player_x")
local Y = H.label("player_y")
local Z = H.label("player_z")
local CHARACTER = H.label("character_type")
local STRENGTH = H.label("strength")
local INTELLIGENCE = H.label("intelligence")
local DEXTERITY = H.label("dexterity")
local GAME_OVER = H.label("game_over_active")

local function press(buttons)
    held = buttons
    pulse = 2
end

local function assert_result(ok, text)
    if not H.assert_result(ok, text) then failures = failures + 1 end
end

local function current_index()
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local z = emu.read(Z, emu.memType.nesDebug)
    return z * 36 + y * 6 + x
end

local function check_selection()
    assert_result(H.read_text(0x20C4) == " PRESS A", "Champion prompt")
    assert_result(H.read_text(0x21C4) == " PRESS B", "Bandit prompt")
    assert_result(H.read_text(0x22C4) == " PRESS SELECT", "Shamaness prompt")
    assert_result(emu.read(1, emu.memType.nesSpriteRam) == 0x05 and emu.read(5, emu.memType.nesSpriteRam) == 0x07, "Champion selection metasprite")
    assert_result(emu.read(9, emu.memType.nesSpriteRam) == 0x09 and emu.read(13, emu.memType.nesSpriteRam) == 0x0B, "Bandit selection metasprite")
    assert_result(emu.read(17, emu.memType.nesSpriteRam) == 0x0D and emu.read(21, emu.memType.nesSpriteRam) == 0x0F, "Shamaness selection metasprite")
    assert_result(emu.read(0, emu.memType.nesSpriteRam) == 28 and emu.read(8, emu.memType.nesSpriteRam) == 92 and emu.read(16, emu.memType.nesSpriteRam) == 156, "selection sprite positions")
    assert_result(emu.read(24, emu.memType.nesSpriteRam) == 0xFF, "selection hides unused sprites")
end

local function check_game(character_type, stats, base)
    assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 0, "game entered after selection")
    assert_result(emu.read(CHARACTER, emu.memType.nesDebug) == character_type, "selected character type=" .. character_type)
    assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == stats[1] and emu.read(INTELLIGENCE, emu.memType.nesDebug) == stats[2] and emu.read(DEXTERITY, emu.memType.nesDebug) == stats[3], "selected character stats")
    assert_result(H.read_hud(0x22DC) == stats[1] and H.read_hud(0x22FC) == stats[2] and H.read_hud(0x231C) == stats[3], "selected character HUD")
    assert_result(emu.read(1, emu.memType.nesSpriteRam) == base and emu.read(5, emu.memType.nesSpriteRam) == base + 2, "selected character game metasprite")
    assert_result(emu.read(MAP + current_index(), emu.memType.nesDebug) == 0x80, "selected character starts in safe empty cell")
end

local function force_game_over()
    emu.write(MAP + current_index(), 0x88, emu.memType.nesMemory)
    emu.write(STRENGTH, 1, emu.memType.nesMemory)
    press({ a = true })
end

emu.addEventCallback(function()
    if pulse > 0 then
        emu.setInput(held, 0)
        pulse = pulse - 1
        if pulse == 0 then held = {} end
    else
        emu.setInput({ a = false, b = false, select = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        check_selection()
        press({ a = true })
    elseif frame == 170 then
        check_game(0, { 20, 10, 15 }, 0x05)
        force_game_over()
    elseif frame == 220 then
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 1, "Champion game over")
        press({ a = true })
    elseif frame == 270 then
        check_selection()
        press({ b = true })
    elseif frame == 320 then
        check_game(1, { 10, 15, 20 }, 0x09)
        force_game_over()
    elseif frame == 370 then
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 1, "Bandit game over")
        press({ a = true })
    elseif frame == 420 then
        check_selection()
        press({ select = true })
    elseif frame == 470 then
        check_game(2, { 15, 20, 10 }, 0x0D)
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    elseif frame > 500 then
        print("RESULT timeout")
        emu.stop(1)
    end
end, emu.eventType.endFrame)
