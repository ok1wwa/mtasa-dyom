-- GTA/DYOM style text colour codes for HUD text (client).
-- ~r~ red  ~g~ green  ~b~ blue  ~y~ yellow  ~p~ purple  ~w~ white  ~l~ black
-- ~s~ back to the normal colour  ~h~ lighten the current colour  ~n~ new line
DyomText = {}

local COLORS = {
    r = { 225, 60, 60 },
    g = { 60, 185, 60 },
    b = { 95, 140, 225 },
    y = { 240, 200, 75 },
    p = { 185, 105, 205 },
    w = { 255, 255, 255 },
    l = { 0, 0, 0 },
}

function DyomText.colour(code)
    local rgb = COLORS[code]
    if rgb then return unpack(rgb) end
end

local function hex(c)
    return ("#%02X%02X%02X"):format(c[1], c[2], c[3])
end

-- Plain text: all codes removed (~n~ becomes a line break). Used for the black outline.
function DyomText.strip(text)
    text = tostring(text or "")
    text = text:gsub("~n~", "\n")
    text = text:gsub("~%a~", "")
    return text
end

function DyomText.hasCodes(text)
    return tostring(text or ""):find("~%a~") ~= nil
end

-- MTA colour-coded text (#RRGGBB) for dxDrawText(..., colorCoded = true).
-- base = {r,g,b} is the colour used at the start and after ~s~.
function DyomText.convert(text, base)
    text = tostring(text or ""):gsub("#%x%x%x%x%x%x", "")   -- no raw MTA codes from mission authors
    base = base or { 255, 255, 255 }
    local current = base
    local out = { hex(base) }
    local pos = 1
    while true do
        local s, e, code = text:find("~(%a)~", pos)
        if not s then break end
        out[#out + 1] = text:sub(pos, s - 1)
        if code == "n" then
            out[#out + 1] = "\n"
        elseif code == "s" then
            current = base
            out[#out + 1] = hex(current)
        elseif code == "h" then
            current = {
                math.min(255, math.floor(current[1] + (255 - current[1]) * 0.45)),
                math.min(255, math.floor(current[2] + (255 - current[2]) * 0.45)),
                math.min(255, math.floor(current[3] + (255 - current[3]) * 0.45)),
            }
            out[#out + 1] = hex(current)
        elseif COLORS[code] then
            current = COLORS[code]
            out[#out + 1] = hex(current)
        end
        pos = e + 1
    end
    out[#out + 1] = text:sub(pos)
    return table.concat(out)
end

local function unpack24(color)
    return { bitExtract(color, 16, 8), bitExtract(color, 8, 8), bitExtract(color, 0, 8) }
end

-- Drop-in outlined drawing with colour codes.
function DyomText.draw(text, x1, y1, x2, y2, color, scale, font, ax, ay)
    scale = scale * (DyomTextScale or 1)
    local black = tocolor(0, 0, 0, 255)
    local plain = DyomText.strip(text)
    for ox = -1, 1 do
        for oy = -1, 1 do
            if ox ~= 0 or oy ~= 0 then
                dxDrawText(plain, x1 + ox, y1 + oy, x2 + ox, y2 + oy, black, scale, font, ax, ay, false, true)
            end
        end
    end
    local alpha = bitExtract(color, 24, 8)
    local coded = DyomText.convert(text, unpack24(color))
    dxDrawText(coded, x1, y1, x2, y2, tocolor(255, 255, 255, alpha), scale, font, ax, ay, false, true, false, true)
end
