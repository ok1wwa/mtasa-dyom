-- Lua 5.1. Drive the real catalogue callbacks with small GUI stubs.
local function noop() end
local function control(text) return {text=text,events={},visible=true} end
root,resourceRoot=control(),control()
local buttons,grid,base,preview,chosen,delayed={}
function addEventHandler(event,e,fn) e.events[event]=fn end
function guiGetScreenSize() return 1280,720 end
function guiCreateButton(_,_,_,_,label)
    buttons[label]=control(label)
    return buttons[label]
end
function guiCreateGridList() grid=control(); return grid end
function guiCreateComboBox() base=control(); return base end
function guiGridListAddColumn() return 1 end
function guiGridListClear(e) e.rows={} end
function guiGridListAddRow(e) table.insert(e.rows,{}); return #e.rows-1 end
function guiGridListSetItemText(e,r,c,text) e.rows[r+1][c]=text end
function guiSetText(e,v) e.text=v end
function guiGetText(e) return e.text end
function guiSetEnabled(e,v) e.enabled=v end
function guiSetVisible(e,v) e.visible=v end
function guiGetVisible(e) return e.visible end
function guiGridListSetSelectedItem(e,i) e.selected=i end
function guiGridListGetSelectedItem(e) return e.selected end
guiComboBoxSetSelected,guiComboBoxGetSelected=guiGridListSetSelectedItem,guiGridListGetSelectedItem
guiCreateCheckBox,guiCreateLabel,guiCreateEdit=control,control,control
guiSetFont,guiLabelSetColor,guiSetPosition,guiSetSize,guiGridListSetSortingEnabled=noop,noop,noop,noop,noop
guiGridListSetColumnTitle,guiComboBoxAddItem,addEvent=noop,noop,noop
function isElement(e) return type(e)=="table" and not e.deleted end
function destroyElement(e) e.deleted=true end
function getVehicleNameFromModel(id) return "Vehicle "..id end
function getValidPedModels() return {0,7} end
DyomSkinNames={}
DyomLayout={window=control(),setVisible=noop}
local rows={
    vehicles={{id="411_red",customModel="411_red",model=411,name="Red"},
              {id="411_blue",customModel="411_blue",model=411,name="Blue"},
              {id="manual",customModel="manual",name="Manual"}},
    actors={{id="missing",customModel="missing",model=7,name="Missing",error="Missing TXD file."},
            {id="pilot",customModel="pilot",model=7,name="Pilot"},
            {id="guard",customModel="guard",model=7,name="Guard"}}
}
DyomMissionModels={scan=noop,rows=function(dir) return rows[dir] end,
    load=function(_,item,_,fn)
        if item.id=="411_red" then delayed=fn else fn(20002) end
    end}
