local frame = 0
local pulse = 0
local held = {}
local failures = 0
local monitor = false
local action_seen = {}
local row_addr_writes = 0
local prepare_count = 0
local last_addr = 0
local latch = false

local function label(name)
    return emu.getLabelAddress(name .. "@0").address
end
local MAP = label("map")
local X = label("player_x")
local Y = label("player_y")
local Z = label("player_z")
local ARTEFACTS = label("artefacts")
local ACTION = label("action")

local function press(buttons)
    held = buttons
    pulse = 2
end

local function reset_trace()
    action_seen = {}
    row_addr_writes = 0
    prepare_count = 0
end

local function is_floor_row_addr(address)
    for y = 0, 5 do
        local top = 0x2063 + y * 0x60
        if address == top or address == top + 0x20 then return true end
    end
    return false
end

local function assert_result(ok, text)
    if not ok then failures = failures + 1 end
    print(string.format("%s %s", ok and "PASS" or "FAIL", text))
end

emu.addMemoryCallback(function(address, value)
    if monitor then action_seen[value] = true end
end, emu.callbackType.write, ACTION, ACTION)

local prepare_symbol = emu.getLabelAddress("prepare_attributes@0_0")
local prepare_address = emu.convertAddress(prepare_symbol.address, prepare_symbol.memType)
emu.addMemoryCallback(function()
    if monitor then prepare_count = prepare_count + 1 end
end, emu.callbackType.exec, prepare_address.address, prepare_address.address)

emu.addMemoryCallback(function(address, value)
    if address == 0x2002 then
        latch = false
    elseif address == 0x2006 then
        if latch then
            last_addr = (last_addr & 0xFF00) | value
            if monitor and emu.read(ACTION, emu.memType.nesDebug) == 2 and is_floor_row_addr(last_addr) then
                row_addr_writes = row_addr_writes + 1
            end
        else
            last_addr = (last_addr & 0x00FF) | (value << 8)
        end
        latch = not latch
    end
end, emu.callbackType.write, 0x2000, 0x2007)

emu.addEventCallback(function()
    if pulse > 0 then
        emu.setInput(held, 0)
        pulse = pulse - 1
        if pulse == 0 then held = {} end
    else
        emu.setInput({ select = false, a = false, right = false }, 0)
    end
end, emu.eventType.inputPolled)

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        local x = emu.read(X, emu.memType.nesDebug)
        local y = emu.read(Y, emu.memType.nesDebug)
        local z = emu.read(Z, emu.memType.nesDebug)
        emu.write(MAP + z * 36 + y * 6 + ((x + 1) % 6), 0xB7, emu.memType.nesMemory)
        press({ right = true })
    elseif frame == 150 then
        assert_result((emu.read(ARTEFACTS, emu.memType.nesDebug) & 0x80) ~= 0, "lamp acquired")
        local z = emu.read(Z, emu.memType.nesDebug)
        for i = 0, 35 do
            emu.write(MAP + z * 36 + i, 0x80, emu.memType.nesMemory)
        end
        press({ select = true, a = true })
    elseif frame == 220 then
        reset_trace()
        monitor = true
        press({ right = true })
    elseif frame == 270 then
        assert_result(not action_seen[2] and action_seen[1] and action_seen[4] and row_addr_writes == 0 and prepare_count == 0,
            string.format("known lamp movement skips full redraw and attribute preparation row_addrs=%d prepare=%d", row_addr_writes, prepare_count))

        local x = emu.read(X, emu.memType.nesDebug)
        local y = emu.read(Y, emu.memType.nesDebug)
        local z = emu.read(Z, emu.memType.nesDebug)
        emu.write(MAP + z * 36 + y * 6 + ((x + 1) % 6), 0x01, emu.memType.nesMemory)
        reset_trace()
        press({ right = true })
    elseif frame == 340 then
        assert_result(action_seen[2] and row_addr_writes == 12 and prepare_count == 1,
            string.format("newly revealed room uses full redraw actions=%s,%s,%s row_addrs=%d prepare=%d", tostring(action_seen[1]), tostring(action_seen[2]), tostring(action_seen[4]), row_addr_writes, prepare_count))
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
