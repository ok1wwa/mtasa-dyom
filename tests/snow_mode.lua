-- Run the client with simulated MTA shader bindings. Each texture name must
-- point at exactly one live shader, including when setup fails halfway through.
root,resourceRoot,localPlayer={},{},{}
local events,live,bindings={},{},{}
local textures,shaders,applied,warnings=0,0,0,0
local fail
function addEvent() end
function addEventHandler(name,_,fn) events[name]=fn end
function outputChatBox(text)
    assert(text:find("Snow Mode"))
    warnings=warnings+1
end
function dxCreateTexture(path)
    assert(path=="client/snow/tex"..(textures+1)..".png")
    local file=assert(io.open(path,"rb"))
    assert(file:read(8)=="\137PNG\r\n\26\n")
    file:close()
    if fail=="texture" and textures==2 then return false end
    local t={}
    live[t]="texture"
    textures=textures+1
    return t
end
function dxCreateShader(path,priority,distance,layered,types)
    assert(path=="client/snow/snow.fx" and types=="world,object")
    if fail=="shader" and shaders==2 then return false end
    local s={}
    live[s]="shader"
    shaders=shaders+1
    return s
end
function dxSetShaderValue(s,key,t)
    assert(live[s]=="shader" and key=="gTexture" and live[t]=="texture")
    s.texture=t
    return fail~="value" or shaders~=3
end
function engineApplyShaderToWorldTexture(s,name)
    assert(live[s] and live[s.texture] and not bindings[name])
    if fail=="apply" and applied==100 then return false end
    bindings[name]=s
    applied=applied+1
    return true
end
function engineRemoveShaderFromWorldTexture(s,name)
    assert(bindings[name]==s and live[s])
    bindings[name]=nil
    applied=applied-1
end
function destroyElement(e)
    if live[e]=="shader" then
        assert(live[e.texture])
        shaders=shaders-1
    else
        assert(live[e]=="texture")
        textures=textures-1
    end
    live[e]=nil
end
local function frame(on)
    events.onClientPreRender()
    if on then
        assert(textures==22 and shaders==22 and applied==688)
        assert(bindings.planta256 and bindings.sidewgrass3 and bindings.vehicletyres128)
    else
        assert(not next(live) and not next(bindings) and applied==0 and textures==0 and shaders==0)
    end
end

DyomHome={coopOpen=function() return false end,joinedCoop=function() end}
dofile("modules/options.lua")
for _,choice in ipairs({true,false}) do
    assert(DyomOptions.snowEnabled("default",true,choice)==choice)
    assert(DyomOptions.snowEnabled(nil,true,choice)==choice)
    assert(not DyomOptions.snowEnabled(nil,nil,choice))
    assert(not DyomOptions.snowEnabled("default",false,choice))
    assert(DyomOptions.snowEnabled("enabled",nil,choice))
    assert(not DyomOptions.snowEnabled("disabled",nil,choice))
end
dofile("gamemode/coop.lua")
dofile("client/snow/snow.lua")
local lobby,start,stop=events["dyom:lobby"],events["dyom:started"],events["dyom:ended"]
local other={}
frame(false)
DyomSnow.preview("enabled")
frame(true)
local first=bindings.sidewgrass3
frame(true)
assert(bindings.sidewgrass3==first)
DyomSnow.preview("default")
frame(false)
lobby({},false,true)
assert(DyomCoop.snowMode())
frame(false)
DyomSnow.preview("disabled")
frame(false)
DyomSnow.preview(nil)
lobby({},{host=other,key="legacy:1",snowMode=true})
frame(false)
lobby({},false)
start(other,{localPlayer},"Legacy",true)
frame(true)
first=bindings.sidewgrass3
start(other,{localPlayer},"Legacy retry",true)
frame(true)
assert(bindings.sidewgrass3==first)
stop()
frame(false)
assert(DyomCoop.snowMode())
DyomSnow.preview("default")
frame(false)
DyomSnow.preview("enabled")
frame(true)
start(other,{localPlayer},"Native",false)
frame(false)
stop()
frame(true)
DyomSnow.preview(nil)
frame(false)
DyomCoop.reset()
frame(false)

for i,reason in ipairs({"texture","shader","value","apply"}) do
    fail=reason
    start(localPlayer,{},"Race",true)
    frame(false)
    frame(false)
    assert(warnings==i)
    stop()
    frame(false)
end
fail=nil
start(localPlayer,{},"Race",true)
frame(true)
events.onClientResourceStop()
assert(not next(live) and not next(bindings))
print("Snow preview, lobby, mission overrides, shader reuse, rollback and cleanup passed.")

-- Two hosts can play the same cached Legacy mission with different settings.
local received={}
function triggerClientEvent(target,event,_,host,members,name,snow)
    if event=="dyom:started" then received[target]=snow end
end
local server,commands,timers=dofile("tests/support/coop_server.lua")
local host,guest={name="host"},{name="guest"}
local mission={legacy=true,start={x=0,y=0,z=0,rot=0,int=0},
    player={skin=7,health=100,weapon=0,weapons=""},
    vehicles={},peds={},pickups={},objectives={{type="countdown",timeLimit=0,seconds=10}}}
source,client=resourceRoot,host
server["dyom:snowMode"](true)
client=nil
DyomCore.start(host,mission,false,{guest})
assert(DyomCore.running[host].snowMode and mission.snowMode==nil)
timers[1200]()
source=guest
server.onPlayerQuit("Timed out")
local back={name=guest.name}
commands.dyomrejoin(back)
assert(received[back]==true)
local otherHost={name="other"}
DyomCore.start(otherHost,mission,false,{})
assert(not DyomCore.running[otherHost].snowMode and DyomCore.running[host].snowMode)
