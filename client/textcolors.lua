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

-- Objective, subtitle and cutscene text: "_" never shows. DYOM missions use a lone "_" for "no text" and "_" for
-- spaces; it becomes a space, and text that is only spaces is no text at all.
function DyomText.clean(text)
    if type(text) ~= "string" then return text end
    text = text:gsub("_", " ")
    if not text:find("%S") then return "" end
    return text
end

-- MTA colour-coded text (#RRGGBB) for dxDrawText(..., colorCoded = true).
-- base = {r,g,b} is the colour used at the start and after ~s~.
function DyomText.convert(text, base, allowHex)
    text = tostring(text or "")
    if not allowHex then text = text:gsub("#%x%x%x%x%x%x", "") end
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

-- MTA disables automatic wrapping for colour-coded text. Lay out all layers once.
function DyomText.captionLayout(text, box, width, maxHeight, baseScale)
    local zoom = DyomTextScale or 1
    if box and box.text==text and box.zoom==zoom and box.width==width
        and box.maxHeight==maxHeight and box.baseScale==baseScale then return box end
    local body = text:gsub("#%x%x%x%x%x%x", "")
    local font = "default-bold"
    local scale = baseScale * zoom
    local function layout()
        local lines,line = {},""
        local function fits(value)
            return dxGetTextWidth(DyomText.strip(value),scale,font)<=width
        end
        local function flush()
            lines[#lines+1],line = line,""
        end
        for paragraph in (body:gsub("~n~","\n").."\n"):gmatch("(.-)\n") do
            for word in paragraph:gmatch("%S+") do
                if line~="" and not fits(line.." "..word) then flush() end
                if line~="" then line=line.." " end
                if fits(word) then line=line..word
                else
                    local i=1
                    while i<=#word do
                        local token=word:match("^~%a~",i) or word:match("^.[\128-\191]*",i)
                        if not fits(line..token) then flush() end
                        line=line..token
                        i=i+#token
                    end
                end
            end
            flush()
        end
        return {text=text,zoom=zoom,width=width,maxHeight=maxHeight,baseScale=baseScale,
            body=table.concat(lines,"\n"),
            h=#lines*dxGetFontHeight(scale,font),scale=scale/zoom,font=font}
    end
    box=layout()
    while box.h>maxHeight and scale>0.5 do
        scale=scale*0.9
        box=layout()
    end
    return box
end

-- Draw behind the outline, keeping the offset visible even at low resolutions.
function DyomText.shadow(plain,x1,y1,x2,y2,alpha,scale,font,ax,ay,stroke,postGUI)
    local _,height=guiGetScreenSize()
    local offset=math.max(stroke+1,math.floor(height/540+0.5))
    dxDrawText(plain,x1+offset,y1+offset,x2+offset,y2+offset,
        tocolor(0,0,0,math.floor(alpha*0.7+0.5)),scale,font,ax,ay,false,false,postGUI or false)
end

-- Drop-in outlined drawing with colour codes.
function DyomText.draw(text, x1, y1, x2, y2, color, scale, font, ax, ay, postGUI, allowHex)
    scale = scale * (DyomTextScale or 1)
    local alpha = bitExtract(color, 24, 8)
    local black = tocolor(0, 0, 0, alpha)
    local coded = DyomText.convert(text, unpack24(color), allowHex)
    local plain = coded:gsub("#%x%x%x%x%x%x", "")
    DyomText.shadow(plain,x1,y1,x2,y2,alpha,scale,font,ax,ay,1,postGUI)
    for ox = -1, 1 do
        for oy = -1, 1 do
            if ox ~= 0 or oy ~= 0 then
                dxDrawText(plain, x1 + ox, y1 + oy, x2 + ox, y2 + oy, black, scale, font, ax, ay, false, false, postGUI or false)
            end
        end
    end
    dxDrawText(coded, x1, y1, x2, y2, tocolor(255, 255, 255, alpha), scale, font, ax, ay, false, false, postGUI or false, true)
end
