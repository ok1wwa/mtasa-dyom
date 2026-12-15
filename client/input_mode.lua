-- Typing in a text box (objective texts, names, numbers) must not trigger key binds: T opened the chat, and
-- other resources' keys fired too (P the admin panel, B the handling editor). MTA's "no_binds_when_editing"
-- turns all binds off while a GUI edit box or memo has the focus. It is one setting for the whole game, so it is
-- checked again whenever one of our boxes gets the focus (another resource may have changed it meanwhile), and
-- the previous mode comes back when the resource stops. The classic menu, which draws its own text field,
-- switches binds off itself while typing (client/classic_menu.lua).

local previous

local function editing(element)
    local kind = isElement(element) and getElementType(element)
    return kind == "gui-edit" or kind == "gui-memo" or kind == "gui-combobox"
end

local function protect()
    if guiGetInputMode() == "allow_binds" then guiSetInputMode("no_binds_when_editing") end
end

addEventHandler("onClientResourceStart", resourceRoot, function()
    previous = guiGetInputMode()
    protect()
end)

addEventHandler("onClientGUIFocus", resourceRoot, function()
    if editing(source) then protect() end
end)

addEventHandler("onClientResourceStop", resourceRoot, function()
    if previous and guiGetInputMode() == "no_binds_when_editing" then guiSetInputMode(previous) end
end)
