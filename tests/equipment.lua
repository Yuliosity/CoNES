local frame = 0
local pulse = 0
local held = {}
local failures = 0
local gold_before = 0
local function label(name)
    return emu.getLabelAddress(name .. "@0").address
end
local MAP = label("map")
local X = label("player_x")
local Y = label("player_y")
local Z = label("player_z")
local GOLD = label("gold")
local WEAPON = label("weapon")
local ARMOR = label("armor")
local RNG = label("rng_state")
local weapon_palettes = { 1, 2, 3, 1 }
local armor_palettes = { 1, 2, 3, 3 }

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

local function setup_chest(outcome)
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local z = emu.read(Z, emu.memType.nesDebug)
    emu.write(MAP + z * 36 + y * 6 + x, 0x81, emu.memType.nesMemory)
    local seeds = { [0] = { 2, 1 }, { 1, 64 }, { 2, 128 }, { 1, 192 }, { 1, 1 }, { 2, 64 }, { 1, 128 } }
    emu.write(RNG, seeds[outcome][1], emu.memType.nesMemory)
    emu.write(RNG + 1, seeds[outcome][2], emu.memType.nesMemory)
    gold_before = emu.read(GOLD, emu.memType.nesDebug)
    held = { a = true }
    pulse = 2
end

local function check_chest_consumed()
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local z = emu.read(Z, emu.memType.nesDebug)
    return emu.read(MAP + z * 36 + y * 6 + x, emu.memType.nesDebug) == 0x80
end

local function check_equipment(kind, level)
    local is_weapon = kind == "weapon"
    local actual_level = emu.read(is_weapon and WEAPON or ARMOR, emu.memType.nesDebug)
    local base_tile = (is_weapon and 0x20 or 0x28) + level * 2
    local palette = (is_weapon and weapon_palettes or armor_palettes)[level + 1]
    local oam_index = is_weapon and 212 or 228
    local base_y = is_weapon and 120 or 144
    local ok = actual_level == level
    for part = 0, 3 do
        local index = oam_index + part * 4
        local expected_y = base_y + (part >= 2 and 8 or 0)
        local expected_x = 216 + (part % 2) * 8
        local expected_tile = base_tile + (part % 2) + (part >= 2 and 16 or 0)
        ok = ok and emu.read(index, emu.memType.nesSpriteRam) == expected_y
        ok = ok and emu.read(index + 1, emu.memType.nesSpriteRam) == expected_tile
        ok = ok and emu.read(index + 2, emu.memType.nesSpriteRam) == palette
        ok = ok and emu.read(index + 3, emu.memType.nesSpriteRam) == expected_x
    end
    if not ok then failures = failures + 1 end
    print(string.format("%s %s level=%d tile=%02X palette=%d", ok and "PASS" or "FAIL", kind, actual_level, base_tile, palette))
end

local function check_upgrade(kind, level, text)
    check_equipment(kind, level)
    local line = read_text(0x2362)
    local ok = line == text and check_chest_consumed()
    if not ok then failures = failures + 1 end
    print(string.format("%s chest upgrade text | %s", ok and "PASS" or "FAIL", line))
end

local function check_gold(wide)
    local line = read_text(0x2362)
    local amount = line:match(wide and "^INSIDE YOU FIND (%d%d) GOLD$" or "^INSIDE YOU FIND ([1-6]) GOLD$")
    local delta = emu.read(GOLD, emu.memType.nesDebug) - gold_before
    local ok = amount ~= nil and tonumber(amount) == delta and check_chest_consumed()
    if not ok then failures = failures + 1 end
    print(string.format("%s chest gold amount=%s delta=%d | %s", ok and "PASS" or "FAIL", tostring(amount), delta, line))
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
    if frame >= 120 then
        local state = emu.getState()
        if state["ppu.xScroll"] ~= 0 or state["ppu.tmpVideoRamAddr"] ~= 0 then
            failures = failures + 1
            print(string.format("FAIL scroll f=%d", frame))
        end
    end

    if frame == 120 then
        check_equipment("weapon", 0)
        check_equipment("armor", 0)
        setup_chest(1)
    elseif frame == 150 then
        check_upgrade("weapon", 1, "YOU FIND A BETTER WEAPON")
        setup_chest(1)
    elseif frame == 180 then
        check_upgrade("weapon", 2, "YOU FIND A BETTER WEAPON")
        setup_chest(1)
    elseif frame == 210 then
        check_upgrade("weapon", 3, "YOU FIND A BETTER WEAPON")
        setup_chest(1)
    elseif frame == 240 then
        check_equipment("weapon", 3)
        check_gold(true)
        setup_chest(2)
    elseif frame == 270 then
        check_upgrade("armor", 1, "YOU FIND A BETTER ARMOUR")
        setup_chest(2)
    elseif frame == 300 then
        check_upgrade("armor", 2, "YOU FIND A BETTER ARMOUR")
        setup_chest(2)
    elseif frame == 330 then
        check_upgrade("armor", 3, "YOU FIND A BETTER ARMOUR")
        setup_chest(2)
    elseif frame == 360 then
        check_equipment("armor", 3)
        check_gold(true)
        setup_chest(4)
    elseif frame == 390 then
        check_gold(false)
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
