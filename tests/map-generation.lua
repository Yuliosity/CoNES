local frame = 0
local failures = 0

local function label(name)
    return emu.getLabelAddress(name .. "@0").address
end
local MAP = label("map")

local function assert_result(ok, text)
    if not ok then failures = failures + 1 end
    print(string.format("%s %s", ok and "PASS" or "FAIL", text))
end

local function cell(z, index)
    return emu.read(MAP + z * 36 + index, emu.memType.nesDebug) & 0x7F
end

local function check_map()
    -- Unique items and the safe start are deliberate port-specific guarantees.
    local artefacts = { 0, 0, 0, 0, 0, 0, 0, 0 }
    local boss_count = 0
    for z = 0, 5 do
        for i = 0, 35 do
            local value = cell(z, i)
            if value >= 0x30 and value <= 0x37 then
                artefacts[value - 0x30 + 1] = artefacts[value - 0x30 + 1] + 1
            elseif value == 0x1F then
                boss_count = boss_count + 1
            end
        end
    end
    for item_type = 1, 8 do
        assert_result(artefacts[item_type] == 1, string.format("unique item %d appears once", item_type - 1))
    end
    assert_result(boss_count == 1, "final boss appears once")

    for z = 0, 5 do
        local up = 0
        local down = 0
        local vendors = 0
        local orbs = 0
        local pools = 0
        local warps = 0
        local sinkholes = 0
        local linked_up = true
        local linked_down = true
        for i = 0, 35 do
            local value = cell(z, i)
            if value == 0x04 then
                up = up + 1
                if cell((z + 1) % 6, i) ~= 0x05 then linked_up = false end
            elseif value == 0x05 then
                down = down + 1
                if cell((z + 5) % 6, i) ~= 0x04 then linked_down = false end
            elseif value == 0x03 then
                vendors = vendors + 1
            elseif value == 0x08 then
                orbs = orbs + 1
            elseif value == 0x09 then
                pools = pools + 1
            elseif value == 0x06 then
                warps = warps + 1
            elseif value == 0x07 then
                sinkholes = sinkholes + 1
            end
        end
        -- ConE1 permits failed placements; only upper bounds and links are invariant.
        assert_result(up <= 2 and down <= 2, string.format("floor %d stair counts=%d,%d", z + 1, up, down))
        assert_result(linked_up and linked_down, string.format("floor %d stairs are reciprocal", z + 1))
        assert_result(vendors <= 2 and orbs <= 1 and pools <= 1, string.format("floor %d vendor/orb/pool counts=%d,%d,%d", z + 1, vendors, orbs, pools))
        assert_result(warps <= 2 and sinkholes <= 2, string.format("floor %d warp and sinkhole counts=%d,%d", z + 1, warps, sinkholes))
    end
end

emu.addEventCallback(function()
    frame = frame + 1
    if frame == 120 then
        check_map()
        print(string.format("RESULT failures=%d", failures))
        emu.stop(failures)
    elseif frame > 150 then
        print("RESULT timeout")
        emu.stop(1)
    end
end, emu.eventType.endFrame)
