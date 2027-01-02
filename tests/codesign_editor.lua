-- "Design together" in the real editor, and its button in the co-op menu.
-- Run: texlua tests/codesign_editor.lua
unpack = unpack or table.unpack
math.atan2 = math.atan2 or function(y,x) return math.atan(y,x) end
local function noop() end
local events = {}
root,resourceRoot,localPlayer = {},{},{}
function guiGetScreenSize() return 1920,1080 end
function addEventHandler(name,_,fn) events[name] = events[name] or {}; table.insert(events[name],fn) end
function getValidPedModels() return {0,7} end
function fileExists() return false end
function getTickCount() return 5000 end
function isElement(e) return type(e) == "table" end
function getElementInterior() return 0 end
function getElementRotation() return 0,0,0 end
function toJSON() return "{}" end
local sent = {}
function triggerServerEvent(name,_,...) sent[#sent+1] = {name,...} end
local said
function outputChatBox(text) said = text end
for _,name in ipairs({"addEvent","addCommandHandler","bindKey","setTimer","guiSetInputMode","guiGetInputMode","showCursor","dyomFreeCamActive",
    "dyomCameraBusy","dyomVehicleWorkshopOpen","dyomInspectorOpen","guiGetInputEnabled","dyomObjectEditorBusy","dyomCarrecBusy","isMTAWindowActive",
    "xmlCreateFile","xmlLoadFile","guiCheckBoxSetSelected","executeCommandHandler","dyomCloseInspector"}) do _G[name] = noop end
for _,file in ipairs({"modules/options.lua","vehicles/vehicle_customization.lua","modules/objects.lua","client/editor_workflow.lua",
    "client/editor_coop.lua","modules/wanted.lua","modules/traffic.lua"}) do dofile(file) end
local page,visible = 5,true
DyomLayout = {actors=1,vehicles=2,pickups=3,objects=4,objectives=5,player=6,settings=7,mission=8,setVisible=function(v) visible = v end,
    rowSelection=function() return {1} end,selectRows=noop,selectedPage=function() return page end,rowMenuOpen=noop,selectPage=noop,clearSearch=noop}
DyomObjectsEditor = {rows=function() return {} end,commit=noop,dirty=noop}
DyomPicker,DyomMissionPackageEditor,DyomAssetPreview = {isOpen=noop},{isOpen=noop},{isOpen=noop}
DyomPlayerPreview,DyomMissionModels,DyomTools = {},{},{}
local reviewing=false
DyomHome = {inMenu=noop,legacyOpen=noop,reviewing=function() return reviewing end,loggedIn=function() return true end}
DyomDrafts = {request=function() return 1 end,confirm=noop}
function guiGetVisible() return visible end
local m = {name="M",objectives={{type="message"},{type="message"}},peds={{name="A",spawn=2,hide=0}},vehicles={},pickups={},player={skin=0}}
local code = io.open("client/editor.lua"):read("*a")
local editor,remove,record,history,save,place = assert((loadstring or load)(code..[[
M=...
refresh=function() end
syncMeta=function() end
showEditor=function() end
gui.window={}
editor.active=true
return editor,removeRows,record,history,saveMission,setTool
]]))(m)
local S = DyomEditorApi.shared
visible = true

reviewing=true
DyomEditorApi.reviewOverlay(true)
assert(not visible and DyomLayout.blocked() and not save())
reviewing=false
DyomEditorApi.reviewOverlay(false)
assert(visible and not DyomLayout.blocked())

-- alone: nothing is different
assert(remove("objectives",{1}) and m.peds[1].spawn == 1)
-- the other player is on this page
local free,keep,asked,changed,undone,requested,guest = true,true,nil,0,nil,false,false
DyomDesign = {active=function() return true end,guest=function() return guest end,ready=function(group) asked = group; return free end,
    commit=function() return keep end,changed=function() changed = changed+1 end,history=function(back) undone = back end,
    requestSave=function() requested = true end}
free = false
assert(not remove("objectives",{1}) and #m.objectives == 1 and asked == "objectives")
for tool,group in pairs({actor="peds",vehicle="vehicles",pickup="pickups",start="player",checkpoint="objectives"}) do
    place(tool); assert(asked == group and not editor.tool,tool)
end
DyomEditorApi.edit("peds",1); assert(asked == "peds")
DyomEditorApi.move("peds",1); assert(not editor.entityMove)
assert(DyomEditorApi.setStage("peds",1,"spawn",0) == false and m.peds[1].spawn == 1)
DyomEditorApi.setMission({name="X"}); assert(asked == "settings" and m.name == "M")
DyomEditorApi.addObjective("message"); assert(#m.objectives == 1)
free = true
-- a change that had to be taken back stops what was going on
keep = false; assert(not remove("objectives",{1})); keep = true
-- undo steps and saving go through the session
record(); assert(changed > 0)
history(true); assert(undone == true); history(false); assert(undone == false)
sent = {}; assert(save() and sent[1][1] == "dyom:save" and not requested)
guest,sent = true,{}; assert(save() and requested and #sent == 0,"the guest asks the host")
assert(editor.guard("close") and not editor.guard("new") and said:find("designing together"))
guest = false; assert(not editor.guard("loadX"))

-- what the session asks the editor
assert(S.section() == "objectives"); page = 1; assert(S.section() == "peds"); page = 7; assert(S.section() == "mission" and S.fieldsOpen())
page = 8; assert(S.section() == nil and S.fieldsOpen())
assert(S.pages("mission")[6] and S.pages("mission")[7] and S.pages("vehicles")[2] and not S.pages(nil))
assert(S.free() and not S.busy())
editor.tool = "actor"; assert(S.busy() and S.free(),"rows arrive while placing"); S.close(); assert(not editor.tool)
editor.entityMove = {}; assert(not S.free()); S.close(); assert(S.free())
editor.testing = true; assert(not S.free()); editor.testing = false
DyomEditorApi.privateWorld(true); assert(sent[#sent][1] == "dyom:world" and sent[#sent][2] == true and DyomEditorApi.privateWorld())

-- the co-op menu
events = {}
local drawn,buttons = {},{}
DyomMenuUI = {tr=function(en) return en end}
DyomRandom = {translate=noop,dismissError=noop}
DyomHome.coopOpen,DyomHome.joinedCoop = function() return true end,noop
function getPlayerName(p) return p.name end
localPlayer.name = "Kuba"
local ola,eve = {name="Ola"},{name="Eve"}
function getElementsByType() return {localPlayer,ola,eve} end
dofile("gamemode/coop.lua")
local ui = {tr=DyomMenuUI.tr,width=320,white=0,soft=0,gold=0,ink=0,rule=noop,title=noop,back=noop,loading=noop,checkbox=noop,box=noop,classic=function() return true end,
    label=function(text,_,y) drawn[text] = y end,button=function(id,text,_,y,_,_,style) buttons[type(id) == "table" and id.item.name or id] = {text,y,style,id} end}
local function draw() drawn,buttons = {},{}; DyomCoop.draw(ui,0,0) end
local function fire(name,...) for _,fn in ipairs(events[name]) do fn(...) end end
DyomCoop.open(); fire("dyom:coopList",{{key="a/b",name="Heist",author="a",count=3}})
draw(); assert(not buttons.design)
DyomCoop.choose("mission"); draw(); assert(buttons["New mission"] and drawn["Only for Design together"] and buttons.Heist)
DyomCoop.choose(buttons["New mission"][4]); draw(); assert(buttons.mission[1] == "New mission" and not buttons.skins)
DyomCoop.choose("player"); draw(); DyomCoop.choose(buttons.Ola[4]); sent = {}; DyomCoop.choose("invite")
assert(sent[1][1] == "dyom:invite" and sent[1][2] == "design:new")
local lobby = {host=localPlayer,key="design:new",name="design a new mission"}
fire("dyom:lobby",{{player=ola,joined=false}},lobby); draw()
assert(buttons.design and buttons.design[3] == "row" and buttons.design[2] > buttons.start[2] and buttons.leave[2] > buttons.design[2]
    and buttons.leave[2]+25 <= DyomCoop.height(),"between the other buttons")
sent = {}; DyomCoop.choose("design"); assert(#sent == 0)
fire("dyom:lobby",{{player=ola,joined=true,number=2}},lobby); draw(); assert(buttons.design[3] == "main" and buttons.start[3] == "row")
DyomCoop.choose("design"); assert(sent[1][1] == "dyom:designStart")
sent = {}; fire("dyom:lobby",{{player=ola,joined=true,number=2},{player=eve,joined=true,number=3}},lobby)
DyomCoop.choose("design"); draw(); assert(#sent == 0 and drawn["Only two players can design together."])
fire("dyom:lobby",{{player=localPlayer,joined=true,number=2}},{host=ola,key="a/b",name="Heist"}); draw(); assert(not buttons.design,"only the host")
fire("dyom:lobby",{{player=ola,joined=true,number=2}},{host=localPlayer,key="legacy:x.dat",name="Old"}); draw(); assert(not buttons.design)
print("Design together: editor hooks, queue, saving, leaving and the co-op menu passed.")
