local frame = 0
local pulse = 0
local held = {}
local failures = 0
local book_x = 0
local book_y = 0

local function label(name)
    return emu.getLabelAddress(name .. "@0").address
end
local MAP = label("map")
local X = label("player_x")
local Y = label("player_y")
local Z = label("player_z")

local function position()
    return emu.read(X, emu.memType.nesDebug), emu.read(Y, emu.memType.nesDebug), emu.read(Z, emu.memType.nesDebug)
end

local function press(buttons)
    held = buttons
    pulse = 2
end

local function cell_addr(x, y)
    return 0x2000 + 32 * (3 + 3 * y) + 3 + 3 * x
end

local function set_next_cell(dx, cell)
    local x, y, z = position()
    x = (x + dx) % 6
    emu.write(MAP + z * 36 + y * 6 + x, 0x80 | cell, emu.memType.nesMemory)
end

local function tiles(addr)
    return emu.read(addr, emu.memType.nesPpuDebug), emu.read(addr + 1, emu.memType.nesPpuDebug), emu.read(addr + 32, emu.memType.nesPpuDebug), emu.read(addr + 33, emu.memType.nesPpuDebug)
end

local function assert_result(ok, text)
    if not ok then failures = failures + 1 end
    print(string.format("%s %s", ok and "PASS" or "FAIL", text))
end

local function check_book_visible()
    local x, y = position()
    local nw, ne, sw, se = tiles(cell_addr(x, y))
    local inw, ine, isw, ise = tiles(0x22CD)
    assert_result(nw == 0 and ne == 0 and sw == 0 and se == 0, "current book cell is blank on map")
    assert_result(inw == 0x86 and ine == 0x87 and isw == 0x96 and ise == 0x97, "book appears in current-cell icon")
    assert_result(emu.read(0x23EB, emu.memType.nesPpuDebug) == 0x55, "book icon uses palette 1")
    book_x, book_y = x, y
end

local function check_book_restored()
    local nw, ne, sw, se = tiles(cell_addr(book_x, book_y))
    assert_result(nw == 0x86 and ne == 0x87 and sw == 0x96 and se == 0x97, "book map graphics restored after leaving")
    local inw, ine, isw, ise = tiles(0x22CD)
    assert_result(inw == 0 and ine == 0 and isw == 0 and ise == 0, "icon blank in empty cell")
    assert_result(emu.read(0x23EB, emu.memType.nesPpuDebug) == 0, "empty icon palette cleared")
end

emu.addEventCallback(function()
    if pulse > 0 then
        emu.setInput(held, 0)
        pulse = pulse - 1
        if pulse == 0 then held = {} end
    else
        emu.setInput({ left = false, right = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame >= 120 then
        local state = emu.getState()
        if state["ppu.xScroll"] ~= 0 or state["ppu.tmpVideoRamAddr"] ~= 0 then
            failures = failures + 1
            print("FAIL icon scroll")
        end
    end
    if frame == 120 then
        set_next_cell(1, 0x02)
        press({ right = true })
    elseif frame == 150 then
        check_book_visible()
        assert_result(emu.read(0x22C5, emu.memType.nesPpuDebug) == 0x12 and emu.read(0x22E5, emu.memType.nesPpuDebug) == 0x06, "commands use shifted addresses")
        set_next_cell(1, 0x00)
        press({ right = true })
    elseif frame == 180 then
        check_book_restored()
        press({ left = true })
    elseif frame == 210 then
        check_book_visible()
        press({ right = true })
    elseif frame == 240 then
        check_book_restored()
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
