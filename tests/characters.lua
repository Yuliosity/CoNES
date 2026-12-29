local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local failures = 0
local start_x = 0
local start_y = 0
local start_z = 0

local MAP = H.label("map")
local X = H.label("player_x")
local Y = H.label("player_y")
local Z = H.label("player_z")
local RNG = H.label("rng_state")
local CHARACTER = H.label("character_type")
local STRENGTH = H.label("strength")
local INTELLIGENCE = H.label("intelligence")
local DEXTERITY = H.label("dexterity")

local START_STATS = {
    { 20, 10, 15 },
    { 10, 15, 20 },
    { 15, 20, 10 },
}
local SPRITE_TILES = { 0x05, 0x09, 0x0D }
local SPRITE_PALETTES = { 1, 3, 0 }
local POOL_SEEDS = { [0] = { 2, 1 }, [2] = { 2, 128 }, [4] = { 1, 1 } }

local function press(buttons)
    held = buttons
    pulse = 2
end

local function assert_result(ok, text)
    if not H.assert_result(ok, text) then failures = failures + 1 end
end

local function check_stats(stats, label)
    assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == stats[1] and H.read_hud(0x22DC) == stats[1], label .. " strength=" .. stats[1])
    assert_result(emu.read(INTELLIGENCE, emu.memType.nesDebug) == stats[2] and H.read_hud(0x22FC) == stats[2], label .. " intelligence=" .. stats[2])
    assert_result(emu.read(DEXTERITY, emu.memType.nesDebug) == stats[3] and H.read_hud(0x231C) == stats[3], label .. " dexterity=" .. stats[3])
end

local function check_character(character_type, label)
    assert_result(emu.read(CHARACTER, emu.memType.nesDebug) == character_type, label .. " type=" .. character_type)
    check_stats(START_STATS[character_type + 1], label)
    local base = SPRITE_TILES[character_type + 1]
    assert_result(emu.read(1, emu.memType.nesSpriteRam) == base and emu.read(5, emu.memType.nesSpriteRam) == base + 2, string.format("%s metasprite=%02X,%02X", label, base, base + 2))
    assert_result(emu.read(2, emu.memType.nesSpriteRam) == SPRITE_PALETTES[character_type + 1] and emu.read(6, emu.memType.nesSpriteRam) == SPRITE_PALETTES[character_type + 1], label .. " sprite palette")
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local z = emu.read(Z, emu.memType.nesDebug)
    assert_result(x == start_x and y == start_y and z == start_z, label .. " does not move player")
end

local function setup_pool(outcome, stats)
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local z = emu.read(Z, emu.memType.nesDebug)
    emu.write(MAP + z * 36 + y * 6 + x, 0x89, emu.memType.nesMemory)
    emu.write(STRENGTH, stats[1], emu.memType.nesMemory)
    emu.write(INTELLIGENCE, stats[2], emu.memType.nesMemory)
    emu.write(DEXTERITY, stats[3], emu.memType.nesMemory)
    emu.write(RNG, POOL_SEEDS[outcome][1], emu.memType.nesMemory)
    emu.write(RNG + 1, POOL_SEEDS[outcome][2], emu.memType.nesMemory)
    press({ a = true })
end

emu.addEventCallback(function()
    if pulse > 0 then
        emu.setInput(held, 0)
        pulse = pulse - 1
        if pulse == 0 then held = {} end
    else
        emu.setInput({ a = false, left = false, right = false, select = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        start_x = emu.read(X, emu.memType.nesDebug)
        start_y = emu.read(Y, emu.memType.nesDebug)
        start_z = emu.read(Z, emu.memType.nesDebug)
        check_character(0, "Champion")
        setup_pool(0, { 40, 20, 30 })
    elseif frame == 150 then
        check_stats({ 40, 20, 30 }, "Champion strength cap")
        setup_pool(2, { 40, 20, 30 })
    elseif frame == 180 then
        check_stats({ 40, 20, 30 }, "Champion intelligence cap")
        setup_pool(4, { 40, 20, 30 })
    elseif frame == 210 then
        check_stats({ 40, 20, 30 }, "Champion dexterity cap")
        press({ select = true, right = true })
    elseif frame == 240 then
        check_character(1, "Bandit")
        setup_pool(0, { 20, 30, 40 })
    elseif frame == 270 then
        check_stats({ 20, 30, 40 }, "Bandit strength cap")
        setup_pool(2, { 20, 30, 40 })
    elseif frame == 300 then
        check_stats({ 20, 30, 40 }, "Bandit intelligence cap")
        setup_pool(4, { 20, 30, 40 })
    elseif frame == 330 then
        check_stats({ 20, 30, 40 }, "Bandit dexterity cap")
        press({ select = true, right = true })
    elseif frame == 360 then
        check_character(2, "Shamaness")
        setup_pool(0, { 30, 40, 20 })
    elseif frame == 390 then
        check_stats({ 30, 40, 20 }, "Shamaness strength cap")
        setup_pool(2, { 30, 40, 20 })
    elseif frame == 420 then
        check_stats({ 30, 40, 20 }, "Shamaness intelligence cap")
        setup_pool(4, { 30, 40, 20 })
    elseif frame == 450 then
        check_stats({ 30, 40, 20 }, "Shamaness dexterity cap")
        press({ select = true, right = true })
    elseif frame == 480 then
        check_character(0, "Select+Right wraps to Champion")
        press({ select = true, left = true })
    elseif frame == 510 then
        check_character(2, "Select+Left wraps to Shamaness")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    elseif frame > 540 then
        print("RESULT timeout")
        emu.stop(1)
    end
end, emu.eventType.endFrame)
