-- Lua 5.1, from the repository root.
resourceRoot = {}
local handlers, active, plays, stops = {}, false, 0, 0
function addEventHandler(name, target, fn)
    assert(target == resourceRoot)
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
    assert(path == "client/click.mp3" and not loop)
    plays = plays + 1
    return {playing = true}
end
local volumes = 0
function setSoundVolume(sound, volume)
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
print("Editor click sound passed.")
