-- Lua 5.1. Drive the client HUD without MTA.
local handlers, now, sounds, loads = {}, 0, 0, 0
local sw, sh, texture = 1920, 1080, {}
local image, lines
local failedTexture = {}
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
    if path == "client/ui/mission-failed.png" then loads=loads+1; return failedTexture end
    assert(path == "client/ui/mission-passed.png")
    loads = loads + 1
    return texture
end
function dxDrawImage(x, y, w, h, material, _, _, _, color)
    assert((material == texture or material == failedTexture) and not image)
    assert(math.abs(x + w / 2 - sw / 2) < 0.01 and x >= 0)
    assert(math.abs(w / h - 1600 / 220) < 0.01 and y + h < sh * 0.43)
    image = {material=material,width = w, alpha = color[4]}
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
assert(image.material == failedTexture and lines[1] == "Time expired" and sounds == 2 and loads == 2)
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
passed({})
assert(not time and #lines==0)
local result={reward="Reward: $100",stopwatch=65}
passed(result)
assert(not time and lines[1]=="Reward: $100   |   Time: 1:05")
result.elapsed=65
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
assert(not time and image.material==failedTexture and lines[1]=="Time expired")
print("Optional mission completion time, style and timer details passed.")

utf8 = utf8 or {len=string.len}
dofile("modules/options.lua")
local function ending(value) return DyomOptions.read(DyomOptions.endingText,value) end
assert(ending(nil)=="" and ending("one\r\ntwo~n~three")=="one\ntwo~n~three")
assert(not ending("1~n~2\n3\n4") and not ending("a\tb") and not ending({}))
assert(ending(string.rep("a",180)) and not ending(string.rep("a",181)))

dofile("client/textcolors.lua")
assert(DyomText.convert("#ffaa00OK")=="#FFFFFFOK")
function dxGetTextWidth(text,scale) return #text*9*scale end
function dxGetFontHeight(scale) return 18*scale end
function bitExtract(color,offset) return color[4-offset/8] end
function dxDrawRectangle(_,_,_,_,_,post) assert(post) end
function dxDrawText(text,_,y,_,bottom,_,scale,_,_,_,_,_,post,coded)
    if coded then lines[#lines+1]={text=text,y=y,bottom=bottom,post=post,scale=scale} end
end
local custom="#ffaa00Done~n~~g~Bonus\n~s~OK"
render(now+6001)
now=14000
dyomPreviewEnding(true,custom,function() return true end)
render(14100)
assert(image and sounds==2 and #lines==1 and lines[1].post)
assert(lines[1].text=="#FFFFFF#ffaa00Done\n#3CB93CBonus\n#FFFFFFOK")
render(17100)
assert(not image and #lines==0)
banner("MISSION PASSED!","Reward: $100 | 00:25",6000,false,false,false,custom)
render(17500)
assert(image and #lines==2 and not lines[1].post and lines[1].bottom < lines[2].y)
render(24000)
dyomPreviewEnding(false,custom,function() return true end)
render(24100)
assert(image.material==failedTexture and loads==2 and #lines==1 and lines[1].post)
localPlayer={}
banner("MISSION FAILED","Time expired",3500,localPlayer,42,"Dock",custom)
render(29000)
assert(image.material==failedTexture and #lines==3 and lines[1].bottom < lines[2].y and lines[2].bottom < lines[3].y)
assert(lines[2].text:find("Time expired") and lines[3].text:find("Resume at Dock"))
localPlayer={}
render(30000)
assert(lines[3].text:find("Waiting for the host"))
print("Custom mission endings, validation, preview, payout and retry layout passed.")
