function dyomPlayEffect(path)
    local sound = playSound(path)
    if sound then setSoundVolume(sound, 0.5) end
    return sound
end

-- Respawn advances after 100 ms. Let its cue finish across objective changes.
addEvent("dyom:respawnSound", true)
addEventHandler("dyom:respawnSound", resourceRoot, function()
    if not DyomAudio.globalMuted then dyomPlayEffect("client/checkpoint.mp3") end
end)

-- Keep rapid selections from stacking multiple copies of the sound.
local clickSound
function dyomInterfaceClick()
    if isElement(clickSound) then stopSound(clickSound) end
    clickSound = dyomPlayEffect("client/click.mp3")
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
    hoverSound=dyomPlayEffect("client/hover.mp3")
end,true,"low-1000")
