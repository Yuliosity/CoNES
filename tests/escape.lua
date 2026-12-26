local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local failures = 0
local monster_index = 0
local strength_before = 0

local MAP = H.label("map")
local X = H.label("player_x")
local Y = H.label("player_y")
local Z = H.label("player_z")
local RNG = H.label("rng_state")
local STRENGTH = H.label("strength")
local DEXTERITY = H.label("dexterity")
local ARMOR = H.label("armor")
local IN_BATTLE = H.label("in_battle")
local GAME_OVER = H.label("game_over_active")

local function position()
    return emu.read(X, emu.memType.nesDebug), emu.read(Y, emu.memType.nesDebug), emu.read(Z, emu.memType.nesDebug)
end

local function current_index()
    local x, y, z = position()
    return z * 36 + y * 6 + x
end

local function press_right()
    held = { right = true }
    pulse = 2
end

local function set_next_cell(cell)
    local x, y, z = position()
    emu.write(MAP + z * 36 + y * 6 + ((x + 1) % 6), 0x80 | cell, emu.memType.nesMemory)
    press_right()
end

local function setup_encounter()
    set_next_cell(0x40)
end

local function flee_right()
    emu.write(RNG, 10, emu.memType.nesMemory)
    emu.write(RNG + 1, 1, emu.memType.nesMemory)
    set_next_cell(0x00)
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
        emu.write(DEXTERITY, 40, emu.memType.nesMemory)
        setup_encounter()
    elseif frame == 150 then
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "monster encounter starts battle")
        monster_index = current_index()
        flee_right()
    elseif frame == 200 then
        local x, y, z = position()
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 0, "escape leaves battle state")
        assert_result(emu.read(MAP + monster_index, emu.memType.nesDebug) == 0xC0, "escape preserves monster and HP")
        assert_result(current_index() ~= monster_index, "escape moves to destination")
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 20, "missed escape counterattack leaves strength")
        assert_result(H.read_text(0x2342) == "YOU ESCAPE THE BATTLE", "escape title")
        assert_result(H.read_text(0x2362) == "GOBLIN" and H.read_text(0x2382) == "IT MISSED YOU", "escape miss message")

        emu.write(DEXTERITY, 0, emu.memType.nesMemory)
        emu.write(ARMOR, 0, emu.memType.nesMemory)
        setup_encounter()
    elseif frame == 250 then
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "second encounter starts battle")
        strength_before = emu.read(STRENGTH, emu.memType.nesDebug)
        flee_right()
    elseif frame == 300 then
        local damage = strength_before - emu.read(STRENGTH, emu.memType.nesDebug)
        assert_result(damage >= 3 and damage <= 4, string.format("escape counterattack damage=%d", damage))
        assert_result(H.read_hud(0x22DC) == strength_before - damage, "escape counterattack updates HUD")
        assert_result(H.read_text(0x2342) == "YOU ESCAPE THE BATTLE", "counterattack escape title")
        assert_result(H.read_text(0x2362) == "GOBLIN" and H.read_text(0x2382) == string.format("HITS YOU: %d", damage), "escape counterattack message")
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 0, "counterattack still leaves battle")

        emu.write(STRENGTH, 1, emu.memType.nesMemory)
        setup_encounter()
    elseif frame == 350 then
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "fatal encounter starts battle")
        flee_right()
    elseif frame == 400 then
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 1, "fatal escape counterattack enters game-over mode")
        assert_result(H.read_text(0x2342) == "GAME OVER" and H.read_text(0x2362) == "PRESS A TO RESTART", "escape game-over message")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    elseif frame > 430 then
        print("RESULT timeout")
        emu.stop(1)
    end
end, emu.eventType.endFrame)
