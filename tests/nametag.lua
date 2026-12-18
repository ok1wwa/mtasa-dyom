local events,rects,text={}, {}, {}
local remote={visible=true,alpha=255}
localPlayer,root,resourceRoot={},{},{}
function addEventHandler(name,el,fn) events[name]=fn end
function getElementsByType(t,r,streamed) assert(streamed); return {localPlayer,remote} end
function isPlayerNametagShowing(p) return p.visible end
function setPlayerNametagShowing(p,v) assert(p==remote); p.visible=v end
function getCameraMatrix() return 0,0,0 end
function getElementAlpha(p) return p.alpha end
function getElementInterior() return 0 end
function getElementDimension(p) return p.dim or 0 end
function getPedBonePosition(p,bone) assert(bone==8); return 1,2,3 end
function getDistanceBetweenPoints3D() return 5 end
function getScreenFromWorldPosition(x,y,z) assert(z==3.3); return 100,200 end
function isLineOfSightClear() return true end
function getPlayerName() return "#112233ABC" end
function getPlayerNametagColor() return 30,100,200 end
function tocolor(...) return {...} end
function dxGetTextWidth(s) assert(s=="ABC"); return 30 end
function dxGetFontHeight() return 12 end
function dxDrawText(...) table.insert(text,{...}) end
function dxDrawRectangle(...) table.insert(rects,{...}) end
function getPedStat() return 569 end
function getPedArmor(p) return p.armor or 0 end
function getElementHealth() return 100 end
function isElement() return true end
local external
function getResourceFromName() return external end
dofile("modules/options.lua")
dofile("client/view_settings.lua")
dofile("client/nametag.lua")
local function render()
    text,rects={},{}
    events.onClientRender()
    assert(not remote.visible)
end
render()
assert(#text==2 and text[2][2]==85 and #rects==2 and rects[1][3]==42 and rects[2][3]==40)
remote.alpha=0
render()
assert(#text==0)
remote.alpha,remote.visible,remote.armor=255,true,50
render()
assert(#text==2 and #rects==4 and rects[4][3]==20)
remote.dim=2
render()
assert(#text==0)
remote.dim,external,remote.visible=0,{},true
render()
assert(#text==0)
external=nil
render()
assert(#text==2)
events.onClientResourceStop()
assert(remote.visible)
print("Nametag layout, restored visibility, armour and external renderer passed.")
