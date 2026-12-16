-- Lua 5.1. Drive the client HUD without MTA.
local handlers, now, sounds, loads = {}, 0, 0, 0
local sw, sh, texture = 1920, 1080, {}
local image, lines
function guiGetScreenSize() return sw, sh end
function addEvent() end
function addEventHandler(name, _, handler) handlers[name] = handler end
function getTickCount() return now end
function tocolor(r, g, b, a) return {r, g, b, a} end
function playSound(path)
    return path
end
local expected = "client/checkpoint.mp3"
function setSoundVolume(path, volume)
    assert(path == expected and volume == 0.5)
    sounds = sounds + 1
end
function dxCreateTexture(path)
    assert(path == "client/ui/mission-passed.png")
    loads = loads + 1
    return texture
end
function dxDrawImage(x, y, w, h, material, _, _, _, color)
    assert(material == texture and not image)
    assert(math.abs(x + w / 2 - sw / 2) < 0.01 and x >= 0)
    assert(math.abs(w / h - 1600 / 220) < 0.01 and y + h < sh * 0.43)
    image = {width = w, alpha = color[4]}
end
DyomText = {draw = function(text) lines[#lines + 1] = text end}
local function render(tick)
    now, image, lines = tick, nil, {}
    handlers.onClientRender()
end

DyomAudio = {globalMuted = true}
dofile("client/editor_audio.lua")
handlers["dyom:respawnSound"]()
assert(sounds == 0)
DyomAudio.globalMuted = false
DyomSounds.start(function() end,function() return true end)
DyomSounds.toggle("checkpoint")
handlers["dyom:respawnSound"]()
assert(sounds == 0)
DyomSounds.toggle("checkpoint")
handlers["dyom:respawnSound"]()
assert(sounds == 1)
expected, sounds = "client/missionpassed.mp3", 0
dofile("client/hud.lua")
local banner = handlers["dyom:banner"]
banner("MISSION PASSED!", "Reward: $100", 6000)
render(150)
assert(image.alpha == 127.5 and #lines == 1 and lines[1] == "Reward: $100")
local width = image.width
DyomTextScale = 1.4
render(300)
assert(image.alpha == 255 and image.width > width)
render(5750)
assert(image.alpha == 127.5)
render(6001)
assert(not image and #lines == 0 and sounds == 1)

banner("MISSION PASSED!", "", 6000)
render(6400)
assert(image and #lines == 0 and sounds == 2 and loads == 1)
banner("MISSION FAILED", "Time expired", 3500)
render(6800)
assert(not image and lines[1] == "MISSION FAILED" and lines[2] == "Time expired" and sounds == 2)
DyomSounds.toggle("missionPassed")
banner("MISSION PASSED!", "", 6000)
render(7200)
assert(image and sounds == 2)
print("Mission banner and independent checkpoint and success sounds passed.")
