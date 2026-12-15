-- Keep rapid selections from stacking multiple copies of the sound.
local clickSound
function dyomInterfaceClick()
    if isElement(clickSound) then stopSound(clickSound) end
    clickSound = playSound("client/click.mp3")
    if clickSound then setSoundVolume(clickSound, 0.5) end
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
