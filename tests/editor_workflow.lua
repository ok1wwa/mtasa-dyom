-- Run from the repository root with Lua 5.1.
dofile("modules/options.lua")
dofile("vehicles/vehicle_customization.lua")
dofile("modules/objects.lua")
dofile("client/editor_workflow.lua")

local O,W = DyomObjects,DyomEditorWorkflow

local function mission()
    return {peds={},vehicles={},pickups={},objects={},objectives={}}
end

local function object()
    return O.defaultObject(1225,1,2,3,0,0,0,0)
end

local m = mission()
m.vehicles={{model=411},{model=515},{model=584,trailerAttach=2}}
assert(not W.checkTrailerChange(m.vehicles,2,{model=411}))
assert(W.checkTrailerChange(m.vehicles,2,{model=514}))
assert(W.reorder(m,"vehicles",{2,1,3}) and m.vehicles[3].trailerAttach==1)
assert(not W.splice(m,"vehicles",1,{}, {[1]=true}))
m=mission()
m.vehicles={{model=537},{model=411},{model=569,trainAttach=1},{model=570,trainAttach=3}}
assert(W.reorder(m,"vehicles",{2,1,3,4}) and m.vehicles[3].trainAttach==2)
assert(not W.splice(m,"vehicles",2,{}, {[2]=true}))
assert(W.splice(m,"vehicles",2,{{model=411}},{}) and m.vehicles[4].trainAttach==3 and m.vehicles[5].trainAttach==4)
assert(W.checkTrailerChange(m.vehicles,3,{model=538}))
assert(not W.checkTrailerChange(m.vehicles,3,{model=411}))
assert(not W.checkTrailerChange(m.vehicles,3,{trainAttach=5}),"cycle")
assert(not W.checkTrailerChange(m.vehicles,4,{trainAttach=4}),"self-link")
assert(not W.checkTrailerChange(m.vehicles,4,{trainAttach=6}),"missing train")
assert(not W.checkTrailerChange(m.vehicles,5,{trainAttach=3}),"two cars behind one engine")
assert(not W.checkTrailerChange(m.vehicles,5,{interior=1}))
m.vehicles[4].hide=1
assert(W.checkTrailerChange(m.vehicles,5,{spawn=2,trainAttach=3}),"reuse after previous carriage disappears")
assert(not W.checkTrailerChange(m.vehicles,5,{spawn=2}),"unavailable leader")
m=mission()
m.peds={{dropPickup=2}}
m.pickups={{},{}}
assert(W.reorder(m,"pickups",{2,1}) and m.peds[1].dropPickup==1)
assert(W.splice(m,"pickups",1,{{}},{}) and m.peds[1].dropPickup==2)
assert(not W.splice(m,"pickups",2,{}, {[2]=true}))

m = mission()
local warp = {type="warp",warpPlayer="separate",target=1,warpVehicle2=3,warpVehicle3=0,warpVehicle4=2}
m.objectives = {warp}
m.vehicles = {{},{},{}}
assert(W.reorder(m,"vehicles",{3,1,2}))
assert(warp.target==2 and warp.warpVehicle2==1 and warp.warpVehicle3==0 and warp.warpVehicle4==3)
assert(not W.splice(m,"vehicles",1,{}, {[1]=true}))

m = mission()
local cutscene = {type="cutscene",mode="linear",cx=22,ex=50,seconds=4,text="Scene"}
m.objectives = {cutscene,{type="wait"}}
m.peds = {{spawn=2,hide=2,survive=2}, {spawn=0,hide=0}}
m.vehicles = {{spawn=2}}
m.pickups = {{spawn=2}}
m.objects = {object()}
m.objects[1].spawn, m.objects[1].hide = 2,2
local clipboard = {group="peds",rows={W.copy(m.peds[1])}}
local ids,err,shifted,encoded = W.splice(m,"objectives",2,{W.copy(cutscene)},{},clipboard)
assert(ids and ids[1] == 2,err)
assert(m.objectives[1] == cutscene and m.objectives[2] ~= cutscene)
assert(m.objectives[2].ex == 50 and m.objectives[2].text == "Scene")
assert(m.peds[1].spawn == 3 and m.peds[1].hide == 3 and m.peds[1].survive == 3)
assert(m.vehicles[1].spawn == 3 and m.pickups[1].spawn == 3)
assert(m.peds[2].spawn == 0 and m.peds[2].hide == 0)
assert(shifted.rows[1].hide == 3 and clipboard.rows[1].hide == 2)
assert(O.decode(encoded)[1].spawn == 3 and O.decode(encoded)[1].hide == 3)

m = mission()
m.peds = {{name="One"},{name="Two",actions={{kind="move",path="1,2,3"}}},{name="Three"}}
m.objectives = {{type="kill",target=1,actors=" 2, 3"},
    {type="cutscene",mode="follow actor",target=3},
    {type="parallel",taskA="Approach actor",refA=2,taskB="Enter vehicle",refB=1}}
