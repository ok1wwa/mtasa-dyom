-- DYOM tester, the test player's side: walks, aims, presses controls, looks at places and reports errors.
-- Only does something after the player typed /dyomtester on (the server checks it, and says so here).
local active = false
local job            -- what runs every frame: {update=function(now) ... end, stop=function() ... end}
local asks = {}
local menuOf         -- the DYOM resource whose menu is being read
local sw,sh = guiGetScreenSize()
local frames,fps,countedAt = 0,0,getTickCount()

addEvent("dyomtester:on",true)
addEvent("dyomtester:ask",true)

local function answer(ticket,value,problem) triggerServerEvent("dyomtester:answer",resourceRoot,ticket,value,problem) end

local held = {}
local function hold(control,on)
    if on then held[control] = true elseif not held[control] then return else held[control] = nil end
    setPedControlState(localPlayer,control,on)
end
local function release()
    for control in pairs(held) do setPedControlState(localPlayer,control,false) end
    held = {}
end

local function finish()
    local current = job
    job = nil
    release()
    if current and current.stop then current.stop() end
end
-- a job ends by itself or when its time is up; its result goes to the server once
local function run(ticket,seconds,update,result)
    finish()
    local ends = getTickCount()+seconds*1000
    job = {update=function(now)
        if now >= ends or update(now) then
            finish()
            answer(ticket,result())
        end
    end}
end

addEventHandler("dyomtester:on",resourceRoot,function(on) 
    active = on == true
    if active then return end
    finish()
    if menuOf and getResourceFromName(menuOf) then call(getResourceFromName(menuOf),"dyomTesterMenu","off") end
    menuOf = nil
end)
addEventHandler("onClientResourceStop",resourceRoot,function() finish() end)

-- script errors of the game go to the tester's log
local sentAt,sentCount = 0,0
addEventHandler("onClientDebugMessage",root,function(message,level,file,line)
    if not active or level == 3 or level == 0 then return end
    local now = getTickCount()
    if now-sentAt > 1000 then sentAt,sentCount = now,0 end
    sentCount = sentCount+1
    if sentCount <= 15 then triggerServerEvent("dyomtester:log",resourceRoot,tostring(message):sub(1,500),level,file,line) end
end)

addEventHandler("onClientPreRender",root,function()
    frames = frames+1
    local now = getTickCount()
    if now-countedAt >= 1000 then fps,frames,countedAt = frames,0,now end
    if job then job.update(now) end
end)

-- a small sign, so nobody wonders why the character moves by itself
addEventHandler("onClientRender",root,function()
    if active then dxDrawText(job and "AI TESTER: PLAYING" or "AI TESTER ON",0,4,sw-8,24,tocolor(150,200,255,190),1,"default-bold","right") end
end)

function asks.fps(ticket) answer(ticket,fps) end

function asks.walk(ticket,data)
    local x,y,z,speed,seconds,radius = unpack(data)
    if isPedInVehicle(localPlayer) then return answer(ticket,nil,"The player is in a vehicle. Use leave first, or press with accelerate.") end
    local best,bestAt,arrived,stuck,jumpUntil = math.huge,getTickCount(),false,0,0
    run(ticket,seconds,function(now)
        local px,py = getElementPosition(localPlayer)
        local distance = getDistanceBetweenPoints2D(px,py,x,y)
        if distance <= radius then arrived = true; return true end
        if isPedDead(localPlayer) or isPedInVehicle(localPlayer) then return true end
        if distance < best-0.3 then best,bestAt = distance,now end
        if now-bestAt > 2500 then
            -- no progress: a hop first, as a player would try; after the third time the way is blocked
            stuck,bestAt = stuck+1,now
            if stuck > 3 then return true end
            jumpUntil = now+300
        end
        local _,_,pz = getElementPosition(localPlayer)
        setCameraTarget(x,y,pz+0.6)
        hold("walk",speed == "walk")
        hold("sprint",speed == "sprint")
        hold("jump",now < jumpUntil)
        hold("forwards",true)
    end,function()
        local px,py,pz = getElementPosition(localPlayer)
        return {arrived=arrived,blocked=stuck > 3,metresLeft=math.floor(getDistanceBetweenPoints2D(px,py,x,y)*10)/10,
            heightDifference=z ~= 0 and math.floor((pz-z)*10)/10 or nil}
    end)
end

function asks.press(ticket,data)
    local controls,seconds = unpack(data)
    run(ticket,seconds,function() for _,name in ipairs(controls) do hold(name,true) end end,function() return true end)
end

local function angles(x1,y1,z1,x2,y2,z2)
    local flat = getDistanceBetweenPoints2D(x1,y1,x2,y2)
    return math.atan2(x2-x1,y2-y1),math.atan2(z2-z1,math.max(0.01,flat))
end
local function turn(a) return (a+math.pi)%(2*math.pi)-math.pi end

