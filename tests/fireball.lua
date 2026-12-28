local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local failures = 0

local MAP = H.label("map")
local X = H.label("player_x")
local Y = H.label("player_y")
local Z = H.label("player_z")
local RNG = H.label("rng_state")
local INTELLIGENCE = H.label("intelligence")
local DEXTERITY = H.label("dexterity")
local IN_BATTLE = H.label("in_battle")
local IN_SPELL_MENU = H.label("in_spell_menu")

local function position()
    return emu.read(X, emu.memType.nesDebug), emu.read(Y, emu.memType.nesDebug), emu.read(Z, emu.memType.nesDebug)
end

local function current_address()
    local x, y, z = position()
    return MAP + z * 36 + y * 6 + x
end

local function current_hp()
    return (emu.read(current_address(), emu.memType.nesDebug) & 7) + 1
end

local function current_boss_hp()
    return (emu.read(current_address(), emu.memType.nesDebug) & 0x0F) + 1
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

local function seed(low, high)
    emu.write(RNG, low, emu.memType.nesMemory)
    emu.write(RNG + 1, high, emu.memType.nesMemory)
end

local function cast_fireball()
    press({ b = true })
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
        emu.setInput({ a = false, b = false, right = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        emu.write(INTELLIGENCE, 5, emu.memType.nesMemory)
        emu.write(DEXTERITY, 0, emu.memType.nesMemory)
        set_next_cell(0x7F)
    elseif frame == 150 then
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "Fireball encounter starts battle")
        seed(10, 1)
        cast_fireball()
    elseif frame == 180 then
        assert_result(emu.read(IN_SPELL_MENU, emu.memType.nesDebug) == 1, "Fireball menu opens")
        press({ right = true })
    elseif frame == 210 then
        press({ a = true })
    elseif frame == 260 then
        assert_result(emu.read(INTELLIGENCE, emu.memType.nesDebug) == 4, "Fireball costs one intelligence")
        assert_result(current_hp() == 4, "post-cost Fireball deals four damage")
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "nonlethal Fireball leaves monster alive")
        assert_result(H.read_text(0x2342) == "YOUR SPELL HITS", "Fireball hit message")

        emu.write(INTELLIGENCE, 5, emu.memType.nesMemory)
        emu.write(DEXTERITY, 40, emu.memType.nesMemory)
        set_next_cell(0x1F)
    elseif frame == 310 then
        seed(10, 1)
        cast_fireball()
    elseif frame == 340 then
        press({ right = true })
    elseif frame == 370 then
        press({ a = true })
    elseif frame == 420 then
        local damage = 16 - current_boss_hp()
        assert_result(damage >= 7 and damage <= 10, string.format("Fireball plus physical damage=%d", damage))
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "high-DEX Fireball is nonlethal")
        assert_result(H.read_text(0x2342) == "YOU HIT A MONSTER", "high-DEX physical hit message")

        emu.write(DEXTERITY, 0, emu.memType.nesMemory)
        emu.write(INTELLIGENCE, 5, emu.memType.nesMemory)
        set_next_cell(0x7F)
    elseif frame == 470 then
        seed(1, 1)
        cast_fireball()
    elseif frame == 500 then
        press({ right = true })
    elseif frame == 530 then
        press({ a = true })
    elseif frame == 580 then
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 0 and emu.read(current_address(), emu.memType.nesDebug) == 0x80, "lethal Fireball clears monster")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    elseif frame > 610 then
        print("RESULT timeout")
        emu.stop(1)
    end
end, emu.eventType.endFrame)
