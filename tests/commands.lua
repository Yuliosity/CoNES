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
local DIRTY = label("commands_dirty")
local IN_BATTLE = label("in_battle")

local function position()
    return emu.read(X, emu.memType.nesDebug), emu.read(Y, emu.memType.nesDebug), emu.read(Z, emu.memType.nesDebug)
end

local function set_next_cell(cell_type)
    local x, y, z = position()
    emu.write(MAP + z * 36 + y * 6 + ((x + 1) % 6), 0x80 | cell_type, emu.memType.nesMemory)
    held = { right = true }
    pulse = 2
end

local function glyph(tile)
    if tile == 0 then return " " end
    if tile >= 1 and tile <= 26 then return string.char(64 + tile) end
    if tile >= 32 and tile <= 41 then return string.char(48 + tile - 32) end
    return string.format("<%02X>", tile)
end

local function read_command(addr)
    local result = ""
    for i = 0, 7 do result = result .. glyph(emu.read(addr + i, emu.memType.nesPpuDebug)) end
    return (result:gsub("%s+$", ""))
end

local function check_commands(label, expected1, expected2)
    local command1 = read_command(0x22C4)
    local command2 = read_command(0x22E4)
    local x, y, z = position()
    local cell = emu.read(MAP + z * 36 + y * 6 + x, emu.memType.nesDebug)
    local ok = command1 == expected1 and command2 == expected2 and emu.read(DIRTY, emu.memType.nesDebug) == 0
    if not ok then failures = failures + 1 end
    print(string.format("%s %s | %s | %s | pos=%d,%d,%d cell=%02X", ok and "PASS" or "FAIL", label, command1, command2, x, y, z, cell))
end

emu.addEventCallback(function()
    if pulse > 0 then
        emu.setInput(held, 0)
        pulse = pulse - 1
        if pulse == 0 then held = {} end
    else
        emu.setInput({ right = false }, 0)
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
        check_commands("empty", "", "FLARE")
        set_next_cell(0x40)
    elseif frame == 150 then
        check_commands("monster", "FIGHT", "CAST")
        emu.write(IN_BATTLE, 0, emu.memType.nesMemory)
        set_next_cell(0x04)
    elseif frame == 180 then
        check_commands("stairs up", "GO UP", "FLARE")
        set_next_cell(0x05)
    elseif frame == 210 then
        check_commands("stairs down", "GO DOWN", "FLARE")
        set_next_cell(0x01)
    elseif frame == 240 then
        check_commands("chest", "OPEN", "FLARE")
        set_next_cell(0x02)
    elseif frame == 270 then
        check_commands("book", "READ", "FLARE")
        set_next_cell(0x09)
    elseif frame == 300 then
        check_commands("pool", "DRINK", "FLARE")
        set_next_cell(0x08)
    elseif frame == 330 then
        check_commands("orb", "GAZE", "FLARE")
        set_next_cell(0x03)
    elseif frame == 360 then
        check_commands("vendor", "TRADE", "FLARE")
        set_next_cell(0x24)
    elseif frame == 390 then
        check_commands("gold", "PICK UP", "FLARE")
        set_next_cell(0x30)
    elseif frame == 420 then
        check_commands("unique item", "PICK UP", "FLARE")
        set_next_cell(0x1F)
    elseif frame == 450 then
        check_commands("final boss", "FIGHT", "CAST")
        emu.write(IN_BATTLE, 0, emu.memType.nesMemory)
        set_next_cell(0x00)
    elseif frame == 480 then
        check_commands("empty again", "", "FLARE")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
