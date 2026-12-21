local frame = 0
local pulse = 0
local held = {}
local failures = 0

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

local function press(buttons)
    held = buttons
    pulse = 2
end

local function current_index()
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local z = emu.read(Z, emu.memType.nesDebug)
    return z * 36 + y * 6 + x
end

local function set_state(artefacts, curses)
    emu.write(ARTEFACTS, artefacts, emu.memType.nesMemory)
    emu.write(CURSES, curses, emu.memType.nesMemory)
end

local function setup_book(seed, artefacts, curses, fill_known)
    if fill_known then
        for i = 0, 215 do
            emu.write(MAP + i, emu.read(MAP + i, emu.memType.nesDebug) | 0x80, emu.memType.nesMemory)
        end
    end
    emu.write(MAP + current_index(), 0x82, emu.memType.nesMemory)
    emu.write(RNG, seed[1], emu.memType.nesMemory)
    emu.write(RNG + 1, seed[2], emu.memType.nesMemory)
    set_state(artefacts, curses)
    press({ a = true })
end

local function setup_pickup(artefact_type, artefacts, curses)
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local z = emu.read(Z, emu.memType.nesDebug)
    local index = z * 36 + y * 6 + ((x + 1) % 6)
    emu.write(MAP + index, 0xB0 | artefact_type, emu.memType.nesMemory)
    set_state(artefacts, curses)
    press({ right = true })
end

local function glyph(tile)
    if tile == 0 then return " " end
    if tile >= 1 and tile <= 26 then return string.char(64 + tile) end
    return string.format("<%02X>", tile)
end

local function read_text(addr)
    local result = ""
    for i = 0, 29 do result = result .. glyph(emu.read(addr + i, emu.memType.nesPpuDebug)) end
    return (result:gsub("%s+$", ""))
end

local function assert_result(ok, text)
    if not ok then failures = failures + 1 end
    print(string.format("%s %s", ok and "PASS" or "FAIL", text))
end

local function check_book(line3)
    assert_result(read_text(0x2342) == "YOU READ THE BOOK", "cursed book title")
    assert_result(read_text(0x2362) == "THIS BOOK IS CURSED", "cursed book result")
    assert_result(read_text(0x2382) == line3, "curse message: " .. line3)
end

emu.addEventCallback(function()
    if pulse > 0 then
        emu.setInput(held, 0)
        pulse = pulse - 1
        if pulse == 0 then held = {} end
    else
        emu.setInput({ a = false, right = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        setup_book({ 1, 224 }, 0, 0, true)
    elseif frame == 170 then
        check_book("NOW YOU ARE BLIND")
        assert_result(emu.read(CURSES, emu.memType.nesDebug) == 0x01, "Blindness uses the Opal bit")
        local forgotten = true
        for i = 0, 215 do
            if (emu.read(MAP + i, emu.memType.nesDebug) & 0x80) ~= 0 then forgotten = false end
        end
        assert_result(forgotten, "Blindness clears all 216 known flags")
        assert_result((emu.read(MAP + current_index(), emu.memType.nesDebug) & 0x7F) == 0, "cursed book is still consumed")
        setup_book({ 1, 208 }, 0x02, 0, false)
    elseif frame == 220 then
        check_book("A PEARL PROTECTS YOU")
        assert_result(emu.read(CURSES, emu.memType.nesDebug) == 0, "matching artefact prevents Forgetfulness")
        assert_result(emu.read(MAP + current_index(), emu.memType.nesDebug) == 0x80, "protected book remains known and consumed")
        setup_book({ 113, 230 }, 0x40, 0, false)
    elseif frame == 270 then
        check_book("A SIGN PROTECTS YOU")
        assert_result(emu.read(CURSES, emu.memType.nesDebug) == 0, "Sign prevents Lethargy")
        setup_pickup(0, 0, 0x01)
    elseif frame == 320 then
        assert_result((emu.read(ARTEFACTS, emu.memType.nesDebug) & 0x01) ~= 0, "Opal collected")
        assert_result(emu.read(CURSES, emu.memType.nesDebug) == 0, "Opal cleanses Blindness")
        assert_result(read_text(0x2342) == "YOU FOUND AN ARTEFACT", "cleansing pickup title")
        assert_result(read_text(0x2362) == "YOU ARE NO LONGER" and read_text(0x2382) == "BLIND", "cleansing pickup message")
        setup_pickup(6, 0, 0x23)
    elseif frame == 370 then
        assert_result((emu.read(ARTEFACTS, emu.memType.nesDebug) & 0x40) ~= 0, "Goldsign collected")
        assert_result(emu.read(CURSES, emu.memType.nesDebug) == 0x20, "Sign clears curses 1-5 but leaves Bookstuck")
        assert_result(read_text(0x2362) == "IT CURES EVERYTHING" and read_text(0x2382) == "", "Sign cleansing message")
        setup_book({ 1, 192 }, 0, 0x20, false)
    elseif frame == 420 then
        check_book("NOW YOU ARE UNLUCKY")
        assert_result(emu.read(CURSES, emu.memType.nesDebug) == 0x30, "new curses coexist with Bookstuck")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
