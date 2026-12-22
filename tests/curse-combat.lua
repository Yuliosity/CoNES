local frame = 0
local pulse = 0
local held = {}
local failures = 0
local normal_damage = 0

local function label(name)
    return emu.getLabelAddress(name .. "@0").address
end
local MAP = label("map")
local X = label("player_x")
local Y = label("player_y")
local Z = label("player_z")
local RNG = label("rng_state")
local CURSES = label("curses")
local ARTEFACTS = label("artefacts")
local STRENGTH = label("strength")
local INTELLIGENCE = label("intelligence")
local DEXTERITY = label("dexterity")
local WEAPON = label("weapon")
local ARMOR = label("armor")
local IN_BATTLE = label("in_battle")
local GAME_OVER = label("game_over_active")

local function press(buttons)
    held = buttons
    pulse = 2
end

local function position()
    return emu.read(X, emu.memType.nesDebug), emu.read(Y, emu.memType.nesDebug), emu.read(Z, emu.memType.nesDebug)
end

local function current_address()
    local x, y, z = position()
    return MAP + z * 36 + y * 6 + x
end

local function seed(first, second)
    emu.write(RNG, first, emu.memType.nesMemory)
    emu.write(RNG + 1, second, emu.memType.nesMemory)
end

local function setup_encounter(cell_type, curses, artefacts)
    emu.write(IN_BATTLE, 0, emu.memType.nesMemory)
    emu.write(GAME_OVER, 0, emu.memType.nesMemory)
    emu.write(CURSES, curses, emu.memType.nesMemory)
    emu.write(ARTEFACTS, artefacts, emu.memType.nesMemory)
    local x, y, z = position()
    emu.write(MAP + z * 36 + y * 6 + ((x + 1) % 6), 0x80 | cell_type, emu.memType.nesMemory)
    press({ right = true })
end

local function current_hp()
    return (emu.read(current_address(), emu.memType.nesDebug) & 7) + 1
end

local function glyph(tile)
    if tile == 0 then return " " end
    if tile >= 1 and tile <= 26 then return string.char(64 + tile) end
    if tile >= 32 and tile <= 41 then return string.char(48 + tile - 32) end
    return string.format("<%02X>", tile)
end

local function read_text(addr)
    local result = ""
    for i = 0, 29 do result = result .. glyph(emu.read(addr + i, emu.memType.nesPpuDebug)) end
    return (result:gsub("%s+$", ""))
end

local function read_hud(addr)
    return (emu.read(addr, emu.memType.nesPpuDebug) - 0x30) * 10 + emu.read(addr + 1, emu.memType.nesPpuDebug) - 0x30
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
        emu.setInput({ a = false, b = false, right = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        emu.write(STRENGTH, 20, emu.memType.nesMemory)
        emu.write(DEXTERITY, 0, emu.memType.nesMemory)
        emu.write(ARMOR, 0, emu.memType.nesMemory)
        seed(10, 1)
        setup_encounter(0x40, 0x04, 0)
    elseif frame == 170 then
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 19, "Lethargy monster attacks on entry")
        assert_result(read_hud(0x22DC) == 19, "Lethargy attack updates strength HUD")
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "Lethargy encounter remains in battle")
        assert_result(read_text(0x2342) == "YOU STUMBLE UPON" and read_text(0x2362) == "GOBLIN" and read_text(0x2382) == "IT HITS YOU", "Lethargy encounter message")

        emu.write(STRENGTH, 20, emu.memType.nesMemory)
        setup_encounter(0x7F, 0x20, 0x40)
    elseif frame == 220 then
        assert_result(current_hp() == 8, "Bookstuck encounter retains monster HP")
        seed(10, 1)
        press({ a = true })
    elseif frame == 270 then
        assert_result(current_hp() == 8 and read_hud(0x22D3) == 8, "Bookstuck prevents physical damage")
        assert_result(read_text(0x2342) == "HANDS TRAPPED BY BOOK", "Bookstuck attack message")
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) < 20, "Bookstuck still allows enemy counterattack")
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "Bookstuck counterattack leaves battle active")
        emu.write(INTELLIGENCE, 40, emu.memType.nesMemory)
        emu.write(DEXTERITY, 40, emu.memType.nesMemory)
        seed(1, 1)
        press({ b = true })
    elseif frame == 320 then
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 0 and emu.read(current_address(), emu.memType.nesDebug) == 0x80, "Bookstuck allows a winning spell")

        emu.write(STRENGTH, 8, emu.memType.nesMemory)
        emu.write(INTELLIGENCE, 20, emu.memType.nesMemory)
        emu.write(DEXTERITY, 40, emu.memType.nesMemory)
        emu.write(WEAPON, 0, emu.memType.nesMemory)
        emu.write(ARMOR, 0, emu.memType.nesMemory)
        setup_encounter(0x7F, 0, 0)
    elseif frame == 370 then
        assert_result(current_hp() == 8 and emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "Bad Luck comparison encounter")
        seed(139, 3)
        press({ a = true })
    elseif frame == 420 then
        normal_damage = 8 - current_hp()
        assert_result(normal_damage == 5, string.format("normal physical damage=%d", normal_damage))
        emu.write(current_address(), 0x7F, emu.memType.nesMemory)
        emu.write(CURSES, 0x10, emu.memType.nesMemory)
        seed(139, 3)
        press({ a = true })
    elseif frame == 470 then
        local cursed_damage = 8 - current_hp()
        assert_result(cursed_damage == 1 and cursed_damage < normal_damage, string.format("Bad Luck reduces damage=%d", cursed_damage))
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "Bad Luck attack leaves surviving monster")
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 0, "combat curses are nonfatal in tested encounters")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
