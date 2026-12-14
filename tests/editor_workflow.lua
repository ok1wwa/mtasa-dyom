-- Run from the repository root with Lua 5.1.
dofile("options.lua")
dofile("vehicle_customization.lua")
dofile("objects.lua")
dofile("client/editor_workflow.lua")

local O,W = DyomObjects,DyomEditorWorkflow

local function mission()
    return {peds={},vehicles={},pickups={},objects={},objectives={}}
end

local function object()
    return O.defaultObject(1225,1,2,3,0,0,0,0)
end

local m = mission()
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
O.MAX_STRING_LEN = 4
assert(not W.splice(m,"objects",1,{object()},{}))
assert(#m.objects == 1)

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
