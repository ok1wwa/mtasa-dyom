-- Exercise the editor's /dyomlegacy window with the actual co-op state.
local events,grids,buttons,labels,commands,sent={},{},{},{},{},{}
root,resourceRoot,localPlayer={},{},{name="Host"}
local guest,other={name="Alice"},{name="Bob"}
local function noop() end
local function no() return false end
DyomHome={inMenu=no,loggedIn=function() return true end,coopOpen=no}
DyomEditorApi={listOpen=no,testing=no}
DyomReplay={}
DyomMenuUI={tr=function(en) return en end}
function getElementsByType() return {localPlayer,guest,other} end
function getPlayerName(p) return p.name end
function isElement(e) return type(e)=="table" end
function addEventHandler(name,el,fn)
    if el==resourceRoot then events[name]=fn else el[name]=fn end
end
function addCommandHandler(name,fn) commands[name]=fn end
function triggerServerEvent(event,_,...) sent[event]={...} end
function guiGetScreenSize() return 800,600 end
local snow
function guiCreateCheckBox(_,_,_,_,title)
    assert(title=="Snow Mode")
    snow={}
    return snow
end
function guiCheckBoxSetSelected(e,on) e.checked=on end
function guiSetEnabled(e,on) e.enabled=on end
function guiCreateWindow() return {} end
function guiCreateGridList()
    local grid={}
    grids[#grids+1]=grid
    return grid
end
function guiCreateButton(_,_,_,_,name) buttons[name]={}; return buttons[name] end
function guiCreateLabel(_,y) labels[y]={}; return labels[y] end
function guiSetVisible(e,v) e.visible=v end
function guiSetText(e,text) e.text=text end
function guiGridListClear(grid) grid.rows,grid.selected={},-1 end
function guiGridListAddRow(grid) table.insert(grid.rows,{}); return #grid.rows-1 end
function guiGridListSetItemText(grid,row,col,text) grid.rows[row+1][col]=text end
function guiGridListGetSelectedItem(grid) return grid.selected end
guiGridListSetSortingEnabled,guiGridListAddColumn,guiWindowSetSizable,addEvent,showCursor=noop,noop,noop,noop,noop
dofile("client/legacy_ui.lua")
dofile("gamemode/coop.lua")
commands.dyomlegacy()
local visible=true
function guiGetVisible() return visible end
DyomLayout={window={},setVisible=function(v) visible=v end}
DyomAssetPreview={isOpen=no}
DyomMenuUI.open,DyomMenuUI.close=noop,noop
buttons["Player skins"].onClientGUIClick("left")
assert(not visible and DyomCoop.skinsOpen())
DyomCoop.chooseSkin(2)
DyomCoop.chooseSkin("random")
DyomCoop.chooseSkin("back")
assert(visible and not DyomCoop.skinsOpen())
assert(snow.enabled and not snow.checked)
snow.onClientGUIClick("left")
assert(sent["dyom:snowMode"][1]==true)
events["dyom:lobby"]({},false,true)
assert(snow.checked)
DyomHome.joinedCoop=noop
events["dyom:lobby"]({},{host=guest,key="legacy:1",name="Race",snowMode=false})
assert(not snow.enabled and not snow.checked)
sent["dyom:snowMode"]=nil
snow.onClientGUIClick("left")
assert(not sent["dyom:snowMode"])
events["dyom:lobby"]({},false)
assert(snow.enabled and snow.checked)
events["dyom:legacyList"]({{key="legacy:1",name="Race",count=2}})
grids[1].selected,grids[2].selected=0,0
buttons.Invite.onClientGUIClick()
assert(sent["dyom:invite"][1]=="legacy:1" and sent["dyom:invite"][2]==guest)
local info={key="legacy:1",host=localPlayer,name="Race"}
events["dyom:lobby"]({{player=guest,joined=false}},info)
assert(labels[236].text:find("Alice  %-  Invited") and #grids[2].rows==1)
events["dyom:lobby"]({{player=guest,joined=true,number=2}},info)
assert(labels[236].text:find("Alice  %-  Joined") and labels[236].text:find("2 / 4"))
grids[1].selected,grids[2].selected=-1,0
buttons.Invite.onClientGUIClick()
assert(sent["dyom:invite"][1]=="legacy:1" and sent["dyom:invite"][2]==other)
events["dyom:coopError"]("taken")
assert(labels[336].text=="Player already in a lobby.")
events["dyom:lobby"]({},false)
assert(not labels[236].text:find("Alice") and #grids[2].rows==2)
print("Editor Legacy invitations and live roster passed.")

assert(not buttons[""].visible)
local rows={{key="legacy:1",name="Race",filename="Race.dat",digest="v1"},{key="legacy:2",name="City",filename="City.dat",digest="v2"}}
events["dyom:legacyList"](rows,true)
local delete=buttons[""]
assert(delete.visible)
grids[1].selected=0
delete.onClientGUIClick()
assert(delete.text=="Confirm" and not sent["dyom:legacyDelete"])
grids[1].selected=1
delete.onClientGUIClick()
assert(not sent["dyom:legacyDelete"])
delete.onClientGUIClick()
assert(sent["dyom:legacyDelete"][1]=="City.dat" and sent["dyom:legacyDelete"][2]=="v2")
print("Legacy editor confirmation follows the selected mission.")
