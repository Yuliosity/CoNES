local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local failures = 0
local before = { 0, 0, 0 }
local seeds = { [0] = { 2, 1 }, { 1, 64 }, { 2, 128 }, { 1, 192 }, { 1, 1 }, { 2, 64 } }
local feelings = { "YOU FEEL STRONGER", "YOU FEEL WEAKER", "YOU FEEL SMARTER", "YOU FEEL DUMBER", "YOU FEEL NIMBLER", "YOU FEEL CLUMSIER" }

local MAP = H.label("map")
local X = H.label("player_x")
local Y = H.label("player_y")
local Z = H.label("player_z")
local RNG = H.label("rng_state")
local STATS = { H.label("strength"), H.label("intelligence"), H.label("dexterity") }
local HUD = { 0x22DC, 0x22FC, 0x231C }
local GAME_OVER = H.label("game_over_active")

local function press_a()
    held = { a = true }
    pulse = 2
end

local function setup(outcome)
    for i = 1, 3 do before[i] = emu.read(STATS[i], emu.memType.nesDebug) end
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local z = emu.read(Z, emu.memType.nesDebug)
    emu.write(MAP + z * 36 + y * 6 + x, 0x89, emu.memType.nesMemory)
    emu.write(RNG, seeds[outcome][1], emu.memType.nesMemory)
    emu.write(RNG + 1, seeds[outcome][2], emu.memType.nesMemory)
    press_a()
end




local function assert_result(ok, text)
    if not H.assert_result(ok, text) then failures = failures + 1 end
end

local function pool_intact()
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local z = emu.read(Z, emu.memType.nesDebug)
    return emu.read(MAP + z * 36 + y * 6 + x, emu.memType.nesDebug) == 0x89
end

local function check_pool(outcome)
    local stat = math.floor(outcome / 2) + 1
    local actual = emu.read(STATS[stat], emu.memType.nesDebug)
    local gain = actual - before[stat]
    local magnitude = math.abs(gain)
    local direction_ok = outcome % 2 == 0 and gain >= 0 or outcome % 2 == 1 and gain <= 0
    assert_result(direction_ok and magnitude >= 1 and magnitude <= 5, "pool stat outcome " .. outcome .. "=" .. actual)
    for i = 1, 3 do
        if i ~= stat then assert_result(emu.read(STATS[i], emu.memType.nesDebug) == before[i], "other stat unchanged " .. i) end
    end
    assert_result(H.read_hud(HUD[stat]) == actual, "pool stat HUD=" .. actual)
    assert_result(H.read_text(0x2342) == "YOU DRINK FROM THE POOL" and H.read_text(0x2362) == feelings[outcome + 1], "pool message: " .. feelings[outcome + 1])
    assert_result(pool_intact(), "pool remains reusable")
    assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 0, "pool outcome is nonfatal")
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
        check_pool(0)
        setup(1)
    elseif frame == 180 then
        check_pool(1)
        setup(2)
    elseif frame == 210 then
        check_pool(2)
        setup(3)
    elseif frame == 240 then
        check_pool(3)
        setup(4)
    elseif frame == 270 then
        check_pool(4)
        setup(5)
    elseif frame == 300 then
        check_pool(5)
        emu.write(STATS[1], 39, emu.memType.nesMemory)
        setup(0)
    elseif frame == 330 then
        check_pool(0)
        assert_result(emu.read(STATS[1], emu.memType.nesDebug) == 40, "pool strength caps at 40")
        emu.write(STATS[2], 1, emu.memType.nesMemory)
        setup(3)
    elseif frame == 360 then
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 1, "zero intelligence causes game over")
        assert_result(H.read_text(0x2342) == "GAME OVER", "pool game-over message")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
