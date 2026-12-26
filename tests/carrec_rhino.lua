-- Lua 5.1, from the repository root.
local events,_,timers=dofile("tests/support/coop_server.lua")
function getElementHealth() return 1000 end   -- a healthy tank (the shared stub reports 0)
dofile("modules/carrec.lua")
dofile("server/server_carrec.lua")
local C=DyomCarrec
local first={100,0,0,0,0,0,0,0,0,0,0,0}
local last={1100,0,0,0,0,0,0,0,0,0,0,0}
local legacy=assert(C.encode({first,last}))
assert(legacy:sub(1,4)=="cr1|" and C.validate(legacy,432))
assert(not C.decode(legacy..",1"))
first[13],first[14]=3.1,-0.1
last[13],last[14],last[15],last[16],last[17]=-3,0.2,0,30,2
local shot={400,0,0,0,0,0,0,0,0,0,0,0,-3.1,0.1,0,20,2}
local raw=assert(C.encode({first,shot,last}))
local decoded=assert(C.decode(raw))
assert(C.info(raw).shots==2 and C.info(legacy).shots==0)
assert(decoded.duration==1000 and #decoded.shots==2 and decoded.shots[1].time==300)
assert(not C.validate(raw,411) and not C.decode(raw..",2"))
local yaw,pitch=select(13,C.sample(decoded,150))
assert(math.abs(math.abs(yaw)-math.pi)<0.001 and pitch==0)
assert(not C.decode(raw:gsub("3000,200$","30000,200")))
assert(not C.decode(raw:gsub(";1100,", ";401,")))

local driver,host,guest,other={},{dim=1},{dim=1},{dim=2}
local tank={dim=1,model=432,[0]=driver}
local now,shots,hits=0,{},0
local function noop() end
function getTickCount() return now end
function getElementModel(e) return e.model end
function getElementType(e) return e==driver and "ped" or "player" end
function getElementsByType() return {host,guest,other} end
function getVehicleType() return "Automobile" end
function getElementData() return nil end
function getElementVelocity() return 0,0,0 end
setVehicleEngineState,setElementVelocity=noop,noop
local synced={}
function getElementSyncer() return false end
function triggerClientEvent(audience,name,_,car,x,y,z)
    if name=="dyom:carrecStart" and audience==guest then synced[#synced+1]=y.elapsed end
    if name~="dyom:carrecShot" then return end
    assert(#audience==2 and audience[1]==host and audience[2]==guest)
    assert(car==tank and x==0 and z==2)
    shots[#shots+1]=y
end
function DyomObjects.tankImpact(car) assert(car==tank); hits=hits+1 end
local route={routeRec=raw,routeScale=200,routeLoop=true}
assert(not C.startPlayback({model=411},route))
assert(C.startPlayback(tank,route))
local tick=timers[50]
now=149; tick()
assert(#shots==0)
now=150; tick(); tick()
assert(#shots==1 and shots[1]==20)
now=660; tick()
assert(#shots==3 and shots[2]==30 and shots[3]==20 and hits==3)
local saved=assert(C.capturePlayback(tank))
assert(saved.elapsed==1320 and saved.routeLoop and saved.routeScale==200 and saved.shotIndex==2)
guest.dim=2
timers[250]()
guest.dim=1
timers[250]()
timers[250]()
assert(#synced==1 and synced[1]==1320,"a returning viewer resumes once, with the full loop clock")
C.stopPlayback(tank,false,false)
now=900
assert(C.startPlayback(tank,saved))
tick()
assert(#shots==3 and hits==3,"restoring a loop must not replay old impacts")
C.stopPlayback(tank,false,false)
now=1100; tick()
assert(#shots==3)
route.routeLoop=false
assert(C.startPlayback(tank,route))
now=1250; tick()
now=1600; timers[250](); tick()
assert(#shots==5 and shots[5]==30 and hits==5)
assert(C.startPlayback(tank,route))
tank[0]=host
now=1900; tick()
assert(#shots==5)
timers[250]()
assert(not C.capturePlayback(tank),"the server ends playback when a player takes over")

-- Exercise a viewer, including the last blast arriving after local completion.
localPlayer=host
tank[0]=driver
function isElementStreamedIn() return true end
function getVehicleComponentPosition(e,name,base)
    assert(e==tank and name=="misc_c" and base=="world")
    return 0,4,2
end
function setVehicleTurretPosition(e,a,b) assert(e==tank); yaw,pitch=a,b end
setPedAnalogControlState,setPedControlState,setElementAngularVelocity=noop,noop,noop
local flashes,blasts=0,0
function fxAddTankFire(x,y,z,dx,dy,dz)
    assert(y==4 and dy==26 and dz==0)
    flashes=flashes+1
end
function createExplosion(x,y,z,kind)
    assert(C.playingShot and kind==10 and y==30)
    blasts=blasts+1
end
dofile("client/vehicle_routes.lua")
local stops=0
function isElementSyncer() return true end
function triggerServerEvent() stops=stops+1 end
yaw,pitch=nil,nil
tank[0]=nil -- vehicle streamed before its driver
events["dyom:carrecStart"](tank,raw,{elapsed=100})
events.onClientPreRender(16)
assert(stops==0 and not yaw,"a missing local occupant cannot cancel a route")
tank[0]=host
events.onClientPreRender(16)
assert(not yaw,"do not move a human driver's vehicle")
tank[0]=driver
now=now+50
events.onClientPreRender(16)
assert(math.abs(math.abs(yaw)-math.pi)<0.001 and pitch==0)
now=now+850
events.onClientPreRender(16)
assert(yaw==-3 and pitch==0.2)
events["dyom:carrecShot"](tank,0,30,2)
localPlayer=other
events["dyom:carrecShot"](tank,0,30,2)
assert(blasts==1 and flashes==1 and not C.playingShot)
print("Rhino route validation, co-op shots, looping, timing and viewer playback passed.")
