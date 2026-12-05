local frame = 0
local next_frame = 150
local pulse = 0
local held = {}
local failures = 0
local state = "normal_encounter"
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
local STRENGTH = label("strength")
local INTELLIGENCE = label("intelligence")
local DEXTERITY = label("dexterity")
local IN_BATTLE = label("in_battle")
local GAME_OVER = label("game_over")
local RNG = label("rng_state")

local function position()
    return emu.read(X, emu.memType.nesDebug), emu.read(Y, emu.memType.nesDebug), emu.read(Z, emu.memType.nesDebug)
end

local function press(buttons)
    held = buttons
    pulse = 2
end

local function set_next_cell(cell_type)
    local x, y, z = position()
    emu.write(MAP + z * 36 + y * 6 + ((x + 1) % 6), 0x80 | cell_type, emu.memType.nesMemory)
    press({ right = true })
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

local function read_command(addr)
    local result = ""
    for i = 0, 7 do result = result .. glyph(emu.read(addr + i, emu.memType.nesPpuDebug)) end
    return (result:gsub("%s+$", ""))
end

local function read_hud(addr)
    return (emu.read(addr, emu.memType.nesPpuDebug) - 0x30) * 10 + emu.read(addr + 1, emu.memType.nesPpuDebug) - 0x30
end

local function assert_result(ok, label)
    if not ok then failures = failures + 1 end
    print(string.format("%s %s", ok and "PASS" or "FAIL", label))
end

local function current_empty()
    local x, y, z = position()
    return emu.read(MAP + z * 36 + y * 6 + x, emu.memType.nesDebug) == 0x80
end

local function check_reward(label)
    local line = read_text(0x2362)
    local amount = tonumber(line:match("^YOU GET (%d+) GOLD$") or "")
    local delta = emu.read(GOLD, emu.memType.nesDebug) - gold_before
    assert_result(amount ~= nil and amount == delta and delta > 0 and current_empty(), label .. " reward and cleared cell")
end

local function force_counterattack()
    emu.write(RNG, 3, emu.memType.nesMemory)
    emu.write(RNG + 1, 1, emu.memType.nesMemory)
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
    if frame >= 120 then
        local ppu = emu.getState()
        if ppu["ppu.xScroll"] ~= 0 or ppu["ppu.tmpVideoRamAddr"] ~= 0 then
            failures = failures + 1
            print(string.format("FAIL scroll f=%d", frame))
        end
    end

    if frame == 120 then
        gold_before = emu.read(GOLD, emu.memType.nesDebug)
        set_next_cell(0x7F)
    elseif frame == next_frame then
        if state == "normal_encounter" then
            assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "monster encounter starts battle")
            assert_result(read_hud(0x22D1) == 8 and read_hud(0x22F1) == 6 and read_hud(0x2311) == 14, "monster HP/AP/IQ HUD")
            assert_result(read_hud(0x22DA) == 20 and read_hud(0x22FA) == 20 and read_hud(0x231A) == 20, "player stat HUD")
            assert_result(read_command(0x22C4) == "FIGHT" and read_command(0x22E4) == "CAST", "battle commands")
            emu.write(DEXTERITY, 40, emu.memType.nesMemory)
            emu.write(WEAPON, 3, emu.memType.nesMemory)
            state = "normal_fight"
            press({ a = true })
        elseif state == "normal_fight" then
            if emu.read(IN_BATTLE, emu.memType.nesDebug) == 1 then
                press({ a = true })
            else
                assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 20, "high DEX prevents counterattacks")
                check_reward("normal monster")
                gold_before = emu.read(GOLD, emu.memType.nesDebug)
                set_next_cell(0x1F)
                state = "boss_encounter"
            end
        elseif state == "boss_encounter" then
            assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "boss encounter starts battle")
            assert_result(read_hud(0x22D1) == 16 and read_hud(0x22F1) == 27 and read_hud(0x2311) == 32, "boss HP/AP/IQ HUD")
            emu.write(INTELLIGENCE, 40, emu.memType.nesMemory)
            state = "boss_fight"
            press({ b = true })
        elseif state == "boss_fight" then
            if emu.read(IN_BATTLE, emu.memType.nesDebug) == 1 then
                press({ b = true })
            else
                check_reward("boss")
                assert_result(read_hud(0x22D1) == 0, "boss HUD clears after victory")
                set_next_cell(0x40)
                state = "counter_encounter"
            end
        elseif state == "counter_encounter" then
            assert_result(emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "counterattack monster encounter")
            emu.write(DEXTERITY, 0, emu.memType.nesMemory)
            emu.write(STRENGTH, 20, emu.memType.nesMemory)
            emu.write(ARMOR, 0, emu.memType.nesMemory)
            force_counterattack()
            state = "counter_hit"
            press({ a = true })
        elseif state == "counter_hit" then
            assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 19 and emu.read(IN_BATTLE, emu.memType.nesDebug) == 1, "enemy counterattack damages player")
            emu.write(STRENGTH, 1, emu.memType.nesMemory)
            force_counterattack()
            state = "death"
            press({ a = true })
        elseif state == "death" then
            assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 0, "defeat clamps strength to zero")
            assert_result(emu.read(GAME_OVER, emu.memType.nesDebug) == 1 and emu.read(IN_BATTLE, emu.memType.nesDebug) == 0, "game-over state")
            assert_result(read_text(0x2342) == "GAME OVER" and read_hud(0x22DA) == 0, "game-over text and strength HUD")
            print(string.format("RESULT failures=%d", failures))
            emu.stop(failures)
        end
        next_frame = frame + 30
    end
    if frame > 900 then
        print("RESULT timeout state=" .. state)
        emu.stop(1)
    end
end, emu.eventType.endFrame)
