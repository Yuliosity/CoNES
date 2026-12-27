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
local STRENGTH = H.label("strength")
local INTELLIGENCE = H.label("intelligence")
local DEXTERITY = H.label("dexterity")
local IN_BATTLE = H.label("in_battle")
local IN_SPELL_MENU = H.label("in_spell_menu")
local STUCK = H.label("monster_stuck")

local function position()
    return emu.read(X, emu.memType.nesDebug), emu.read(Y, emu.memType.nesDebug), emu.read(Z, emu.memType.nesDebug)
end

local function current_index()
    local x, y, z = position()
    return z * 36 + y * 6 + x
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

local function assert_result(ok, text)
    if not H.assert_result(ok, text) then failures = failures + 1 end
end

local function check_web_visible()
    local y0 = emu.read(24, emu.memType.nesSpriteRam)
    local y1 = emu.read(28, emu.memType.nesSpriteRam)
    local tile0 = emu.read(25, emu.memType.nesSpriteRam)
    local tile1 = emu.read(29, emu.memType.nesSpriteRam)
    local x0 = emu.read(27, emu.memType.nesSpriteRam)
    local x1 = emu.read(31, emu.memType.nesSpriteRam)
    assert_result(y0 == 176 and y1 == 176 and tile0 == 0x41 and tile1 == 0x43 and x0 == 104 and x1 == 112, "Web metasprite overlays monster icon")
end

local function check_web_hidden()
    assert_result(emu.read(24, emu.memType.nesSpriteRam) == 0xFF and emu.read(28, emu.memType.nesSpriteRam) == 0xFF, "Web metasprite is hidden")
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
        emu.write(DEXTERITY, 0, emu.memType.nesMemory)
        set_next_cell(0x7F)
    elseif frame == 150 then
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "Web test encounter starts battle")
        seed(1, 1)
        press({ b = true })
    elseif frame == 180 then
        assert_result(emu.read(IN_SPELL_MENU, emu.memType.nesDebug) == 1, "B opens spell menu")
        press({ a = true })
    elseif frame == 230 then
        assert_result(emu.read(IN_SPELL_MENU, emu.memType.nesDebug) == 0, "casting closes spell menu")
        assert_result(emu.read(INTELLIGENCE, emu.memType.nesDebug) == 19, "Web costs one intelligence")
        assert_result(emu.read(STUCK + current_index(), emu.memType.nesDebug) == 4, "Web starts five-turn duration after attack")
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 20, "Web suppresses counterattack")
        assert_result(H.read_text(0x2382) == "STUCK IN THE WEB", "Web status message")
        check_web_visible()
        seed(10, 1)
        set_next_cell(0x00)
    elseif frame == 280 then
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 0, "Webbed escape leaves battle")
        assert_result(emu.read(STUCK + current_index(), emu.memType.nesDebug) == 0, "destination has no Web state")
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 20, "Webbed escape prevents counterattack")
        assert_result(H.read_text(0x2342) == "YOU ESCAPE THE BATTLE" and H.read_text(0x2382) == "STUCK IN THE WEB", "Webbed escape message")
        check_web_hidden()
        press({ left = true })
    elseif frame == 330 then
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "re-engagement starts battle")
        assert_result(emu.read(STUCK + current_index(), emu.memType.nesDebug) == 3, "Web persists on the original monster")
        check_web_visible()
        press({ a = true })
    elseif frame == 380 then
        assert_result(emu.read(STUCK + current_index(), emu.memType.nesDebug) == 2, "Web duration decreases")
        press({ a = true })
    elseif frame == 430 then
        assert_result(emu.read(STUCK + current_index(), emu.memType.nesDebug) == 1, "Web reaches final turn")
        press({ a = true })
    elseif frame == 480 then
        assert_result(emu.read(STUCK + current_index(), emu.memType.nesDebug) == 0, "Web expires")
        assert_result(H.read_text(0x2382) == "THE WEB JUST BROKE", "Web break message")
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 20, "Expiring turn still suppresses counterattack")
        check_web_hidden()
        seed(3, 1)
        press({ a = true })
    elseif frame == 530 then
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) < 20, "Normal counterattack resumes after Web")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    elseif frame > 560 then
        print("RESULT timeout")
        emu.stop(1)
    end
end, emu.eventType.endFrame)
