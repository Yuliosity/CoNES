local H = dofile((debug.getinfo(1, "S").source:match("^@(.*/)") or "") .. "helpers.lua")
local frame = 0
local pulse = 0
local held = {}
local failures = 0

local MAP = H.label("map")
local X = H.label("player_x")
local Y = H.label("player_y")
local Z = H.label("player_z")
local GOLD = H.label("gold")
local STRENGTH = H.label("strength")
local INTELLIGENCE = H.label("intelligence")
local DEXTERITY = H.label("dexterity")
local IN_SHOP = H.label("in_shop")
local SELECTION = H.label("shop_selection")

local function press(buttons)
    held = buttons
    pulse = 2
end

local function setup_vendor()
    local x = emu.read(X, emu.memType.nesDebug)
    local y = emu.read(Y, emu.memType.nesDebug)
    local z = emu.read(Z, emu.memType.nesDebug)
    emu.write(MAP + z * 36 + y * 6 + x, 0x83, emu.memType.nesMemory)
    press({ a = true })
end




local function assert_result(ok, text)
    if not H.assert_result(ok, text) then failures = failures + 1 end
end

local function check_stats(gold, strength, intelligence, dexterity)
    assert_result(emu.read(GOLD, emu.memType.nesDebug) == gold and H.read_hud(0x2218) == gold, "gold=" .. gold)
    assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == strength and H.read_hud(0x22DC) == strength, "strength=" .. strength)
    assert_result(emu.read(INTELLIGENCE, emu.memType.nesDebug) == intelligence and H.read_hud(0x22FC) == intelligence, "intelligence=" .. intelligence)
    assert_result(emu.read(DEXTERITY, emu.memType.nesDebug) == dexterity and H.read_hud(0x231C) == dexterity, "dexterity=" .. dexterity)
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
        emu.write(GOLD, 9, emu.memType.nesMemory)
        setup_vendor()
    elseif frame == 150 then
        assert_result(H.read_text(0x2342, 30) == "SORRY" and H.read_text(0x2362, 30) == "YOU ARE TOO POOR", "poor vendor message")
        assert_result(emu.read(IN_SHOP, emu.memType.nesDebug) == 0, "poor player cannot enter shop")
        emu.write(GOLD, 30, emu.memType.nesMemory)
        setup_vendor()
    elseif frame == 180 then
        assert_result(emu.read(IN_SHOP, emu.memType.nesDebug) == 1 and emu.read(SELECTION, emu.memType.nesDebug) == 0, "shop opens on strength")
        assert_result(H.read_text(0x22C5, 8) == "BUY" and H.read_text(0x22E5, 8) == "LEAVE", "shop commands")
        assert_result(H.read_text(0x2342, 30) == "POTION 3 PTS 10 GOLD" and H.read_text(0x2362, 30) == "STRENGTH", "strength menu")
        press({ a = true })
    elseif frame == 210 then
        check_stats(20, 23, 10, 15)
        assert_result(H.read_text(0x2362, 30) == "STRENGTH INCREASED", "strength purchase text")
        press({ right = true })
    elseif frame == 240 then
        assert_result(emu.read(SELECTION, emu.memType.nesDebug) == 1 and H.read_text(0x2362, 30) == "INTELLIGENCE", "intelligence selected")
        press({ a = true })
    elseif frame == 270 then
        check_stats(10, 23, 13, 15)
        press({ right = true })
    elseif frame == 300 then
        assert_result(emu.read(SELECTION, emu.memType.nesDebug) == 2 and H.read_text(0x2362, 30) == "DEXTERITY", "dexterity selected")
        press({ a = true })
    elseif frame == 330 then
        check_stats(0, 23, 13, 18)
        press({ a = true })
    elseif frame == 360 then
        check_stats(0, 23, 13, 18)
        assert_result(H.read_text(0x2362, 30) == "YOU ARE TOO POOR", "repeat purchase rejected when poor")
        emu.write(GOLD, 10, emu.memType.nesMemory)
        emu.write(SELECTION, 0, emu.memType.nesMemory)
        emu.write(STRENGTH, 38, emu.memType.nesMemory)
        press({ a = true })
    elseif frame == 390 then
        check_stats(0, 40, 13, 18)
        emu.write(GOLD, 10, emu.memType.nesMemory)
        press({ a = true })
    elseif frame == 420 then
        assert_result(emu.read(GOLD, emu.memType.nesDebug) == 10, "full stat keeps gold=10")
        assert_result(emu.read(STRENGTH, emu.memType.nesDebug) == 40 and emu.read(INTELLIGENCE, emu.memType.nesDebug) == 13 and emu.read(DEXTERITY, emu.memType.nesDebug) == 18, "full stat purchase leaves stats unchanged")
        assert_result(H.read_text(0x2342, 30) == "THIS STAT IS FULL", "full stat rejected")
        press({ b = true })
    elseif frame == 450 then
        assert_result(emu.read(IN_SHOP, emu.memType.nesDebug) == 0, "leave shop")
        assert_result(H.read_text(0x22C5, 8) == "TRADE" and H.read_text(0x22E5, 8) == "FLARE", "vendor commands restored")
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    end
end, emu.eventType.endFrame)
