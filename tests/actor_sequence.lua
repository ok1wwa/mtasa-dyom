-- Run from the repository root. Actor sequences: "start at objective" for a sequence and for an animation, and
-- the "Change group" step (at an objective, after a delay), also through a retry.
dofile("modules/options.lua")
local src = io.open("server/server.lua"):read("*a")
local function cut(from, to)
    local a = assert(src:find(from, 1, true), from)
    local b = assert(src:find(to, a, true), to)
    return src:sub(a, b - 1)
end
local chunk = "local D, msg = ...\n" .. cut("local function actorAnimation", "local function alertActor")
    .. "\nreturn updateActorActions, stopActorActions"
local data, anims = {}, {}
function isElement(e) return type(e) == "table" end
function isPedDead(e) return e.dead end
function isPedInVehicle() return false end
function isElementFrozen() return false end
function setElementData(e, k, v) data[e] = data[e] or {}; data[e][k] = v end
function removeElementData(e, k) if data[e] then data[e][k] = nil end end
function setPedAnimation(e, block, name) anims[e] = block and (block .. "/" .. name) or nil; return true end
function getElementPosition(e) return 0, 0, 0 end
function getElementInterior() return 0 end
function getDistanceBetweenPoints2D() return 0 end
local update = assert((loadstring or load)(chunk, "server/server.lua parts", "t", _G))(DyomOptions, function() end)
dofile("server/server_data.lua")
dofile("server/server_retry.lua")
local R = DyomRetry

local leaving={}
DyomPedSync={isExiting=function(p) return leaving[p] end,animateExit=function(p,v,seat) leaving[p]=seat end}
local actor = {}
local function mission(steps, startAt, idle)
    local s = {idx = 1, peds = {actor}, m = {peds = {{group = "neutral"}}}, groupNow = {}, alerted = {}, actorActions = {}}
    s.actorActions[actor] = {steps = steps, index = 0, startAt = startAt, idle = idle}
    data[actor], anims[actor] = {}, nil
    return s
end
local function tick(s, now) local st = s.actorActions[actor]; if st then update(s, actor, st, now) end end

-- 1. a sequence that starts at objective 2; its group change waits for objective 3, then 2 s more
local steps = {
    {kind = "group", group = "enemy1", objective = 3, seconds = 2},
    {kind = "animation", block = "ped", anim = "fucku", seconds = 3, loop = false},
}
local s = mission(steps, 2)
tick(s, 0)
assert(s.actorActions[actor].index == 0 and not anims[actor], "waits for objective 2")
s.idx = 2; tick(s, 1000)
assert(s.actorActions[actor].index == 0, "objective 2: the group change waits for its own objective 3")
s.idx = 3; tick(s, 2500)
assert(s.actorActions[actor].current == steps[1] and data[actor]["dyom:group"] == nil, "objective 3: the 2 s start")
tick(s, 4400)
assert(data[actor]["dyom:group"] == nil, "not yet")
tick(s, 4600)
assert(data[actor]["dyom:group"] == "enemy1" and s.groupNow[1] == "enemy1", "objective 3 + 2 s: an enemy now")
assert(anims[actor] == "ped/fucku", "the next step follows at once")

-- 1b. any step can wait for an objective: here the second animation waits for objective 5
local dance = {
    {kind = "animation", block = "ped", anim = "idle", seconds = 1, loop = false},
    {kind = "animation", block = "dancing", anim = "dance_loop", seconds = 3, loop = true, objective = 5},
}
s = mission(dance)
tick(s, 0)
assert(anims[actor] == "ped/idle", "the first step plays at once")
tick(s, 1100); tick(s, 1200)
assert(s.actorActions[actor].index == 1 and anims[actor] == nil, "after it, the next step waits for objective 5")
s.idx = 5; tick(s, 1300)
assert(anims[actor] == "dancing/dance_loop", "objective 5: it starts")
local fields = {}
for kind,list in pairs(DyomOptions.actorActionFields) do
    for _,field in ipairs(list) do if field.key == "objective" then fields[kind] = true end end
end
assert(fields.move and fields.animation and fields.jump and fields.group and fields.exitVehicle, "every step type has Start at objective")
local read = DyomOptions.readActorActions({{kind = "move", path = "1,2,3", speed = "run", timeout = 0, loop = false, objective = 4}})
assert(read and read[1].objective == 4, "a move step keeps its objective")

-- 2. a change with no objective and no delay happens right away
s = mission({{kind = "group", group = "friend", objective = 0, seconds = 0}})
tick(s, 0)
assert(data[actor]["dyom:group"] == "friend", "at once")
s = mission({{kind = "group", group = "neutral", objective = 0, seconds = 0}})
tick(s, 0)
assert(s.groupNow[1] == nil, "back to its own group: nothing to remember")

-- 3. an actor's own animation can wait for an objective too
s = mission({}, 4, {"ped", "smoke"})
tick(s, 0)
assert(not anims[actor], "the animation waits")
s.idx = 4; tick(s, 100)
assert(anims[actor] == "ped/smoke" and not s.actorActions[actor], "objective 4: it plays")

