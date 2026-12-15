-- Run from the repository root. Key binds (chat, other resources' keys) are off while one of our text boxes has
-- the focus, the check repeats when a box gets the focus, and the old mode returns when the resource stops.
resourceRoot = {}
local handlers = {}
function addEventHandler(event,_,fn) handlers[event] = fn end
function isElement(e) return type(e) == "table" end
function getElementType(e) return e.kind end
local mode = "allow_binds"
function guiGetInputMode() return mode end
function guiSetInputMode(m) mode = m end
dofile("client/input_mode.lua")
handlers.onClientResourceStart()
assert(mode == "no_binds_when_editing","binds are off while typing in a box")
mode = "allow_binds" -- another resource switched it back
source = {kind="gui-button"}; handlers.onClientGUIFocus()
assert(mode == "allow_binds","a button does not change it")
source = {kind="gui-edit"}; handlers.onClientGUIFocus()
assert(mode == "no_binds_when_editing","focusing one of our text boxes protects typing again")
mode = "no_binds" -- the classic menu while typing: left alone
handlers.onClientGUIFocus()
assert(mode == "no_binds","a stricter mode is kept")
mode = "no_binds_when_editing"
handlers.onClientResourceStop()
assert(mode == "allow_binds","the previous mode comes back")
print("Input mode: binds off while typing in our text boxes passed.")
