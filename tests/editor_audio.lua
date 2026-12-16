-- Lua 5.1, from the repository root.
resourceRoot,root = {},{}
local hovers=0
function addEvent() end
local handlers, active, plays, stops = {}, false, 0, 0
function addEventHandler(name, target, fn)
    assert(target == resourceRoot or target==root)
    handlers[name] = fn
end
function dyomEditorPreviewing() return active end
function getElementType(element) return element.kind end
function guiGridListGetSelectedItem(grid) return grid.row end
function isElement(sound) return sound and sound.playing end
function stopSound(sound)
    stops = stops + 1
    sound.playing = false
end
function playSound(path, loop)
    if path=="client/hover.mp3" then hovers=hovers+1; return {playing=true,hover=true} end
    assert(path == "client/click.mp3" and not loop)
    plays = plays + 1
    return {playing = true}
end
local volumes = 0
function setSoundVolume(sound, volume)
    if sound.hover then assert(volume==0.5); return end
    assert(sound.playing and volume == 0.5)
    volumes = volumes + 1
end

dofile("client/editor_audio.lua")
local click = handlers.onClientGUIClick
source = {kind = "gui-button"}
click("left","up")
active = true
click("left","down")
click("right","up")
source = {kind = "gui-staticimage"}
click("left","up")
source = {kind = "gui-gridlist", row = -1}
click("left","up")
assert(plays == 0)
source.row = 0
click("left","up")
for _,kind in ipairs({"gui-button","gui-checkbox","gui-tab","gui-scrollbar"}) do
    source = {kind = kind}
    click("left","up")
end
handlers.onClientGUIComboBoxAccepted()
assert(plays == 6 and volumes == plays and stops == plays - 1)
function isCursorShowing() return true end
function isMTAWindowActive() return false end
function guiGetEnabled(e) return e.enabled end
function guiGetVisible() return true end
local render=handlers.onClientRender
source={kind="gui-button",playing=true,enabled=true}
handlers.onClientMouseEnter()
render(); render()
assert(hovers==1)
dyomHover(source); render()
assert(hovers==1)
handlers.onClientMouseLeave()
render()
source.enabled=false
handlers.onClientMouseEnter()
render()
assert(hovers==1)
for i=1,5 do dyomHover("menu:1"); render() end
assert(hovers==2)
dyomHover("menu:2"); render()
assert(hovers==3 and plays==6)
render()
dyomHover("menu:2"); render()
assert(hovers==4)

DyomSounds.start(function() end,function() return true end)
assert(DyomSounds.toggle("hover"))
dyomHover("menu:3"); render()
source={kind="gui-button",playing=true,enabled=true}
handlers.onClientMouseEnter(); render()
click("left","up")
assert(hovers==4 and plays==7)
assert(DyomSounds.toggle("click") and DyomSounds.toggle("hover"))
dyomHover("menu:4"); render()
dyomInterfaceClick()
click("left","up")
assert(hovers==5 and plays==7)
assert(DyomSounds.toggle("click"))
dyomInterfaceClick()
assert(plays==8)

local paths={}
function playSound(path) paths[#paths+1]=path; return {playing=true} end
assert(DyomSounds.toggle("missionSaved"))
dyomPlayEffect("missionSaved")
dyomPlayEffect("openEditor")
assert(#paths==1 and paths[1]=="client/openeditor.wav")
assert(DyomSounds.toggle("openEditor") and DyomSounds.toggle("missionSaved"))
dyomPlayEffect("missionSaved")
dyomPlayEffect("openEditor")
assert(#paths==2 and paths[2]=="client/missionsaved.wav")

local levels={}
function setSoundVolume(_,volume) levels[paths[#paths]]=volume end
assert(DyomSounds.setVolume("hover",0))
dyomPlayEffect("hover")
assert(#paths==2)
assert(DyomSounds.setVolume("hover",17) and DyomSounds.setVolume("click",83))
dyomHover("menu:5"); render()
dyomInterfaceClick()
dyomPlayEffect("missionPassed")
assert(levels["client/hover.mp3"]==0.17 and levels["client/click.mp3"]==0.83)
assert(levels["client/missionpassed.mp3"]==0.5)
print("Editor click, native and DX hover, independent volume and mute preferences passed.")
