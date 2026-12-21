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

local time, subTop
function dxGetFontHeight(scale) return scale*20 end
function dxGetTextWidth(text,scale) return #text*scale*12 end
function DyomText.shadow() end
function dxDrawText(text,left,_,right,bottom,color,scale,font,ax,ay)
    if color[1]==0 then return end
    assert(font=="pricedown" and color[1]==210 and color[2]==210 and color[3]==210)
    assert(ax=="center" and ay=="bottom" and (left+right)/2==sw/2)
    assert(math.abs(dxGetFontHeight(scale)-sh*0.065*1.5*0.85*0.60)<0.001)
    assert(bottom-dxGetFontHeight(scale)>sh*0.426)
    time={text=text,bottom=bottom,alpha=color[4]}
end
function DyomText.draw(text,_,top)
    subTop=top
    lines[#lines+1]=text
end
local function passed(result)
    time,subTop=nil,nil
    banner("MISSION PASSED!",result,6000)
    render(now+150)
    if time then
        assert(time.alpha==image.alpha and (not subTop or time.bottom<subTop))
    end
end
DyomView={showMissionTime=false}
local result={elapsed=65,reward="Reward: $100",stopwatch=65}
passed(result)
assert(not time and lines[1]=="Reward: $100   |   Time: 1:05")
DyomView.showMissionTime=true
passed(result)
assert(time.text=="1:05" and lines[1]=="Reward: $100")
passed({elapsed=3662,countdown=8})
assert(time.text=="1:01:02" and lines[1]=="Time left: 0:08")
passed({elapsed=92,stopwatch=60})
assert(time.text=="1:32" and lines[1]=="Time: 1:00")
passed({elapsed=0})
assert(time.text=="0:00" and #lines==0)
render(now+5600)
assert(time.text=="0:00" and time.alpha==127.5)
time=nil
banner("MISSION FAILED","Time expired",3500)
render(now+300)
assert(not time and lines[2]=="Time expired")
print("Optional mission completion time, style and timer details passed.")