function asks.shoot(ticket,data)
    local element,seconds = unpack(data)
    if not isElement(element) then return answer(ticket,nil,"The target is not there.") end
    if isPedInVehicle(localPlayer) then return answer(ticket,nil,"Leave the vehicle before shooting.") end
    if getPedWeapon(localPlayer) < 22 then return answer(ticket,nil,"The player holds no gun: add \"weapon\": 30 to the step.") end
    local yaw,pitch,shots,hits,began,lastShot = 0,0,0,0,getTickCount(),0
    local function fired(_,_,_,_,_,_,hit)
        shots = shots+1
        if hit == element then hits = hits+1 end
    end
    addEventHandler("onClientPlayerWeaponFire",localPlayer,fired)
    run(ticket,seconds,function(now)
        if not isElement(element) or getElementType(element) == "ped" and isPedDead(element) then return true end
        local x,y,z = getElementPosition(element)
        if getElementType(element) == "ped" then
            local bx,by,bz = getPedBonePosition(element,3)
            if bx then x,y,z = bx,by,bz end
        end
        local px,py,pz = getElementPosition(localPlayer)
        hold("aim_weapon",true)
        -- the crosshair is beside the middle of the screen: turn the camera until the barrel's line meets the target
        local sx,sy,szz = getPedTargetStart(localPlayer)
        local ex,ey,ez = getPedTargetEnd(localPlayer)
        local error = math.pi
        if sx and ex and now-began > 400 then
            local wantYaw,wantPitch = angles(sx,sy,szz,x,y,z)
            local isYaw,isPitch = angles(sx,sy,szz,ex,ey,ez)
            local dYaw,dPitch = turn(wantYaw-isYaw),wantPitch-isPitch
            error = math.abs(dYaw)+math.abs(dPitch)
            yaw,pitch = math.max(-0.6,math.min(0.6,yaw+dYaw*0.2)),math.max(-0.6,math.min(0.6,pitch+dPitch*0.2))
        end
        local baseYaw,basePitch = angles(px,py,pz+0.6,x,y,z)
        baseYaw,basePitch = baseYaw+yaw,math.max(-1.3,math.min(1.3,basePitch+pitch))
        setCameraTarget(px+math.sin(baseYaw)*math.cos(basePitch)*50,py+math.cos(baseYaw)*math.cos(basePitch)*50,pz+0.6+math.sin(basePitch)*50)
        -- tap the trigger, for pistols too
        if error < 0.05 and now-lastShot > 260 then lastShot = now end
        hold("fire",now-lastShot < 130)
    end,function() return {shots=shots,hits=hits} end)
    job.stop = function() removeEventHandler("onClientPlayerWeaponFire",localPlayer,fired) end
end

function asks.key(ticket,data)
    triggerEvent("onClientKey",root,data[1],true)
    setTimer(function() triggerEvent("onClientKey",root,data[1],false); answer(ticket,true) end,120,1)
end

function asks.command(ticket,data) answer(ticket,executeCommandHandler(data[1],data[2]) == true) end

-- the main menu (client/tester_menu.lua of MTA DYOM); "waiting" = it is still opening
function asks.menu(ticket,data)
    local resource = getResourceFromName(data[1])
    if not resource then return answer(ticket,nil,"MTA DYOM is not running in the game.") end
    menuOf = data[1]
    local began,timer = getTickCount(),nil
    local function try()
        local value,reason = call(resource,"dyomTesterMenu",unpack(data,2,4))
        if value then killTimer(timer); return answer(ticket,value) end
        if reason == "waiting" and getTickCount()-began < 10000 then return end
        killTimer(timer)
        answer(ticket,nil,reason == "waiting" and "The menu did not open." or reason or "This version of MTA DYOM has no menu support for the tester.")
    end
    timer = setTimer(try,100,0)
end

function asks.view(ticket,data)
    setCameraMatrix(data[1],data[2],data[3],data[4],data[5],data[6],0,data[7])
    answer(ticket,true)
end
function asks.viewEnd(ticket) setCameraTarget(localPlayer); answer(ticket,true) end

-- what is at a point: the floor under it, water, a roof, and whether the point is inside a wall
function asks.probe(ticket,data)
    local x,y,z = unpack(data)
    local began = getTickCount()
    local timer
    local function look()
        local hit,_,_,floor = processLineOfSight(x,y,z+1.5,x,y,z-60,true,false,false,true,false,false,false,false,localPlayer)
        if not hit and getTickCount()-began < 4000 then return end
        killTimer(timer)
        local roofed,_,_,roof = processLineOfSight(x,y,z+1.5,x,y,z+60,true,false,false,true,false,false,false,false,localPlayer)
        local free = {}
        for i,side in ipairs({{"north",0,1},{"east",1,0},{"south",0,-1},{"west",-1,0}}) do
            local wall,wx,wy = processLineOfSight(x,y,z+0.5,x+side[2]*10,y+side[3]*10,z+0.5,true,false,false,true,false,false,false,false,localPlayer)
            free[side[1]] = wall and math.floor(getDistanceBetweenPoints2D(x,y,wx,wy)*10)/10 or 10
        end
        local water = getWaterLevel(x,y,z+5)
        answer(ticket,{x=x,y=y,z=z,floor=hit and math.floor(floor*100)/100 or false,
            aboveFloor=hit and math.floor((z-floor)*100)/100 or nil,water=water or false,
            roof=roofed and math.floor(roof*100)/100 or false,clearMetres=free})
    end
    timer = setTimer(look,150,0)
end

addEventHandler("dyomtester:ask",resourceRoot,function(ticket,what,data)
    if not active then return answer(ticket,nil,"The tester is off in this game.") end
    local action = asks[what]
    if not action then return answer(ticket,nil,"Unknown question.") end
    action(ticket,data)
end)
