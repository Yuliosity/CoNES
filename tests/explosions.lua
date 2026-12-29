local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local failures = 0
local before_strength = 0

local MAP = H.label("map")
local X = H.label("player_x")
local Y = H.label("player_y")
local Z = H.label("player_z")
local RNG = H.label("rng_state")
local STRENGTH = H.label("strength")
local INTELLIGENCE = H.label("intelligence")
local DEXTERITY = H.label("dexterity")
local ARMOR = H.label("armor")
local GAME_OVER = H.label("game_over_active")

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

local function setup_explosion()
    before_strength = emu.read(STRENGTH, emu.memType.nesDebug)
    emu.write(MAP + current_index(), 0x81, emu.memType.nesMemory)
    emu.write(RNG, 2, emu.memType.nesMemory)
    emu.write(RNG + 1, 1, emu.memType.nesMemory)
    press_a()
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
        emu.setInput({ a = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        emu.write(ARMOR, 3, emu.memType.nesMemory)
        setup_explosion()
    elseif frame == 170 then
        local strength = emu.read(STRENGTH, emu.memType.nesDebug)
        local damage = before_strength - strength
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 0, "nonfatal explosion continues play")
        assert_result(damage >= 1 and damage <= 3, string.format("explosion damage=%d", damage))
        assert_result(H.read_hud(0x22DC) == strength, "explosion updates strength HUD")
        assert_result(emu.read(INTELLIGENCE, emu.memType.nesDebug) == 10 and emu.read(DEXTERITY, emu.memType.nesDebug) == 15, "explosion leaves other stats unchanged")
        assert_result(emu.read(MAP + current_index(), emu.memType.nesDebug) == 0x80, "exploding chest is consumed")
        assert_result(H.read_text(0x2342) == "YOU OPEN THE ANCIENT CHEST", "explosion title")
        assert_result(H.read_text(0x2362) == "IT EXPLODES" and H.read_text(0x2382) == "STRENGTH DECREASED", "explosion messages")
        emu.write(STRENGTH, 1, emu.memType.nesMemory)
        setup_explosion()
    elseif frame == 220 then
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 1, "fatal explosion enters game-over mode")
        assert_result(H.read_text(0x2342) == "GAME OVER" and H.read_text(0x2362) == "PRESS A TO RESTART", "explosion game-over message")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    elseif frame > 250 then
        print("RESULT timeout")
        emu.stop(1)
    end
end, emu.eventType.endFrame)
