local frame = 0
local pulse = 0
local held = {}
local failures = 0
local monitor = false
local visible_writes = 0
local visible_oam = 0
local bad_scroll = 0
local death_x = 0
local death_y = 0
local death_z = 0

local function label(name)
    return emu.getLabelAddress(name .. "@0").address
end
local MAP = label("map")
local X = label("player_x")
local Y = label("player_y")
local Z = label("player_z")
local STRENGTH = label("strength")
local INTELLIGENCE = label("intelligence")
local DEXTERITY = label("dexterity")
local GOLD = label("gold")
local CURSES = label("curses")
local ARTEFACTS = label("artefacts")
local WEAK_COUNT = label("weak_count")
local IN_BATTLE = label("in_battle")
local IN_SHOP = label("in_shop")
local GAME_OVER = label("game_over_active")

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

emu.addMemoryCallback(function(address, value)
    if monitor and (address == 0x2005 or address == 0x2007) then
        local state = emu.getState()
        local scanline = state["ppu.scanline"]
        local rendering = state["ppu.mask.backgroundEnabled"] or state["ppu.mask.spritesEnabled"]
        if rendering and scanline >= 0 and scanline < 240 then visible_writes = visible_writes + 1 end
    end
end, emu.callbackType.write, 0x2000, 0x2007)

emu.addMemoryCallback(function(address, value)
    if monitor then
        local scanline = emu.getState()["ppu.scanline"]
        if scanline >= 0 and scanline < 240 then visible_oam = visible_oam + 1 end
    end
end, emu.callbackType.write, 0x4014, 0x4014)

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
    if frame >= 120 and frame < 200 then
        local state = emu.getState()
        if state["ppu.xScroll"] ~= 0 or state["ppu.tmpVideoRamAddr"] ~= 0 then bad_scroll = bad_scroll + 1 end
    end

    if frame == 120 then
        emu.write(MAP + current_index(), 0x88, emu.memType.nesMemory)
        emu.write(STRENGTH, 1, emu.memType.nesMemory)
        emu.write(GOLD, 17, emu.memType.nesMemory)
        emu.write(CURSES, 0x1F, emu.memType.nesMemory)
        emu.write(ARTEFACTS, 0xFF, emu.memType.nesMemory)
        emu.write(WEAK_COUNT, 7, emu.memType.nesMemory)
        monitor = true
        press({ a = true })
    elseif frame == 170 then
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 1, "fatal action enters game-over mode")
        assert_result(read_text(0x2342) == "GAME OVER", "central game-over title")
        assert_result(read_text(0x2362) == "PRESS A TO RESTART", "restart prompt")
        death_x, death_y, death_z = position()
        press({ right = true })
    elseif frame == 200 then
        local x, y, z = position()
        assert_result(x == death_x and y == death_y and z == death_z, "game-over mode ignores movement")
        assert_result(visible_writes == 0 and visible_oam == 0, string.format("game-over timing visible_writes=%d visible_oam=%d", visible_writes, visible_oam))
        assert_result(bad_scroll == 0, string.format("game-over scroll stability failures=%d", bad_scroll))
        monitor = false
        press({ a = true })
    elseif frame == 250 then
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 0, "A returns to main mode")
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 20 and emu.read(INTELLIGENCE, emu.memType.nesDebug) == 20 and emu.read(DEXTERITY, emu.memType.nesDebug) == 20, "restart resets player stats")
        assert_result(emu.read(GOLD, emu.memType.nesDebug) == 0 and emu.read(CURSES, emu.memType.nesDebug) == 0 and emu.read(ARTEFACTS, emu.memType.nesDebug) == 0 and emu.read(WEAK_COUNT, emu.memType.nesDebug) == 0, "restart resets inventory and curses")
        assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 0 and emu.read(IN_SHOP, emu.memType.nesDebug) == 0, "restart leaves battle and shop state")
        assert_result(emu.read(MAP + current_index(), emu.memType.nesDebug) == 0x80, "restart creates a known safe empty cell")
        assert_result(read_text(0x2342) == "THIS ROOM IS EMPTY", "restart restores initial room message")
        local x, y, z = position()
        emu.write(MAP + z * 36 + y * 6 + ((x + 1) % 6), 0x80, emu.memType.nesMemory)
        death_x = x
        press({ right = true })
    elseif frame == 300 then
        local x = position()
        assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 0 and x == (death_x + 1) % 6, "restarted game accepts movement")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
