local H = {}

function H.label(name)
    return emu.getLabelAddress(name .. "@0").address
end

function H.glyph(tile)
    if tile == 0 then return " " end
    if tile >= 1 and tile <= 26 then return string.char(64 + tile) end
    if tile == 0x1B then return ":" end
    if tile == 0x1C then return "," end
    if tile == 0x1D then return "-" end
    if tile == 0x1E then return "." end
    if tile == 0x1F then return "?" end
    if tile >= 0x20 and tile <= 0x29 then return string.char(48 + tile - 0x20) end
    return string.format("<%02X>", tile)
end

function H.read_text(addr, length)
    length = length or 30
    local result = ""
    for i = 0, length - 1 do result = result .. H.glyph(emu.read(addr + i, emu.memType.nesPpuDebug)) end
    return (result:gsub("%s+$", ""))
end

function H.read_command(addr)
    return H.read_text(addr, 8)
end

function H.read_hud(addr)
    return (emu.read(addr, emu.memType.nesPpuDebug) - 0x30) * 10 + emu.read(addr + 1, emu.memType.nesPpuDebug) - 0x30
end

function H.assert_result(ok, text)
    print(string.format("%s %s", ok and "PASS" or "FAIL", text))
    return ok
end

return H