-- 4. a retry keeps the waiting change with the time it had left, and the start objective
s = mission({{kind = "group", group = "enemy2", objective = 0, seconds = 10}}, nil)
tick(s, 0)
local saved = R.captureAction(s.actorActions[actor], 4000)
local resumed = R.resumeAction(saved, 50000)
assert(resumed.index == 0 and math.abs(resumed.steps[1].seconds - 6) < 0.01, "6 s left after the retry")
assert(steps[1].seconds == 2, "the mission's own step is untouched")
s.actorActions[actor] = resumed
tick(s, 50000); tick(s, 55000)
assert(data[actor]["dyom:group"] == nil, "still waiting")
tick(s, 56100)
assert(data[actor]["dyom:group"] == "enemy2", "changes after the remaining time")
local waiting = R.resumeAction(R.captureAction({steps = {}, index = 0, startAt = 5, idle = {"ped", "smoke"}}, 0), 0)
assert(waiting.startAt == 5 and waiting.idle[2] == "smoke", "a retry keeps the start objective")

-- 5. the editor's data: the field and the step are valid, the step form shows readable group names
local ok = DyomOptions.readActorActions({{kind = "group", group = "enemy3", objective = 2, seconds = 1.5}})
assert(ok and ok[1].group == "enemy3" and ok[1].objective == 2, "a group step reads back")
assert(not DyomOptions.readActorActions({{kind = "group", group = "aliens"}}), "unknown groups are refused")
assert(DyomOptions.actorActionFields.group[1].optionLabel("enemy1") == "Enemy1", "readable group names")
-- Three passengers share a car. A checkpoint keeps the remaining delay.
dofile("vehicles/vehicle_doors.lua")
function setElementRotation() end
local car = {}
function isPedInVehicle(p) return p.car ~= nil end
function getPedOccupiedVehicle(p) return p.car end
function getPedOccupiedVehicleSeat(p) return p.seat end
function getElementMatrix(v)
    assert(v == car)
    return {{0,1,0},{-1,0,0},{0,0,1},{10,20,3}}
end
function setPedDoingGangDriveby(p,on) p.driveby = on end
function removePedFromVehicle(p)
    assert(p.car == car and p.driveby == false)
    if p.exitBlocked then return false end
    p.car = nil
    return true
end
function setElementPosition(p,x,y,z) p.x,p.y,p.z = x,y,z end
local exits = assert(DyomOptions.readActorActions({
    {kind="exitVehicle",objective=2,seconds=1.5},
    {kind="jump",forward=true},
}))
s = mission(exits)
s.actorActions,s.peds = {},{}
for seat=1,3 do
    local passenger = {car=car,seat=seat,driveby=true}
    s.peds[seat] = passenger
    s.actorActions[passenger] = {steps=exits,index=0}
    update(s,passenger,s.actorActions[passenger],0)
    assert(passenger.car and s.actorActions[passenger].index == 0)
end
s.idx = 2
for _,p in ipairs(s.peds) do
    update(s,p,s.actorActions[p],1000)
    s.actorActions[p] = R.resumeAction(R.captureAction(s.actorActions[p],1500),5000)
    update(s,p,s.actorActions[p],5000)
    update(s,p,s.actorActions[p],5999)
    assert(p.car and p.driveby)
    p.exitBlocked=true
    update(s,p,s.actorActions[p],6000)
    assert(p.car==car and s.actorActions[p].current.kind=="exitVehicle" and not leaving[p])
    p.exitBlocked=false
    update(s,p,s.actorActions[p],6050)
    update(s,p,s.actorActions[p],6500)
    assert(not p.car and not p.driveby and leaving[p]==p.seat and s.actorActions[p].index==1)
    leaving[p]=nil
    update(s,p,s.actorActions[p],7400)
    assert(data[p]["dyom:actionStep"].kind == "jump")
end
assert(s.peds[1].x < s.peds[3].x and s.peds[2].y < s.peds[3].y)
s = mission({{kind="exitVehicle",seconds=5}})
tick(s,0)
assert(not s.actorActions[actor], "already on foot: finish the step")
-- a walk sends the whole route with a count of passed points (the actor no longer stops at each point waiting for
-- the next one); the count goes up as the server sees it pass them
do
    local at = {0,0,0}
    local savedPos = getElementPosition
    getElementPosition = function() return at[1],at[2],at[3] end
    s = mission({{kind="move",path="10,0,0;20,0,0;30,0,0",speed="run",timeout=0,loop=false}})
    tick(s,0)
    local step = data[actor]["dyom:actionStep"]
    assert(step.kind=="move" and #step.path==3 and step.passed==0 and step.loop==false and step.id,"the whole route")
    assert(type(step.tights)=="table" and #step.tights==3)
    local id = step.id
    at = {10.5,0,0}; tick(s,100)
    step = data[actor]["dyom:actionStep"]
    assert(step.passed==1 and step.id==id and #step.path==3,"one passed, same walk")
    at = {20,0,0}; tick(s,200)
    assert(data[actor]["dyom:actionStep"].passed==2)
    at = {30,0,0}; tick(s,300)
    assert(not s.actorActions[actor] or not s.actorActions[actor].points,"the walk is over at the last point")
    getElementPosition = savedPos
end
print("Actor sequence and vehicle exits passed.")
