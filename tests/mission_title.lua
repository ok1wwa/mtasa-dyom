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
function dxDrawText(text, _, _, right, bottom, color, scale, font, ax, ay)
    assert(font == "pricedown" and ax == "right" and ay == "bottom")
    assert(right <= 640 and bottom <= 480 and right >= dxGetTextWidth(text, scale))
    draws[#draws + 1] = {text=text, right=right, bottom=bottom, color=color}
end
DyomMissionAssets = {translate=function(text) return text end}
dofile("client/textcolors.lua")
dofile("client/cutscene.lua")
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
assert(#draws == 9 and draws[1].color[1] == 0 and draws[1].color[4] == 127.5)
assert(title.color[1] > title.color[2] and title.color[4] == 127.5)
assert(render(1400).color[4] == 255)
assert(render(6600).color[4] == 127.5 and not render(7000))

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