local copied = W.copy(m.peds[2])
assert(W.splice(m,"peds",2,{copied},{}))
assert(m.peds[2] == copied and m.peds[2].actions[1].path == "1,2,3")
m.peds[2].actions[1].path = "4,5,6"
assert(m.peds[3].actions[1].path == "1,2,3")
assert(m.objectives[1].actors == "3,4" and m.objectives[2].target == 4 and m.objectives[3].refA == 3)
assert(not W.splice(m,"peds",2,{}, {[2]=true,[4]=true}))
assert(#m.peds == 4 and m.objectives[2].target == 4)
assert(W.splice(m,"peds",1,{}, {[1]=true,[2]=true}))
assert(#m.peds == 2 and m.objectives[1].actors == "1,2")
assert(m.objectives[2].target == 2 and m.objectives[3].refA == 1)

m = mission()
m.vehicles = {{model=410},{model=411}}
m.peds = {{vehicle=2,seat=0}}
m.objectives = {{type="board",target=1,vehicle=2},{type="vehicleRoute",routeAction="stop",target=2}}
assert(W.splice(m,"vehicles",1,{}, {[1]=true}))
assert(m.peds[1].vehicle == 1 and m.objectives[1].vehicle == 1 and m.objectives[2].target == 1)
assert(not W.splice(m,"vehicles",1,{}, {[1]=true}))

m = mission()
m.pickups = {{},{},{}}
m.objectives = {{type="checkpoint",pickups="2"},{type="collectSet",pickups="3,2"}}
assert(W.splice(m,"pickups",1,{}, {[1]=true}))
assert(m.objectives[1].pickups == "1" and m.objectives[2].pickups == "2,1")

m = mission()
m.objects = {object(),object()}
m.objectives = {{type="touchObject",target=2},
    {type="parallel",taskA="Use object",refA=2,taskB="Destroy object",refB=2}}
assert(W.splice(m,"objects",2,{object()},{}))
assert(m.objectives[1].target == 3 and m.objectives[2].refA == 3 and m.objectives[2].refB == 3)
assert(not W.splice(m,"objects",3,{}, {[3]=true}))

m = mission()
m.objectives = {{type="missionItemCollect",itemId=2},{type="missionItemDeliver",itemId=2}}
assert(not W.splice(m,"objectives",1,{}, {[1]=true}))
assert(W.splice(m,"objectives",1,{}, {[1]=true,[2]=true}))
assert(#m.objectives == 0)

m = mission()
m.peds = {{spawn=100}}
m.objectives = {{type="wait"}}
assert(not W.splice(m,"objectives",1,{{type="wait"}},{}))
assert(#m.objectives == 1 and m.peds[1].spawn == 100)
for i=1,W.limits.pickups do m.pickups[i] = {} end
assert(not W.splice(m,"pickups",2,{{}},{}))
assert(#m.pickups == W.limits.pickups)
m.objects = {object()}
local savedLimit=O.MAX_STRING_LEN
O.MAX_STRING_LEN = 4
assert(not W.splice(m,"objects",1,{object()},{}))
assert(#m.objects == 1)
O.MAX_STRING_LEN=savedLimit

print("Mission workflow reference and transaction checks passed.")


local doorRatios = {}
function setVehicleDoorOpenRatio(_,door,ratio) doorRatios[door] = ratio end
local open = DyomOptions.readOpenVehiclePanels("5,0,5,9")
assert(DyomOptions.writeOpenVehiclePanels(open) == "0,5")
open[5],open[1] = false,true
local draft = {openDoors=DyomOptions.writeOpenVehiclePanels(open)}
local placed = W.copy(draft)
DyomOptions.applyVehicleParts({},placed)
assert(placed.openDoors == "0,1" and doorRatios[0] == 1 and doorRatios[1] == 1 and doorRatios[5] == 0)
DyomOptions.applyVehicleParts({},{openDoors=""})
for door=0,5 do assert(doorRatios[door] == 0) end
doorRatios[0] = 1
DyomOptions.applyVehicleParts({}, {})
assert(doorRatios[0] == 1)
print("Vehicle panel state remains intact through placement, reopening and clearing.")

-- Objective choices use real mission rows, while server validation keeps numeric fields.
local D=DyomOptions
assert(D.names.money=="Add or remove money")
m=mission()
m.peds={{name="Guard"},{name="Sam"}}
m.vehicles={{name="Van"},{name="Cab"}}
m.pickups={{name="Health"},{name="Armour"}}
m.objects={{name="Sign"},{name="Crate",breakable=true}}
m.objectives={{type="missionItemCollect",itemId=8,itemName="Keys"},
    {type="missionItemCollect",itemId=3,itemName="Card"},{type="missionItemDeliver",itemId=3,consumeItem=true}}
local function choices(kind,initial)
    local row=initial or {}
    row.type=kind
    assert(D.apply(D.objective(kind),row,row))
    local fields={}
    for _,field in ipairs(W.objectiveFields(row,m,4)) do fields[field.key]=field end
    return fields
end
for kind in pairs(D.actorTargets) do assert(choices(kind).target.optionLabel(2)=="2: Sam",kind) end
for kind in pairs(D.vehicleTargets) do assert(choices(kind).target.optionLabel(2)=="2: Cab",kind) end
for kind in pairs(O.OBJECTIVE_TYPES) do assert(choices(kind).target.optionLabel(2)=="2: Crate",kind) end
assert(choices("board").vehicle.optionLabel(1)=="1: Van")
assert(choices("warp").warpVehicle4.optionLabel(0)=="Skip")
assert(choices("kill").target.optionLabel(0)=="Enemy group")
assert(choices("kill").actors.multiple[2].label=="2: Sam")
for _,kind in ipairs({"checkpoint","collectSet"}) do
    assert(choices(kind).pickups.multiple[2].label=="2: Armour")
end
local f=choices("parallel")
local ids=f.refA.values
assert(f.refA.optionLabel(1)=="1: Sign" and f.refA.dependsOn=="taskA")
f.refA.updateChoices("Approach actor",1)
assert(ids==f.refA.values and f.refA.optionLabel(1)=="1: Guard" and f.refB.optionLabel(1)=="1: Sign")
f.refB.updateChoices("Enter vehicle",2)
assert(f.refB.optionLabel(2)=="2: Cab")
local destroy=choices("destroyObject",{target=2}).target
assert(#destroy.values==1 and destroy.values[1]==2)
for _,field in ipairs(D.inspector("destroyObject")) do
    if field.key=="target" then assert(not field.values) end
end
local missing=choices("destroy",{target=8}).target
assert(missing.optionLabel(8)=="8: Unavailable")
local item=choices("missionItemDeliver",{itemId=8}).itemId
assert(#item.values==1 and item.optionLabel(8)=="8: Keys")
assert(not W.checkObjectiveTargets(m,{type="missionItemDeliver",itemId=3},4))
assert(not W.checkObjectiveTargets(m,{type="board",target=1,vehicle=4},4))
assert(not W.checkObjectiveTargets(m,{type="collectSet",pickups=""},4))
assert(W.checkObjectiveTargets(m,{type="checkpoint",pickups=""},4))
assert(W.checkObjectiveTargets(m,{type="kill",target=9,actors="2,1"},4))
assert(W.checkObjectiveTargets(m,{type="gunner",gunnerAnchor="ground",target=9},4))
assert(not W.checkObjectiveTargets(m,{type="parallel",taskA="Destroy object",refA=1,taskB="Enter vehicle",refB=1},4))
print("Objective target lists, task changes, unavailable references and multiple selections passed.")

-- Adding and moving vehicles use the same crosshair placement preview.
function getElementType(e) return e.kind end
function getVehicleType(model) return ({[411]="Automobile",[452]="Boat"})[model] end
function getElementDistanceFromCentreOfMassToBaseOfModel(e) return e.base end
local car={kind="vehicle",model=20001,base=0}
assert(W.placementOffset(car,false,411)==0.6)
car.base=0.37
assert(W.placementOffset(car,false,411)==0.37)
car.base=1.14
assert(W.placementOffset(car,false,411)==1.14)
assert(W.placementOffset({kind="vehicle",base=0.3},false,452)==1)
assert(W.placementOffset({kind="ped"},false)==1)
assert(W.placementOffset({kind="marker"},true)==0)
print("Vehicle placement uses live model clearance and preserves other placement offsets.")

-- The mapObjects payload handed back to the editor must follow vehicle IDs.
m=mission()
m.vehicles={{model=411},{model=515}}
m.objects={object()}
m.objects[1].car=2
local changed,why,payload=W.reorder(m,"vehicles",{2,1})
assert(changed,why)
assert(m.vehicles[O.decode(payload)[1].car].model==515)
local edited,msg,_,encoded=W.splice(m,"vehicles",1,{}, {[2]=true})
assert(edited,msg)
assert(O.decode(encoded)[1].car==1)

local actor={actionStart=2,actions={{kind="group",objective=2},{kind="exitVehicle",objective=0}}}
m=mission()
m.peds={actor}
m.objectives={{type="wait"},{type="wait"}}
assert(W.reorder(m,"objectives",{2,1}))
assert(actor.actionStart==1 and actor.actions[1].objective==1 and actor.actions[2].objective==0)
assert(W.splice(m,"objectives",1,{{type="wait"}},{}))
assert(actor.actionStart==2 and actor.actions[1].objective==2)
assert(not W.splice(m,"objectives",1,{}, {[2]=true}))
assert(W.splice(m,"objectives",1,{}, {[1]=true}))
assert(actor.actionStart==1 and actor.actions[1].objective==1)