dofile("client/editor_asset_preview.lua")
local P=DyomAssetPreview
P.workshopWindow=function() return control(),390,525,870 end
P.prepareStage=function(e) e.stage={} end
P.releaseStage=P.destroy
P.model=function(e,kind,id) preview=id; e.element=control(); return e.element end
local function click(name) buttons[name].events.onClientGUIClick("left") end
local function select(i) grid.selected=i; grid.events.onClientGUIClick("left") end
local function pick(item) chosen=item end
local mission={}
P.browseNewVehicle(mission,pick)
assert(preview==410 and #grid.rows==212)
click("Mission vehicles")
assert(#grid.rows==3 and not buttons["Use vehicle"].enabled)
select(1)
delayed(20001)
assert(preview==20002 and buttons["Use vehicle"].enabled)
click("Use vehicle")
assert(chosen.model==411 and chosen.customModel=="411_blue")
P.browseNewVehicle(mission,pick)
assert(grid.selected==1 and #grid.rows==3 and preview==20002)
select(2)
assert(base.visible and not buttons["Use vehicle"].enabled)
base.selected=160
base.events.onClientGUIComboBoxAccepted()
click("Use vehicle")
assert(chosen.customModel=="manual" and chosen.model==560)
P.browseNewVehicle(mission,pick)
assert(grid.selected==2 and base.selected==160)
click("GTA SA vehicles")
select(11)
click("Use vehicle")
P.browseNewVehicle(mission,pick)
assert(#grid.rows==212 and grid.selected==11 and preview==411)
P.close()
assert(not next(mission) and P.vehicleChoice({}).model==410)
P.browseNewActor(mission,nil,pick)
click("Mission skins")
assert(not buttons["Use skin"].enabled)
select(1)
click("Use skin")
assert(chosen.model==7 and chosen.customModel=="pilot")
P.browseNewActor(mission,nil,pick)
assert(grid.selected==1 and #grid.rows==3 and buttons["Use skin"].enabled)
P.close()
local actor={model=7,customModel="guard"}
P.browseNewActor(mission,actor,pick)
assert(grid.selected==2)
P.close()
P.browseActorSkins(actor.model,pick,actor.customModel)
assert(grid.selected==2)
P.close()
P.browseNewActor(mission,nil,pick)
assert(grid.selected==1)
click("GTA SA skins")
click("Use skin")
assert(not chosen.customModel and chosen.model==7)
P.browseNewActor(mission,nil,pick)
assert(#grid.rows==2 and preview==7)
P.close()
assert(not next(mission) and P.actorChoice({}).model==0)
local player={skin=7,customModel="guard"}
local function setSkin(item) player.skin,player.customModel=item.model,item.customModel end
P.browsePlayerSkins(player,setSkin)
assert(grid.selected==2)
select(1)
click("Use skin")
P.browsePlayerSkins(player,setSkin)
assert(grid.selected==1 and #grid.rows==3)
click("GTA SA skins")
click("Use skin")
P.browsePlayerSkins(player,setSkin)
assert(#grid.rows==2 and preview==7 and not player.customModel)
P.close()
-- Dress only native CJ once the selected preview has streamed in.
dofile("modules/options.lua")
local streamed,styled=false,0
function isElementStreamedIn() return streamed end
DyomPlayerPreview={style=function(ped,outfit)
    assert(isElement(ped) and preview==0 and outfit:match("^0,vest,vest;"))
    styled=styled+1
end}
P.drawStage=noop
local frame=root.events.onClientPreRender
P.browseActorSkins(0,pick)
frame()
assert(styled==0)
streamed=true
frame()
frame()
assert(styled==1)
select(1)
frame()
assert(styled==1)
P.close()
P.browsePlayerSkins({skin=0},pick)
frame()
assert(styled==2)
P.close()
print("GTA and mission catalogues, stale preview, manual base and skin selection passed.")

-- A teleport uses the player catalogue but keeps its own draft until Apply.
dofile("client/inspector.lua")
local inspector,applied
function guiCreateWindow() inspector=control(); return inspector end
guiCreateScrollPane=control
guiLabelSetVerticalAlign,guiLabelSetHorizontalAlign,guiBringToFront=noop,noop,noop
DyomLayout.styleWindow,DyomPlayerPreview.stopAnimation=noop,noop
function getElementType() return "gui-button" end
local function editTeleport(row)
    for _,field in ipairs(DyomOptions.inspector("teleport")) do
        if field.key=="skin" then
            dyomOpenInspector("Teleport player",{field},row,function(values) applied=values end)
            return
        end
    end
end
editTeleport({})
assert(not buttons.Reset.enabled)
click("Select skin")
assert(not inspector.visible)
click("Mission skins")
select(2)
click("Use skin")
assert(inspector.visible and buttons.Reset.enabled)
click("Apply changes")
assert(applied.skin==7 and applied.customModel=="guard")
editTeleport(applied)
click("Select skin")
assert(grid.selected==2)
click("GTA SA skins")
select(1)
click("Use skin")
click("Cancel")
assert(applied.customModel=="guard")
editTeleport(applied)
click("Select skin")
click("Close")
assert(inspector.visible)
click("Apply changes")
assert(applied.customModel=="guard")
editTeleport(applied)
click("Select skin")
click("GTA SA skins")
select(1)
click("Use skin")
click("Apply changes")
assert(applied.skin==7 and applied.customModel==false)
editTeleport({skin=7,customModel="guard"})
click("Reset")
click("Apply changes")
assert(applied.skin==-1 and applied.customModel==false)
print("Teleport skin catalogue, cancel, stock skin and reset passed.")

local shaders,targets=0,{}
function dxCreateShader(path,_,__,___,kind)
    assert(path=="client/ui/preview_skin.fx" and kind=="ped")
    shaders=shaders+1
    return control()
end
function engineApplyShaderToWorldTexture(shader,texture,ped)
    assert(isElement(shader) and texture=="*" and isElement(ped))
    targets[ped]=shader
end
local actor,ghost=control(),control()
P.lightPed(actor)
P.lightPed(ghost)
assert(shaders==1 and targets[actor]==targets[ghost])
print("Shared preview lighting targets individual actors only.")

-- Lobby previews reuse the editor browser without borrowing its catalogue.
local sent={}
localPlayer=control()
DyomMenuUI={tr=function(en) return en end}
DyomHome={coopOpen=function() return false end,joinedCoop=noop}
function triggerServerEvent(event,_,...) sent[event]={...} end
dofile("gamemode/coop.lua")
local C=DyomCoop
C.openSkins("legacy:")
C.chooseSkin(2)
C.chooseSkin("select")
assert(C.previewing() and #grid.rows==2)
click("Mission skins")
assert(#grid.rows==0 and sent["dyom:scanLobbySkins"][1]=="legacy:")
resourceRoot.events["dyom:lobbyCatalog"]("another",rows.actors)
assert(#grid.rows==0)
resourceRoot.events["dyom:lobbyCatalog"]("legacy:",{rows.actors[3]})
assert(#grid.rows==1 and preview==20002)
click("Use skin")
assert(not C.previewing() and C.skinsOpen())
local guest=control()
C.inviteLegacy("legacy:race",guest)
assert(sent["dyom:invite"][4][2].customModel=="guard")
C.closeSkins()
C.openSkins("different")
C.chooseSkin(2)
C.chooseSkin("select")
assert(preview==0 and #grid.rows==2)
C.closeSkins()
assert(not P.isOpen())
local lobby={host=guest,key="demo"}
local members={{player=localPlayer,joined=true,number=2}}
resourceRoot.events["dyom:lobby"](members,lobby)
C.openSkins()
C.chooseSkin(2)
C.chooseSkin("select")
select(1)
click("Use skin")
assert(sent["dyom:lobbySkin"][1]==7)
C.chooseSkin(2)
C.chooseSkin("select")
lobby.assignments={[2]=105}
resourceRoot.events["dyom:lobby"](members,lobby)
assert(not P.isOpen() and not C.skinsOpen())
print("Lobby browser, mission isolation, guest selection and live host override passed.")
