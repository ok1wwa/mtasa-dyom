-- Lua 5.1. Run the HUD with the real cutscene layout and simulated MTA font metrics.
local handlers, now, draws = {}, 0, {}
local function noop() end
addEvent, bindKey, setCameraMatrix, toggleAllControls = noop, noop, noop, noop
isPlayerHudComponentVisible, setPlayerHudComponentVisible = noop, noop
function addEventHandler(name, _, handler) handlers[name] = handler end
function guiGetScreenSize() return 640, 480 end
function getTickCount() return now end
function tocolor(...) return {...} end
function dxGetTextWidth(text, scale) return #text * 13 * scale end
function dxGetFontHeight(scale) return 24 * scale end
function dxDrawText(text, left, top, right, bottom, color, scale, font, ax, ay)
    assert(font == "pricedown" and right - left >= dxGetTextWidth(text, scale))
    if text == "Checkpoint set!" then
        assert(ax == "center" and ay == "center")
        assert(right - left == 640 and bottom - top == 480)
    else
        assert(ax == "right" and ay == "bottom" and right <= 640 and bottom <= 480)
    end
    draws[#draws + 1] = {text=text, right=right, bottom=bottom, color=color, scale=scale}
end
DyomMissionAssets = {translate=function(text) return text end}
dofile("client/textcolors.lua")
dofile("client/cutscene.lua")
local renderCutscene = handlers.onClientRender
dofile("client/hud.lua")
local function render(tick)
    now, draws = tick, {}
    handlers.onClientRender()
    return draws[#draws]
end

local play = handlers["dyom:playStarted"]
handlers["dyom:started"](nil, {}, "Loading")
assert(not render(1000))
play(nil, {}, "  ~r~Los~n~Santos #FFFFFF ")
local title = render(1200)
assert(title.text == "Los Santos" and title.right > 610 and title.bottom > 450)
assert(#draws == 10 and draws[1].color[1] == 0 and draws[1].color[4] == 89 and draws[2].color[4] == 127.5)
assert(title.color[1] > title.color[2] and title.color[4] == 127.5)
assert(render(1400).color[4] == 255)
assert(render(6600).color[4] == 127.5 and not render(7000))

play(nil, {}, "Rap Invasion", false, " ~g~#FF0000Mission~n~Maker ")
local credit=render(7200)
local gold=draws[10]
assert(#draws==20 and credit.text=="Mission Maker" and gold.text=="Rap Invasion")
local blockHeight=dxGetFontHeight(gold.scale)*1.08+dxGetFontHeight(credit.scale)*0.73
local baseline=480-480*0.035-blockHeight*0.15
assert(credit.right==gold.right and credit.bottom<480)
assert(math.abs(credit.bottom-baseline-dxGetFontHeight(gold.scale)*0.08)<0.001)
assert(math.abs(gold.bottom-baseline+dxGetFontHeight(credit.scale)*0.73)<0.001)
assert(credit.scale==gold.scale*0.6 and credit.color[4]==gold.color[4])
for i=1,3 do assert(credit.color[i]==210) end
play(nil, {}, "Solo", false, "~g~  ")
assert(render(7250).text=="Solo" and #draws==10)
play(nil, {}, "Short", false, string.rep("W",40))
assert(render(7300).scale<draws[10].scale*0.6)

DyomTextScale = 1.4
play(nil, {}, string.rep("W", 32))
assert(#render(7500).text == 32)
assert(dyomStartCutscene({mode="static", seconds=10, text="Line one~n~Line two"}))
handlers.onClientPreRender(400)
assert(render(8000).bottom < 480 * 0.89 - 18 - 2 * dxGetFontHeight(1.35 * DyomTextScale))
handlers["dyom:ended"]()
assert(not render(8100))
play(nil, {}, "~r~  ")
assert(not render(8600))
print("Mission title passed.")

local checkpoint = handlers["dyom:checkpointSet"]
checkpoint()
local notice = render(8650)
assert(notice.text == "Checkpoint set!" and notice.right == 640 and notice.bottom == 480)
assert(#draws == 10 and draws[1].color[1] == 0 and draws[1].color[4] == 89 and draws[2].color[4] == 127.5)
for i = 1, 4 do assert(notice.color[i] == title.color[i]) end
-- Set respawn advances after 100 ms. The next objective must not clear the notice.
handlers["dyom:objective"]("", 0, 2, 3)
assert(render(8700).color[4] == 255 and render(10500).color[4] == 255)
assert(render(10550).color[4] == 127.5 and not render(10600))
checkpoint()
assert(render(12000))
checkpoint()
assert(render(13000) and #draws == 10)
handlers["dyom:ended"]()
assert(not render(13100))
print("Checkpoint notice passed.")

-- MTA ignores wordBreak for colour-coded text. Both layers must arrive pre-wrapped.
function bitExtract(color, shift) return color[({[0]=3,[8]=2,[16]=1,[24]=4})[shift]] end
dxDrawRectangle = noop
DyomAudio, setCameraTarget = {stop=noop}, noop
local outlines, foreground = {}, nil
function dxDrawText(text, left, top, right, bottom, color, scale, font, ax, ay, clip, wrap, post, coded)
    assert(not wrap and ax == "center" and ay == "bottom")
    if coded then
        assert(text:find("#5F8CE1Cash:"))
        foreground = text:gsub("#%x%x%x%x%x%x", "")
        for line in foreground:gmatch("[^\n]+") do
            assert(dxGetTextWidth(line, scale) <= right - left)
        end
        assert(math.abs(480 - top - dyomCutsceneTitleInset()) < 0.001)
    else
        outlines[#outlines+1] = text
    end
end
local dialogue = "~b~Cash:~s~ Co jest?! Ty jesteś problem, Rico! Yayo wyparowało, a ty chodzisz po tropikach."
assert(dyomStartCutscene({mode="static", seconds=10, text=dialogue}))
renderCutscene()
assert(foreground:find("\n") and foreground:gsub("\n", " ") == DyomText.strip(dialogue))
assert(#outlines == 9)
for _, outline in ipairs(outlines) do assert(outline == foreground) end
print("Wrapped cutscene dialogue and outline passed.")

for _,height in ipairs({1080,1440,2160}) do
    function guiGetScreenSize() return 1920,height end
    local layers={}
    function dxDrawText(...) layers[#layers+1]={...} end
    DyomText.draw("~r~settop~n~text",10,20,310,90,tocolor(255,255,255,200),1,"default-bold","center","bottom")
    local shadow=layers[1]
    local offset=math.floor(height/540+0.5)
    assert(#layers==10 and shadow[1]=="settop\ntext" and shadow[6][4]==140)
    for i=2,5 do assert(shadow[i]==layers[10][i]+offset) end
    assert(layers[9][6][4]==200 and layers[10][6][4]==200)
end

-- Keep the credit and its shadow on screen even at 4K.
function dyomCutsceneTitleInset() return 0 end
for _,height in ipairs({720,1080,1440,2160}) do
    function guiGetScreenSize() return height*16/9,height end
    function dxDrawText(_,_,_,_,bottom,_,scale)
        assert(bottom <= height)
        draws[#draws+1]={bottom=bottom,scale=scale}
    end
    dofile("client/hud.lua")
    handlers["dyom:playStarted"](nil, {}, "Ay where is my gun?", false, "Blaze shady")
    local author=render(now+500)
    local name=draws[10]
    local h=dxGetFontHeight(name.scale)
    local expected=height-20+math.min(h*0.08,12)-(h*1.08+dxGetFontHeight(author.scale)*0.73)*0.15
    assert(math.abs(author.bottom-expected)<0.001)
    local gap=author.bottom-name.bottom-dxGetFontHeight(author.scale)*0.73
    assert(math.abs(gap-dxGetFontHeight(name.scale)*0.08)<0.001)
end
