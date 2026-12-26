local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local failures = 0
local tile_writes = 0
local attr_writes = 0
local first_attr_after_tile = -1
local attr_addresses = {}
local row_addr_writes = 0
local last_addr = 0
local latch = false

local MAP = H.label("map")
local Z = H.label("player_z")
local ACTION = H.label("action")

local function is_floor_row_addr(address)
    for y = 0, 5 do
        local top = 0x2063 + y * 0x60
        if address == top or address == top + 0x20 then return true end
    end
    return false
end

local function press_debug()
    held = { select = true, a = true }
    pulse = 2
end

emu.addMemoryCallback(function(address, value)
    if address == 0x2002 then
        latch = false
    elseif address == 0x2006 then
        if latch then
            last_addr = (last_addr & 0xFF00) | value
            if emu.read(ACTION, emu.memType.nesDebug) == 2 and is_floor_row_addr(last_addr) then
                row_addr_writes = row_addr_writes + 1
            end
        else
            last_addr = (last_addr & 0x00FF) | (value << 8)
        end
        latch = not latch
    elseif address == 0x2007 then
        if last_addr >= 0x23C0 and last_addr <= 0x23FF and last_addr ~= 0x23EB then
            attr_writes = attr_writes + 1
            if first_attr_after_tile < 0 then first_attr_after_tile = tile_writes end
            attr_addresses[#attr_addresses + 1] = last_addr
        elseif last_addr >= 0x2000 and last_addr < 0x23C0 then
            tile_writes = tile_writes + 1
        end
        last_addr = (last_addr + 1) & 0x3FFF
    end
end, emu.callbackType.write, 0x2000, 0x2007)

emu.addEventCallback(function()
    if pulse > 0 then
        emu.setInput(held, 0)
        pulse = pulse - 1
        if pulse == 0 then held = {} end
    else
        emu.setInput({ select = false, a = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        local z = emu.read(Z, emu.memType.nesDebug)
        for i = 0, 35 do emu.write(MAP + z * 36 + i, 0x81, emu.memType.nesMemory) end
        tile_writes = 0
        attr_writes = 0
        first_attr_after_tile = -1
        attr_addresses = {}
        row_addr_writes = 0
        press_debug()
    elseif frame == 210 then
        local ok = attr_writes == 25 and row_addr_writes == 12 and first_attr_after_tile == 36 and first_attr_after_tile < tile_writes
        for row = 0, 4 do
            for column = 0, 4 do
                local expected = 0x23E0 - row * 8 + column
                if attr_addresses[row * 5 + column + 1] ~= expected then ok = false end
            end
        end
        if not ok then failures = failures + 1 end
        print(string.format("%s redraw_order tiles=%d attrs=%d row_addrs=%d first_attr_after_tile=%d", ok and "PASS" or "FAIL", tile_writes, attr_writes, row_addr_writes, first_attr_after_tile))
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
