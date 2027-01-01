-- Run from the repository root (Lua 5.1 or later). Drives the classic DYOM menu without MTA.
dofile("modules/options.lua")
local D = DyomOptions
DyomMissionModels={rows=function() return {} end}
root,resourceRoot,localPlayer = {},{},{name="Host"}
local handlers = {}
local sw,sh = 1920,1080
local now = 1000
local drawn = {}
local cursor = false
local mouseAt
local inputEnabled = false
local function noop() end
local clicks = 0
function dyomEditorClick() clicks = clicks + 1 end
function addEventHandler(event,target,fn) handlers[event] = handlers[event] or {}; table.insert(handlers[event],fn) end
local cancelled
function cancelEvent() cancelled = true end
local function emit(event,...)
    cancelled = false
    for _,fn in ipairs(handlers[event] or {}) do fn(...) end
    return cancelled
end
function guiGetScreenSize() return sw,sh end
function getTickCount() return now end
function tocolor(r,g,b,a) return (a or 255)*16777216+r*65536+g*256+b end
function dxDrawText(text,x1,y1,x2,y2,color,scale)
    assert(x1 >= 0 and y1 >= 0 and x2 <= sw+1 and y2 <= sh+1,("text off screen: %s (%s,%s,%s,%s)"):format(text,x1,y1,x2,y2))
    assert(scale > 0.2,"text too small: "..text)
    drawn[#drawn+1] = {text=text,color=color,y=y1}
end
function dxGetTextWidth(text,scale) return #text*8*scale end
function dxDrawRectangle(x,y,w,h) assert(x >= 0 and y >= 0 and x+w <= sw and y+h <= sh,("box off screen %s %s %s %s (%sx%s)"):format(x,y,w,h,sw,sh)) end
dxDrawPrimitive = noop
function isCursorShowing() return cursor end
function showCursor(v) cursor = v and true or false end
function getCursorPosition() if mouseAt then return mouseAt[1]/sw,mouseAt[2]/sh end end
function isMTAWindowActive() return false end
function getKeyState() return false end
local inputMode="no_binds_when_editing"
function guiGetInputMode() return inputMode end
function guiSetInputMode(v) inputMode,inputEnabled=v,v=="no_binds" end
function outputDebugString(text) error(text) end
function isElement(e) return type(e) == "table" end
function getElementData() return true end
function triggerServerEvent(name) drawn.server = name end
function getWeaponNameFromID(id) if (id >= 1 and id <= 18) or (id >= 22 and id <= 46) then return "Weapon"..id end end
function getSlotFromWeapon(id) return id <= 1 and 0 or id <= 15 and 1 or id <= 18 and 8 or id <= 24 and 2 or id <= 27 and 3 or id <= 29 and 4 or 5 end
function getVehicleNameFromModel(id) return "Car"..id end
function getClothesTypeName(slot) return "Slot"..slot end
function getClothesByTypeIndex(slot,index) if index < 2 then return "tex"..index,"model"..index end end
function getPlayerName(p) return p.name end
function getElementPosition() return 0,0,0 end
function getScreenFromWorldPosition() return 100,100 end
function getRealTime() return {year=126,month=11,monthday=13,hour=12,minute=0} end
-- MTA's utf8 library has sub; the built-in utf8 of Lua 5.3 (texlua) does not, so add one that counts characters
utf8 = utf8 or {len=function(s) return #s end}
if not utf8.sub then
    utf8.sub = function(s,i,j)
        if not utf8.offset then return s:sub(i,j) end
        local n = utf8.len(s) or #s
        j = j or n
        if i < 0 then i = n+i+1 end
        if j < 0 then j = n+j+1 end
        if i < 1 then i = 1 end
        if j > n then j = n end
        if i > j then return "" end
        local a = utf8.offset(s,i)
        local b = utf8.offset(s,j+1)
        return s:sub(a,(b or #s+1)-1)
    end
end
dyomCameraBusy = function() return false end
dyomCutsceneActive = false
dyomVehicleWorkshopOpen = function() return false end
dyomInteriorGroups = function() return {{name="Normal world",items={{label="Back",value=0}}}} end
dyomJumpToInterior = function() return true end
DyomText = {strip=function(t) return t end}
DyomAnimations = {PED={"WALK_PLAYER","IDLE_CHAT"}}
DyomOriginalAnimations = {{1,"PED","IDLE_CHAT"},{2,"PED","WALK_PLAYER"}}

local window = {visible=true}
DyomLayout = {classic=true,window=window}
function guiGetVisible(e) return e.visible end
function DyomLayout.setVisible(v) window.visible = v end
local browsing
local actorChoice={model=0,weapon=0,ammo=500,group="neutral",health=100}
DyomAssetPreview = {
    actorChoice=function() return actorChoice end,
    browsePlayerSkins=function(player,choose) browsing={title="Player skins",choose=choose} end,
    isOpen=function() return browsing ~= nil end,
    skins=function() return {{model=0,name="CJ"},{model=7,name="Male"},{model=9,name="Female"}} end,
    vehicles=function() return {{model=410,name="Manana"},{model=411,name="Infernus"}} end,
    browse=function(title,kind,rows,initial,choose) browsing = {title=title,choose=choose} end,
    browseVehicles=function(initial,choose) browsing = {choose=choose} end,
}
DyomMissionPackageEditor = {isOpen=function() return false end,open=function() return true end}
DyomObjects = {CATEGORIES={"Original DYOM","All other objects"},CATEGORY_ORIGINAL="Original DYOM"}
local placedObject
DyomObjectsEditor = {catalogue=function() return {{model=1225,name="1. barrel",cat="Original DYOM",breakable=true}} end,
    placeNew=function(...) placedObject = {...} end,move=noop,modelExists=function(id) return id ~= 400 end,
    modelName=function(id) return id == 3026 and "jet_baggage" or nil end,modelBreaks=function() return false end}

-- the editor's side
local M = {name="Test",description="",weather=0,hour=12,timerMode="off",timerSeconds=600,reward=0,
    player={skin=0,weapon=0,ammo=100,health=100,armour=0,weapons=""},start={x=1,y=2,z=3,int=0},
    peds={{name="Big Smoke",model=269,spawn=0,hide=0}},vehicles={},pickups={},objectives={{type="checkpoint"},{type="wait",seconds=3}}}
local selected = {objectives=1}
local calls = {}
local function call(name) return function(...) calls[#calls+1] = {name,...} end end
DyomEditorApi = {
    mission=function() return M end,
    rows=function(group) return group == "objects" and {} or M[group] end,
    active=function() return true end, testing=function() return false end,
    placing=function() return false end, promptOpen=function() return false end, listOpen=function() return false end,
    say=noop, describe=function(o) return D.names[o.type] or o.type end,
    categories={{name="Original: Events",section="Original",shortName="Events",types={checkpoint=true,wait=true}},
        {name="Optional: Events",section="Optional",shortName="Events",types={keyInput=true}}},
    previewElement=function() return {} end,
    page=noop,
    selected=function(group) return selected[group] end,
    select=function(group,index) selected[group] = index end,
    setMission=function(changes,player)
        for k,v in pairs(changes or {}) do M[k] = v end
        for k,v in pairs(player or {}) do M.player[k] = v end
    end,
    setSkin=function(skin) M.player.skin = skin end,
    cycleEquipped=noop, playerOptions=noop, missionAudio=noop, equipment=noop,
    setTool=call("setTool"), placeActor=call("placeActor"), placeVehicle=call("placeVehicle"),
    pickupChoices=function() return {{name="Custom",model=1274,weapon=0},{name="Health",model=1240,weapon=0,kind="health"}} end,
    placePickup=call("placePickup"),
    edit=call("edit"), remove=call("remove"), clone=call("clone"), move=call("move"), goTo=call("goTo"),
    setStage=function(group,index,key,value) M[group][index][key] = value; return true end,
    actionQueue=noop, actorPatrol=noop, actorGlue=noop,
    addObjective=call("addObjective"), moveObjective=call("moveObjective"),
    assignElements=call("assignElements"), drivePosition=call("drivePosition"),
    cutsceneCamera=noop, previewCutscene=noop, objectiveWaypoints=noop,
    test=call("test"), save=call("save"), missions=call("missions"), loadMission=call("load"), playSaved=noop,
    deleteMission=call("delete"), newMission=call("newMission"), publish=call("publish"), missionFiles=noop,
    closeEditor=noop, undo=noop, redo=noop,
    guides=function() return true end,
    privateWorld=function() return false end,
}

dofile("client/editor_actor_panel.lua")
dofile("client/editor_vehicle_panel.lua")
dofile("client/classic_groups.lua")
dofile("client/classic_menu.lua")
dofile("client/editor_coop.lua")
Menu = DyomClassicMenu

local function render()
    drawn = {}
    emit("onClientRender")
    return drawn
end
local function key(name)
    local handled = emit("onClientKey",name,true)
    emit("onClientKey",name,false)
    now = now+300
    return handled
end
local function texts()
    local list = {}
    for _,entry in ipairs(render()) do list[#list+1] = entry.text end
    return table.concat(list,"|")
end
local function has(text) return texts():find(text,1,true) ~= nil end
local function current()
    for _,entry in ipairs(render()) do if entry.color == tocolor(196,216,255) then return entry.text end end
end
-- select the item that begins with this text
local function select(text)
    key("home")
    for _ = 1,60 do
        if (current() or ""):sub(1,#text) == text then return end
        key("arrow_d")
    end
    error("Not on this page: "..text)
end
-- the same, and choose it
local function choose(text) select(text); key("space") end
local function lastCall() return calls[#calls] and calls[#calls][1] end

-- main menu, keyboard only
assert(Menu.isOpen())
assert(has("Use UP and DOWN to select.") and has("SPACE Select") and has("F Exit") and has("Mission Menu"))
assert(not has("Storyline"),"the Storyline Menu is not in MTA DYOM")
assert(key("arrow_d") and key("arrow_u"),"arrow keys are taken by the menu")
assert(key("space"))
assert(clicks == 1, "only confirming the menu item should play a click")
assert(has("Play Mission") and has("Publish Mission") and has("F Back"))
assert(not has("Missionaudio") and not has("Export Objective") and not has("Import Objective"))
key("arrow_d"); key("arrow_d"); key("arrow_d") -- Publish Mission
key("space"); assert(lastCall() == "publish")
key("arrow_d"); key("space"); assert(lastCall() ~= "newMission","new mission asks for a second SPACE")
key("space"); assert(lastCall() == "newMission")
assert(not has("Snow Mode"))
key("f") -- back to the main menu

-- Settings: the classic list, values with LEFT / RIGHT
key("arrow_d"); key("space")
assert(has("Mission Name: Test") and has("Intro Text") and has("Timer >") and has("Time and Weather >")
    and has("Reward and Endings >") and has("Combat and Riot >") and has("Waypoint Guides"))
assert(not has("Menu Style") and not has("Text Size") and not has("Compact HUD") and not has("Field of view"))
choose("Timer")
assert(has("Timed Mission: Off") and has("Time Limit: 10:00") and not has("Mission Name"))
key("arrow_r"); assert(M.timerMode == "countdown")
select("Show mission time"); assert(has("Show mission time on completion: Off"))
key("space"); assert(M.showMissionTime and has("Show mission time on completion: On"))
key("arrow_l"); assert(not M.showMissionTime and M.timerMode=="countdown")
key("f"); assert((current() or ""):find("^Timer"),"back on the group it came from")
choose("Time and Weather")
assert(has("Time Of Day: 12:00") and has("Weather"))
key("arrow_r"); assert(M.hour == 13)
select("Snow Mode")
key("arrow_r"); assert(M.snowMode=="enabled" and has("Snow Mode: On"))
key("space"); assert(M.snowMode=="default" and has("Snow Mode: Off"))
key("f"); choose("Combat and Riot")
key("space"); assert(M.combatMode=="Classic")
select("Melee attackers"); assert(has("Melee attackers: Auto (2-5)"))
key("arrow_r"); assert(M.meleeLimit==1)
select("Riot Mode")
key("space"); assert(M.riotMode and has("Riot Mode: On"))
key("space"); assert(not M.riotMode)
key("f"); choose("Reward and Endings")
key("arrow_d")
for _,field in ipairs({"passedText","failedText"}) do
    key("space")
    for c in ("Test~n~line"):gmatch(".") do emit("onClientCharacter",c) end
    key("enter")
    assert(M[field]=="Test\nline")
    key("arrow_d")
end
key("f")
-- typing the mission name
key("home"); key("space"); assert(inputEnabled)
for c in ("Ryder"):gmatch(".") do emit("onClientCharacter",c) end
assert(emit("onClientKey","enter",true) and M.name=="Test" and inputEnabled)
assert(emit("onClientKey","num_enter",false) and inputEnabled)
assert(emit("onClientKey","enter",false) and M.name=="Ryder" and inputMode=="no_binds_when_editing")
key("f"); key("f")
assert(not window.visible,"F on the main menu closes it")
window.visible = true
for _,name in ipairs({"enter","num_enter"}) do
    assert(emit("onClientKey",name,true) and window.visible)
    assert(emit("onClientKey",name,false) and not window.visible)
    assert(not key(name),"Enter must work normally outside the menu")
    window.visible=true
end

-- Objectives
Menu.reset()
for _ = 1,3 do key("arrow_d") end; key("space")
assert(has("Add Objective") and has("Select Objective: 1 / 2") and has("Put After Selected: On"))
key("arrow_d"); key("arrow_d"); key("arrow_d"); key("arrow_r") -- Select Objective
assert(selected.objectives == 2)
key("home"); key("space")
assert(has("Original") and has("Optional") and has("Events"))
key("arrow_d"); key("space")
assert(has("Key input"))
key("f"); key("home"); key("space")
assert(has("Checkpoint") or has("Go to checkpoint") or has("checkpoint"))
key("space"); assert(lastCall() == "addObjective" and calls[#calls][3] == true)
assert(has("Objectives") and has("Add Objective"),"back on the Objectives page after adding")
key("f")

-- any object by its model ID
do
    local function typeId(text)
        select("Object By ID"); key("space")
        for digit in text:gmatch(".") do emit("onClientCharacter",digit) end
        key("enter")
    end
    Menu.reset(); now=now+300
    choose("Objects"); choose("Add Object")
    assert(has("Object By ID: off"))
    typeId("400"); choose("Place Object")
    assert(not placedObject and has("No object has the ID 400."))
    typeId("3026"); assert(has("Object By ID: 3026 (jet_baggage)") and has("Object: by ID"))
    choose("Place Object")
    assert(placedObject and placedObject[1]=="object" and placedObject[2]==3026 and placedObject[6]=="jet_baggage" and placedObject[5]==false)
    choose("Add Object"); select("Object:"); key("arrow_r"); assert(has("Object By ID: off"),"choosing from the list again")
    placedObject=nil; Menu.reset(); now=now+300
end

-- "Design together": the menu says who is where, and a page the other player works on waits
do
    local taken,at
    DyomDesign = {mark=function(group) return group==at and "  (Ola)" or "" end,
        blockedText=function() return taken and Menu.section()==taken and "Ola is designing actors." or nil end}
    Menu.reset(); at="peds"; now=now+300
    assert(has("Actors  (Ola)") and not has("Player  (Ola)") and Menu.section()==nil)
    taken="peds"; choose("Actors")
    assert(Menu.section()=="peds" and has("Ola is designing actors.") and not has("Edit Actor"))
    key("arrow_d"); key("arrow_r"); taken=nil; assert(has("Edit Actor"),"opens by itself")
    taken="peds"; key("space"); taken=nil; assert(Menu.section()==nil and has("Main Menu"),"Back")
    choose("Settings"); assert(Menu.section()=="mission"); key("space"); key("f"); key("f")
    Menu.reset(); DyomDesign=nil; now=now+300
end

-- After loading a mission nothing is selected: an action asks which one, or takes the only one
do
    local peds,objective = M.peds,selected.objectives
    local function open(steps) Menu.reset(); for _ = 1,steps do key("arrow_d") end; key("space") end
    open(4)
    selected.peds = nil
    choose("Edit Actor")
    assert(lastCall()=="edit" and calls[#calls][2]=="peds" and calls[#calls][3]==1 and selected.peds==1,"the only actor")
    M.peds = {{name="One",model=7},{name="Two",model=9}}
    for _,row in ipairs({{"Edit Actor","edit"},{"Delete Actor","remove"},{"Move Actor","move"},{"Clone Actor","clone"},{"Go To Actor","goTo"}}) do
        selected.peds = nil
        local count = #calls
        choose(row[1]); assert(has("Select Actor") and has("2. Two") and #calls==count,row[1])
        key("arrow_d"); key("space")
        assert(lastCall()==row[2] and calls[#calls][3]==2 and selected.peds==2 and has("Actor 2 / 2: Two"),row[1])
        count = #calls
        choose(row[1]); assert(#calls==count+1 and calls[#calls][3]==2,"asked once only")
    end
    selected.peds = nil
    choose("Edit Actor"); key("f"); assert(selected.peds==nil and has("Edit Actor"),"F: none chosen")
    select("Spawn Actor"); key("arrow_r"); key("arrow_d"); key("space")
    assert(selected.peds==2 and not M.peds[2].spawn,"arrows choose first, then change")
    select("Spawn Actor"); key("arrow_r"); assert(M.peds[2].spawn==1)
    M.peds,selected.peds = {},nil
    local count = #calls
    key("home"); for _ = 1,3 do key("arrow_d") end; key("space") -- grey
    assert(#calls==count and has("There is no actor in this mission yet."))
    M.peds = peds
    open(3); selected.objectives = nil
    choose("Edit Objective"); assert(has("Select Objective") and #calls==count)
    key("arrow_d"); key("space"); assert(lastCall()=="edit" and calls[#calls][2]=="objectives" and calls[#calls][3]==2)
    choose("Assign Elements")
    assert(lastCall()=="assignElements" and calls[#calls][2]==2)
    M.vehicles={{model=411,name="Car"}}
    Menu.reset(); choose("Cars"); choose("Drive to Position")
    assert(lastCall()=="drivePosition" and calls[#calls][2]==1)
    M.vehicles,selected.vehicles={},nil
    selected.objectives,selected.peds = objective,nil
    key("f")
end

-- Actors: classic add, spawn / hide with the selected objective, edit form
selected.objectives = 2
Menu.reset()
for _ = 1,4 do key("arrow_d") end; key("space")
assert(has("Add Actor") and has("Spawn Actor") and has("Hide Actor") and has("Edit Actor") and has("Delete Actor"))
selected.peds = 1
key("arrow_d"); key("space"); assert(M.peds[1].spawn == 2,"SPACE uses the selected objective")
key("arrow_l"); assert(M.peds[1].spawn == 1)
key("home"); key("space")
assert(has("Skin ID: CJ (0)") and has("Place Actor"))
key("arrow_r"); assert(has("Male (7)"))
key("end"); key("space"); assert(lastCall() == "placeActor" and calls[#calls][2].model == 7)

-- forms (dyomOpenInspector) as menu pages: change, apply, cancel
local row = {name="Big Smoke",model=269,health=100,group="enemy1",weapon=22}
local applied,cancelledForm
local fields = {}
for _,field in ipairs(D.peds) do fields[#fields+1] = field end
Menu.openForm("Actor ID 1",fields,row,function(values) applied = values end,nil,function() cancelledForm = true end,
    {label="Action queue",run=function() return true end},nil,nil,
    {catalogue={title="Actor skins",kind="ped",rows=DyomAssetPreview.skins}})
assert(Menu.formOpen() and has("Actor ID 1"))
-- groups to choose from, the options inside
local rootTexts = texts()
for _,name in ipairs({"General >","Combat and behaviour >","Patrol settings >","Vehicle settings >","Animation >",
    "Dialogue box (optional) >","Position and rotation >","Action queue","Apply Changes","Cancel"}) do
    assert(rootTexts:find(name,1,true),name)
end
assert(not rootTexts:find("Health",1,true) and not rootTexts:find("...",1,true),"the form's page is short")
local function walk(group)
    choose(group)
    local seen = {}
    for _ = 1,40 do seen[#seen+1] = texts(); key("arrow_d") end
    key("f")
    return table.concat(seen,"|")
end
assert(walk("Animation"):find("Animation: none",1,true))
assert(not walk("Patrol settings"):find("Patrol waypoints:",1,true),"raw waypoint strings are not listed")
local seen = walk("General")
assert(seen:find("Group: Enemy1",1,true) and seen:find("Spawn at objective: mission start",1,true)
    and seen:find("Hide after objective: never",1,true) and seen:find("Back",1,true))
assert(walk("Vehicle settings"):find("Seat: Driver",1,true))
assert(Menu.formOpen() and not cancelledForm,"leaving a group does not cancel the form")
choose("General"); select("Health")
key("arrow_r")
assert(has("Health: 101"))
choose("Back")
choose("Apply Changes")
assert(applied and applied.health == 101 and applied.group == "enemy1" and applied.weapon == 22)
assert(applied.combatStyle and applied.x and applied.flavourRadius,"every group is applied")
assert(not Menu.formOpen() and not cancelledForm)
Menu.openForm("Driver",fields,row,function(values) applied=values end)
choose("Vehicle settings"); select("Driver AI")
key("arrow_r"); key("arrow_d")
assert(current():find("^Follow distance"))
key("arrow_r"); key("space")
for c in ("9,75"):gmatch(".") do emit("onClientCharacter",c) end
key("enter")
key("f"); choose("Apply Changes")
assert(applied.driveMode=="follow player" and applied.followDistance==9.75)
Menu.openForm("Actor ID 1",fields,row,function() end,nil,function() cancelledForm = true end)
key("f"); assert(cancelledForm and not Menu.formOpen(),"F cancels a form")
cancelledForm = false
Menu.openForm("Actor ID 1",fields,row,function() end,nil,function() cancelledForm = true end)
Menu.closeForms(); assert(cancelledForm,"dyomCloseInspector cancels")
cancelledForm = false
Menu.openForm("Actor ID 1",fields,row,function() end,nil,function() cancelledForm = true end)
Menu.formDone(); Menu.closeForms(); assert(not cancelledForm,"an applied form is not cancelled")

local seconds
Menu.openForm("Timeout",D.inspector("wait"),{type="wait",seconds=5},function() error("Unexpected apply") end,
    nil,function() cancelledForm=true end,nil,function(key,value) if key=="seconds" then seconds=value end end)
assert(not seconds)
for _=1,20 do
    if (current() or ""):find("^Duration") then break end
    key("arrow_d")
end
key("arrow_r")
key("end"); key("space")
assert(seconds==6 and cancelledForm and not Menu.formOpen())

-- The classic menu also locks easing until a linear shot is selected.
for _,mode in ipairs({"static","linear"}) do
    Menu.openForm("Cutscene",D.inspector("cutscene"),{type="cutscene",mode=mode},function(values) applied=values end)
    choose("Camera settings")
    -- a locked option is grey: go to it by its place
    if mode=="linear" then select("Ease in") else key("arrow_d"); key("arrow_d"); assert(not current() and has("Ease in")) end
    key("arrow_r")
    key("f")
    key("end"); key("arrow_u"); key("space")
    assert(applied.mode==mode and applied.smooth==(mode=="static"))
end

-- animation pages
Menu.openForm("Objective",D.objective("animation"),{},function(values) applied = values end)
for _ = 1,20 do if (current() or ""):find("^Animation") then break end; key("arrow_d") end
key("arrow_r"); assert(has("Animation: PED / IDLE_CHAT"))
key("space"); assert(has("Original DYOM animations"))
key("arrow_d"); key("space"); assert(current()=="IDLE_CHAT","opens at the chosen one")
key("space")
assert(has("Animation: PED / IDLE_CHAT"))
Menu.closeForms()

-- the animation under the cursor is previewed, before and after it is chosen
do
    local shown,placed
    DyomClassicAnimation = {play=function(source,block,clip) shown,placed = block.."/"..clip,source.ped() end,
        stop=function() shown = nil end}
    local changes = {}
    Menu.openForm("Actor ID 1",fields,{model=7},function() end,nil,nil,nil,
        function(name,value) changes[#changes+1] = name.."="..tostring(value) end,nil,
        {animation={ped=function() return "actor 1" end}})
    texts(); assert(not shown)
    choose("Animation"); select("Animation:"); texts(); assert(shown=="/" and placed=="actor 1")
    key("space"); texts(); assert(not shown,"a block is not an animation")
    key("arrow_d"); key("space"); texts(); assert(shown=="PED/WALK_PLAYER")
    key("arrow_d"); texts(); assert(shown=="PED/IDLE_CHAT" and #changes==0,"only looked at")
    key("space"); texts(); assert(shown=="PED/IDLE_CHAT","the chosen one goes on")
    assert(table.concat(changes," ")=="block=PED anim=IDLE_CHAT")
    key("arrow_u"); texts(); assert(not shown)
    select("Animation:"); texts(); assert(shown); window.visible=false; emit("onClientRender"); assert(not shown); window.visible=true
    Menu.closeForms(); DyomClassicAnimation = nil
end

Menu.openForm("Objective",D.inspector("warp"),{},function(values) applied = values end)
select("Player")
assert(current()=="Player: Team (host first)")
key("arrow_r")
assert(current()=="Player: 1 (host / solo)")
for _=1,4 do key("arrow_r") end
assert(current()=="Player: Separate vehicles")
key("end"); key("arrow_u"); key("space")
assert(applied.warpPlayer=="separate")

local function editTeleport(row)
    Menu.openForm("Teleport player",D.inspector("teleport"),row,function(values) applied=values end)
    for _=1,20 do
        if (current() or ""):find("^Player skin") then return end
        key("arrow_d")
    end
    error("Missing player skin picker")
end
editTeleport({type="teleport"})
assert(current()=="Player skin: Unchanged")
key("space")
assert(browsing.title=="Player skins")
browsing.choose({model=7,customModel="guard"})
browsing=nil
assert(current()=="Player skin: guard")
key("end"); key("arrow_u"); key("space")
assert(applied.skin==7 and applied.customModel=="guard")
editTeleport(applied)
assert(current()=="Player skin: guard")
key("arrow_l")
key("end"); key("arrow_u"); key("space")
assert(applied.skin==-1 and applied.customModel==false)

-- equipment and action queue
local equipment
Menu.openEquipment({weapon=22,ammo=50,armour=10,weapons="25,30"},function(values) equipment = values end)
assert(has("Armour: 10") and has("(main weapon)") and has("Shotgun: Weapon25 (30)"))
key("arrow_r"); assert(has("Armour: 15"))
key("end"); key("arrow_u"); key("space")
assert(equipment and equipment.armour == 15 and equipment.weapons == "25,30")
local queue = {{kind="jump"},{kind="animation",anim="IDLE_CHAT",seconds=2}}
local backed
Menu.openActions(1,queue,noop,noop,noop,function() backed = true end)
assert(has("Step 1: Jump up") and has("Add Animation"))
key("space"); key("arrow_d"); key("arrow_d"); key("arrow_d"); key("space") -- Move Down
assert(queue[1].kind == "animation" and queue[2].kind == "jump")
key("f"); assert(backed and not Menu.formOpen())

-- a step form opened from the queue returns to the queue when it is cancelled
local function openQueue()
    Menu.closeForms()
    Menu.openActions(1,queue,function(selected,kind)
        Menu.closeForms()
        Menu.openForm("Step",D.actorActionFields[kind or "jump"],{kind=kind},function() end,nil,openQueue)
    end,noop,noop,noop)
end
openQueue()
for _ = 1,10 do if current() == "Add Jump" then break end; key("arrow_d") end
key("space"); assert(has("Step") and Menu.formOpen())
key("end"); assert(current() == "Cancel"); key("space")
assert(has("Add Animation"),"back on the action queue")
key("end"); key("arrow_u"); key("space") -- Add Jump again, then F
key("f"); assert(has("Add Animation"),"F in a step form returns to the queue too")
Menu.closeForms()

-- saved missions ("Dyom Files")
Menu.reset()
Menu.showFiles({})
assert(has("Dyom Files") and has("This slot is empty"))
Menu.showFiles({{key="k1",name="Big Smoke",author="me",count=3}})
assert(has("Big Smoke"))
key("space"); key("space"); assert(lastCall() == "load")
Menu.showFiles({{key="k1",name="Big Smoke",author="me",count=3}})
key("space"); key("arrow_d"); key("arrow_d"); key("space"); key("space"); assert(lastCall() == "delete")

-- tools
Menu.reset()
for _ = 1,8 do key("arrow_d") end; key("space")
assert(has("Teleport to Objective") and has("Developer Tools") and not has("JetPack") and not has("Freecam") and has("Browse Interiors") and has("Play From Selected"))
assert(not has("Teleport to Marker") and not has("Spawn Test Vehicle"),"not in MTA DYOM")
key("f")
assert(not has("Co-op") and not has("Replays"))

-- Leaving a destructive option cancels the first confirmation.
Menu.openPage("mission")
for _=1,4 do key("arrow_d") end
local before=#calls
key("space"); key("arrow_u"); key("arrow_d"); key("space")
assert(#calls==before,"returning to New Mission must require a fresh confirmation")
key("space"); assert(#calls==before+1)

-- An asynchronous list refresh cannot silently retarget a file operation.
Menu.reset()
local missionA={key="a",name="A"}
local missionB={key="b",name="B"}
Menu.showFiles({missionA,missionB})
key("space")
Menu.showFiles({missionB,missionA})
key("space")
assert(calls[#calls][1]=="load" and calls[#calls][2]=="a")
Menu.showFiles({missionA,missionB})
key("space"); key("arrow_d"); key("arrow_d"); key("space")
Menu.showFiles({missionB})
assert(has("Dyom Files") and not has("Delete Mission"))

-- Slot zero (brass knuckles) survives armour edits. Choosing a main weapon
-- in an occupied equipment slot must not produce an unsaveable loadout.
Menu.reset()
Menu.openEquipment({armour=5,weapon=22,weapons="1,1;25,20"},function(values) equipment=values end)
assert(has("Hand: Weapon1 (1)"))
key("arrow_r"); key("end"); key("arrow_u"); key("space")
assert(equipment.weapons=="1,1;25,20" and equipment.armour==10)
M.player.weapons="1,1"
Menu.openPage("player")
select("Weapon"); key("arrow_r")
assert(M.player.weapon==2)
M.player.weapons=""
key("arrow_d"); key("arrow_d"); key("space")
for c in ("137"):gmatch(".") do emit("onClientCharacter",c) end
key("enter")
assert(M.player.health==137)

-- An inactive "set here" control cannot overwrite previously recorded
-- coordinates. An asynchronous list update cannot discard an inspector.
local parallelFields={{key="taskA",label="Task",values={"Use object","Checkpoint"},default="Use object"}}
for _,axis in ipairs({"x","y","z","interior"}) do
    parallelFields[#parallelFields+1]={key=axis.."A",label=axis,default=5,min=0,max=100,
        enabledBy="taskA",enabledValue="Checkpoint",checkpoint=axis=="x" and "A" or nil}
end
function getElementInterior() return 0 end
Menu.openForm("Parallel",parallelFields,{},function(values) applied=values end)
key("arrow_d"); key("space")
Menu.showFiles({missionA})
assert(Menu.formOpen() and has("Parallel"))
key("end"); key("arrow_u"); key("space")
assert(applied.xA==5)
Menu.openForm("Parallel",parallelFields,{},function(values) applied=values end)
key("arrow_r"); key("arrow_d"); key("space")
key("end"); key("arrow_u"); key("space")
assert(applied.xA==0)

-- Unchanged numeric text must retain the original value's precision.
Menu.openForm("Position",{{key="x",label="X",default=0,min=-8000,max=8000}},
    {x=12.34567},function(values) applied=values end)
key("space"); key("enter")
key("end"); key("arrow_u"); key("space")
assert(applied.x==12.34567)

-- Invalid edits can be corrected in place without losing the text.
Menu.openForm("Timer",{{key="seconds",label="Time",default=10,min=1,max=100}},
    {},function(values) applied=values end)
key("space")
for c in ("12.5"):gmatch(".") do emit("onClientCharacter",c) end
key("enter")
assert(inputEnabled and has("12.5"))
key("backspace"); key("backspace"); key("enter")
assert(not inputEnabled)
key("end"); key("arrow_u"); key("space")
assert(applied.seconds==12)
Menu.openForm("Input",{{key="inputMode",label="Mode",values={"Press key","Type letters"},default="Press key"},
    {key="inputLetters",label="Letters",default="DYOM",enabledBy="inputMode",enabledValue="Type letters"}},
    {inputLetters=""},function(values) applied=values end)
key("end"); key("arrow_u"); key("space")
assert(applied.inputLetters=="DYOM")

-- Clearing a vehicle route is a draft change until Apply succeeds.
local vehicle={model=411,routeRec="record",routePoints="points",drivePath="path"}
local routeFields={{key="routeRec",hidden=true},{key="model",default=411,min=400,max=611}}
DyomCarrec={info=function() return {shots=0,duration=10,distance=30} end}
dyomStartVehicleRecord=noop
local removed
function dyomRemoveCarrecPreview(v) removed=v end
local function clearRoute(apply)
    Menu.openForm("Vehicle",routeFields,vehicle,apply)
    for _=1,10 do
        if current()=="Clear Recorded Route" then break end
        key("arrow_d")
    end
    assert(current()=="Clear Recorded Route")
    key("space")
    assert(vehicle.routeRec=="record" and not removed,"Clear must not edit the live row")
    assert(not has("Recorded route: 10"))
end
clearRoute(noop)
key("f")
assert(vehicle.routeRec=="record" and vehicle.drivePath=="path" and vehicle.routePoints=="points")
local reject=true
clearRoute(function(values)
    if reject then return false,"Check vehicle." end
    for k,v in pairs(values) do vehicle[k]=v end
end)
key("end"); key("arrow_u"); key("space")
assert(not removed and vehicle.drivePath=="path" and Menu.formOpen())
reject=false
key("space")
assert(removed==vehicle and vehicle.drivePath=="" and vehicle.routeRec=="" and vehicle.routePoints=="")

-- Race recordings have their own editor command, including train courses.
Menu.openForm("Race",D.inspector("race"),{type="race",routeRec="record"},noop)
assert(not has("Record Route") and not has("Clear Recorded Route"))
key("f")
M.objectives[1]={type="race"}
selected.objectives=1
Menu.openPage("objectives")
assert(has("Record Race Course"))

-- mouse: hover selects, click chooses, right click goes back
Menu.reset()
Menu.toggleMouse(); assert(cursor)
render()
local target
for _,entry in ipairs(render()) do if entry.text == "Tools" then target = entry end end
mouseAt = {200,target.y+5}
render()
assert(emit("onClientKey","mouse_wheel_up",true))
now=now+59
assert(emit("onClientKey","mouse_wheel_up",true))
assert(current()=="Objects & Effects","wheel bursts and a stationary pointer cannot override one step")
now=now+1
assert(emit("onClientKey","mouse_wheel_up",true) and current()=="Pickups")
assert(emit("onClientKey","mouse_wheel_down",true) and current()=="Objects & Effects")
key("arrow_u"); render()
assert(current()=="Pickups","the stationary pointer must not undo keyboard selection")
assert(key("mouse1")); assert(has("Teleport to Objective"))
for _,entry in ipairs(render()) do if entry.text=="Undo" then mouseAt={200,entry.y+5} end end
render()
assert(key("mouse2")); assert(has("Mission Menu"))
Menu.toggleMouse(); mouseAt = nil

-- every page fits small and large screens
for _,size in ipairs({{800,600},{1280,720},{2560,1440}}) do
    sw,sh = size[1],size[2]
    for event in pairs(handlers) do handlers[event] = nil end
    dofile("client/classic_menu.lua")
    Menu = DyomClassicMenu
    Menu.reset()
    for i = 1,12 do
        Menu.reset()
        for _ = 1,i-1 do key("arrow_d") end
        key("space")
        render()
    end
end
-- co-op players: a place and a skin of their own for players 2 to 4
do
    local text,done,cancelled,placing,hidden = "",0,0,nil,nil
    M.start.rot = 0
    DyomGlueEditor = {startGround=function(title,_,values,onDone,options) placing={title,values,onDone,options}; return true end}
    DyomMissionModels.id = function(_,id) return id end
    local coopSpec = {title="Co-op players at the start",note="First sentence. Second one.",text="",skin=0,
        base={x=1,y=2,z=3,rot=90,interior=0},placeDefault="beside player 1",skinDefault="chosen in the lobby",
        change=function(value) text=value end,done=function() done=done+1 end,cancel=function() cancelled=cancelled+1 end,
        hide=function() hidden=true end,show=function() hidden=false end}
    Menu.reset()
    DyomCoopEditor.open(coopSpec)
    assert(has("Player 2") and has("Player 4") and has("Position: beside player 1") and has("Skin: chosen in the lobby") and has("Second one."))
    select("Position"); key("space")
    assert(placing and placing[1]=="Player 2" and hidden and not Menu.formOpen(),"the free camera takes over")
    assert(placing[2].rz==90 and placing[4].look[1]==1 and placing[4].what=="player 2")
    placing[3]({x=10,y=20,z=5,rz=45})
    assert(Menu.formOpen() and not hidden and text=="2:10.00:20.00:6.00:45.0:0::" and has("Position: 10, 20, 6"))
    select("Skin"); key("space")
    browsing.choose({model=7,customModel="guard"}); browsing=nil
    assert(text=="2:10.00:20.00:6.00:45.0:0::guard" and has("Skin: guard"),text)
    key("arrow_l"); assert(text=="2:10.00:20.00:6.00:45.0:0::" and has("Skin: chosen in the lobby"))
    select("Position"); key("arrow_l"); assert(text=="")
    key("f"); assert(done==1 and cancelled==0 and not Menu.formOpen(),"back keeps what was chosen")
    DyomCoopEditor.open(coopSpec); Menu.closeForms(); assert(done==1 and cancelled==1)
end

-- every option of every form is on exactly one page, and no form is longer than a screen
do
    for _,name in ipairs({"wanted","traffic","objects","lowrider"}) do dofile("modules/"..name..".lua") end
    dofile("vehicles/vehicle_trunk.lua")
    local G,O = DyomClassicGroups,DyomObjects
    local forms = {peds=D.peds,vehicles=D.vehicles,pickups=D.pickups,player=D.player}
    for _,row in ipairs(D.types) do forms[row[1]] = D.inspector(row[1]) end
    local objectForm,effect = {},{}
    for _,field in ipairs(O.inspectorFields) do objectForm[#objectForm+1] = field end
    for _,field in ipairs(O.MOVE_FIELDS) do objectForm[#objectForm+1] = setmetatable({key="mv_"..field.key},{__index=field}) end
    for _,field in ipairs(O.EFFECT_FIELDS) do effect[#effect+1] = setmetatable({key="fx_"..field.key},{__index=field}) end
    forms.objects,forms.effect = objectForm,effect
    for name,list in pairs(forms) do
        local shown,places = {},{}
        for _,field in ipairs(list) do if not field.hidden and not ({patrolPath=1,drivePath=1,path=1})[field.key] then shown[#shown+1] = field end end
        local root,groups = G.arrange(shown)
        assert(#root+#groups <= 14,name.." has a long page: "..#root+#groups)
        local function add(keys) for _,key in ipairs(keys) do assert(not places[key],name.." twice: "..key); places[key] = true end end
        add(root)
        for _,group in ipairs(groups) do
            assert(#group.keys > 0 and #group.keys <= 19,name..": "..group.name)
            assert(group.name ~= "Other options",name.." has options without a group: "..table.concat(group.keys," "))
            add(group.keys)
        end
        for _,field in ipairs(shown) do assert(places[field.key],name.." lost: "..field.key) end
    end
    -- a train has a train route, a car a vehicle route
    local _,groups = G.arrange(D.vehicles)
    for _,group in ipairs(groups) do
        if group.name == "Train route" then
            assert(group.disabled({model=411}) and not group.disabled({model=537}))
            assert(group.unavailable("trainSpeed",{model=569}) and not group.unavailable("trainAttach",{model=569}))
        elseif group.name == "Vehicle route" then assert(group.disabled({model=537}) and not group.disabled({model=411})) end
    end
end
print("Classic menu pages, keys, forms, equipment, action queue, files and mouse passed.")
