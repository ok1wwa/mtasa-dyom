-- Only built-in DYOM cues use these local preferences. Mission audio is separate.
DyomSounds = {}
local files = {
    hover="client/hover.mp3", click="client/click.mp3", checkpoint="client/checkpoint.mp3",
    openEditor="client/openeditor.wav", missionSaved="client/missionsaved.wav", missionPassed="client/missionpassed.mp3"
}
local muted, volumes, save = {}, {}

local function percent(value)
    return math.max(0,math.min(100,math.floor(value+0.5)))
end

function DyomSounds.start(read,write)
    save = write
    for id in pairs(files) do
        muted[id] = read("sound_"..id) == "false"
        volumes[id] = percent(tonumber(read("volume_"..id) or "") or 50)
    end
end

function DyomSounds.enabled(id)
    return not muted[id]
end

function DyomSounds.toggle(id)
    muted[id] = not muted[id]
    return save("sound_"..id,tostring(not muted[id]))
end

function DyomSounds.volume(id)
    return volumes[id] or 50
end

function DyomSounds.setVolume(id,value)
    volumes[id] = percent(value)
    return save("volume_"..id,tostring(volumes[id]))
end

function dyomPlayEffect(id)
    local volume = DyomSounds.volume(id)
    if muted[id] or volume==0 then return end
    local sound = playSound(files[id])
    if sound then setSoundVolume(sound, volume/100) end
    return sound
end

-- Respawn advances after 100 ms. Let its cue finish across objective changes.
addEvent("dyom:respawnSound", true)
addEventHandler("dyom:respawnSound", resourceRoot, function()
    if not DyomAudio.globalMuted then dyomPlayEffect("checkpoint") end
end)

-- Keep rapid selections from stacking multiple copies of the sound.
local clickSound
function dyomInterfaceClick()
    if isElement(clickSound) then stopSound(clickSound) end
    clickSound = dyomPlayEffect("click")
end

function dyomEditorClick()
    if dyomEditorPreviewing() or (DyomHome and DyomHome.inMenu()) then dyomInterfaceClick() end
end

-- DX controls and the classic menu call dyomEditorClick directly.
addEventHandler("onClientGUIClick", resourceRoot, function(button, state)
    if button ~= "left" or (state and state ~= "up") then return end
    local kind = getElementType(source)
    if kind == "gui-button" or kind == "gui-checkbox" or kind == "gui-tab"
        or kind == "gui-scrollbar" or (kind == "gui-gridlist" and guiGridListGetSelectedItem(source) >= 0) then
        dyomEditorClick()
    end
end, true, "high")
addEventHandler("onClientGUIComboBoxAccepted", resourceRoot, dyomEditorClick)

-- Native controls and DX can overlap (notably context menus). Resolve a single
-- target after drawing, using stable identities even when a row is rebuilt.
local native,dx,previous,hoverSound
function dyomHover(id) dx=id end
addEventHandler("onClientMouseEnter",resourceRoot,function()
    local kind=getElementType(source)
    if kind=="gui-button" or kind=="gui-checkbox" or kind=="gui-tab" or kind=="gui-radiobutton" or kind=="gui-combobox" then
        native=source
    end
end)
addEventHandler("onClientMouseLeave",resourceRoot,function()
    if native==source then native=nil end
end)
addEventHandler("onClientRender",root,function()
    local target=dx
    dx=nil
    if not isCursorShowing() or isMTAWindowActive() then
        previous,native=nil,nil
        return
    end
    if not target and isElement(native) and guiGetVisible(native) and guiGetEnabled(native)
        and dyomEditorPreviewing() then target=native end
    if previous==target then return end
    previous=target
    if not target then return end
    if isElement(hoverSound) then stopSound(hoverSound) end
    hoverSound=dyomPlayEffect("hover")
end,true,"low-1000")
