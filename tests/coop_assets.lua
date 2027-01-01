-- Two isolated client Lua environments, the server's real package scanner,
-- chunk protocol and readiness handlers. Only MTA and the filesystem are mocked.
local events,commands,timers=dofile("tests/support/coop_server.lua")
local unpack=unpack or table.unpack
local clients,queue={},{}
local function enqueue(fn,...)
    local args={...}
    queue[#queue+1]=function() fn(unpack(args)) end
end
local function flush()
    while queue[1] do table.remove(queue,1)() end
end
function triggerClientEvent(target,event,_,...)
    for _,player in ipairs(clients[target] and {target} or target) do
        local fn=clients[player].events[event]
        if fn then enqueue(fn,...) end
    end
    return true
end
function triggerLatentClientEvent(player,event,rate,__,...)
    assert(rate==4*1024*1024)
    return triggerClientEvent(player,event,...)
end
function getLatentEventHandles() return {} end
function hash(_,bytes) return ("%064x"):format(bytes:byte(-1)) end
function getVehicleNameFromModel(id) if id==411 then return "Infernus" end end
local files={}
for i,name in ipairs({"411_red","411_blue","24_custom"}) do
    for ext,kind in pairs({dff=16,txd=22}) do
        local path="missions/demo/"..(i==3 and "weapons/" or "vehicles/")..name.."."..ext
        files[path]=string.char(kind).."\0\0\0\1\0\0\0\0\0\0\0"..string.char(i==3 and 87 or 64+i)
    end
end
-- A binary DFF that crosses a 1 MiB boundary, including embedded zeroes.
local large="missions/demo/vehicles/411_red.dff"
files[large]="\16\0\0\0\1\0\16\0\0\0\0\0"..string.rep("\0\255",524288).."A"
function pathIsDirectory(path)
    return path=="missions/demo/vehicles" or path=="missions/demo/weapons"
        or path=="missions/demo/actors" or path=="legacy/actors"
end
function pathListDir(path)
    local names={}
    for file in pairs(files) do if file:sub(1,#path)==path then names[#names+1]=file:sub(#path+2) end end
    return names
end
function fileExists(path) return files[path]~=nil end
pathIsFile=fileExists
function fileOpen(path) return files[path] end
function fileGetSize(data) return #data end
function fileRead(data) return data end
function fileClose() end

local function attach(player,first,reject,cache)
    local localFiles=cache or {}
    local red,blue={model=411},{model=411}
    local c=setmetatable({events={},red=red,blue=blue,downloads=0},{__index=_G})
    c.cache=localFiles
    clients[player]=c
    function c.addEventHandler(name,_,fn) c.events[name]=fn end
    function c.addCommandHandler() end
    function c.triggerServerEvent(name,_,...)
        if name=="dyom:requestMissionAsset" then c.downloads=c.downloads+1 end
        enqueue(function(...)
            source,client=resourceRoot,player
            assert(events[name],name)(...)
        end,...)
    end
    function c.setTimer(fn,ms,_,...)
        if ms<1000 then enqueue(fn,...) end
    end
    function c.fileExists(path) return localFiles[path]~=nil end
    function c.fileOpen(path) return localFiles[path] end
    function c.fileGetSize(file) return #file end
    function c.fileRead(file) return file end
    function c.fileClose() end
    function c.fileDelete(path) localFiles[path]=nil end
    function c.fileCreate(path) return path end
    function c.fileWrite(path,data) localFiles[path]=data; return #data end
    function c.getElementsByType(kind) return kind=="vehicle" and {red,blue} or {} end
    function c.getElementType() return "vehicle" end
    function c.getElementModel(e) return e.model end
    function c.setElementModel(e,id) e.model=id; return true end
    function c.getElementData(e) return {100,e==red and "411_red" or "411_blue",411} end
    function c.engineRequestModel() first=first+1; return first end
    function c.engineLoadTXD(path) assert(localFiles[path]); return {} end
    function c.engineLoadDFF(path)
        local tail=assert(localFiles[path]):sub(-1)
        if tail~=reject and not (reject=="A" and tail=="W") then return {} end
    end
    function c.dxCreateShader() return {} end
    function c.engineGetModelTextureNames(id) assert(id==348); return {"base"} end
    function c.engineImportTXD() return true end
    function c.engineReplaceModel() return true end
    function c.engineRestoreModel() end
    function c.engineFreeModel() end
    function c.destroyElement() end
    for _,path in ipairs({"client/mission_assets.lua","client/mission_weapons.lua","client/dff_strip.lua","client/mission_models.lua"}) do
        if setfenv then setfenv(assert(loadfile(path)),c)()
        else assert(loadfile(path,"t",c))() end
    end
    c.events["dyom:started"]=function(_,_,_,snow) c.snow=snow end
    c.events["dyom:playStarted"]=function(_,_,_,_,author) c.author=author end
    return c
end

local host,guest={name="Host"},{name="Guest"}
local a,b=attach(host,20000),attach(guest,22000,"A")
local mission={start={x=0,y=0,z=0,rot=0,int=0},player={skin=7,health=100,weapon=0,weapons=""},
    vehicles={},peds={},pickups={},objectives={{type="countdown",timeLimit=0,seconds=10}}}
local function scan()
    local package={used={}}
    DyomPackages.prepareVisuals("demo",{player={weapon=24,customWeapon="24_custom"},objectives={},vehicles={
        {model=411,customModel="411_red"},{model=411,customModel="411_blue"}}},package)
    assert(#package.used==6)
    return package
end
local package=scan()
mission.snowMode="enabled"
mission.name,mission.author="Race","Original Creator"
DyomCore.start(host,mission,false,{guest},false,nil,nil,package)
local session=DyomCore.running[host]
assert(session.dim==100 and not host.dim)
flush()
assert(not next(session.pendingAssets) and not host.dim)
timers[250]()
flush()
assert(a.downloads==7 and b.downloads==7 and a.snow and b.snow)
local largePath="mission_asset_cache/"..hash("sha256",files[large])..".dff"
assert(a.cache[largePath]==files[large] and b.cache[largePath]==files[large])
assert(a.author==mission.author and b.author==mission.author)
assert(a.red.model==411 and b.red.model==411)
assert(session.fallbacks["weapons:348:24_custom"])
assert(a.blue.model>20000 and b.blue.model>22000 and a.blue.model~=b.blue.model)
assert(host.dim==100 and guest.dim==100)
source=guest
events.onPlayerQuit("Timed out")
local back={name="Guest"}
local c=attach(back,24000,"B")
commands.dyomrejoin(back)
assert(not back.dim and #session.members==0)
flush()
assert(back.dim==100 and session.members[1]==back and c.snow)
assert(c.author==mission.author)
assert(a.red.model==411 and a.blue.model==411 and c.red.model==411 and c.blue.model==411)
print("Two-client transfer, different local IDs, shared model failures and Co-op rejoin passed.")

-- Replay the same mission with a warm client and a new Lua VM using the
-- previous guest's disk cache. Neither should request a single chunk.
local function restart()
    DyomCore.start(host,mission,false,{back},false,nil,nil,scan())
    flush()
    timers[250]()
    flush()
    assert(not DyomCore.running[host].pendingAssets)
end
c=attach(back,26000,nil,c.cache)
restart()
assert(a.downloads==7 and c.downloads==0)
-- Corrupt just one file between client sessions. Re-fetch only that file.
c.cache["mission_asset_cache/"..hash("sha256","A")..".txd"]="broken"
c=attach(back,28000,nil,c.cache)
restart()
assert(a.downloads==7 and c.downloads==1)
print("Restart used memory and disk caches without downloads. One damaged file triggered one request.")
files["missions/demo/vehicles/411_blue.txd"]=files["missions/demo/vehicles/411_blue.txd"]:sub(1,-2).."C"
restart()
assert(a.downloads==8 and c.downloads==2)
print("One modified asset caused just one new request per client.")

-- Replay uses content from the recorded run, even in a new VM, without
-- borrowing a same-named editor slot or downloading a missing file.
local clip={}
local red=a.DyomMissionModels.captureModel(clip,a.red)
local blue=a.DyomMissionModels.captureModel(clip,a.blue)
assert(red and blue and red~=blue)
local replay=attach(back,30000,nil,c.cache)
local M,p=replay.DyomMissionModels,{}
local first=M.replayModel(p,clip,"vehicles",red,411)
local second=M.replayModel(p,clip,"vehicles",blue,411)
assert(M.replayModel(p,{vehicleModels=clip.models},"vehicles",red,411)==first)
assert(first.id~=second.id and first.id~=a.red.model)
assert(M.replayModel(p,clip,"vehicles",red,411)==first)
assert(not M.replayModel(p,clip,"vehicles",red,432))
M.releaseReplay(p)
assert(not p.modelSlots)
replay.cache[largePath]=nil
assert(not M.replayModel(p,clip,"vehicles",red,411))
assert(M.replayModel(p,clip,"vehicles",blue,411))
assert(not replay.DyomMissionAssets.cached(clip.models[blue].txd,"dff"))
assert(replay.downloads==0)
M.releaseReplay(p)
print("Replay restores distinct local vehicle variants from cache with isolated fallback.")

-- A guest-only custom actor is included even if no mission entity refers to it.
-- Test the public catalogue, server validation, run transfer and element tags.
function DyomObjects.decode() return {} end
function getPedClothes() return false end
function addPedClothes() return true end
function DyomLibrary.load() return {demo={name="Race",folder="demo",author="Bob",published=true}} end
files["missions/demo/mission.json"]="mission"
function fromJSON(data) assert(data=="mission"); return mission end
function setElementData(p,key,value) if key=="dyom:missionModel" then p.tag=value end end
function removeElementData(p,key) if key=="dyom:missionModel" then p.tag=nil end end
for _,legacy in ipairs({false,true}) do
    local folder=legacy and "legacy/" or "missions/demo/"
    local key=legacy and DyomCore.RANDOM_KEY or "demo"
    local catalogKey=legacy and "legacy:" or key
    for ext,kind in pairs({dff=16,txd=22}) do
        files[folder.."actors/Guard."..ext]=string.char(kind,0,0,0,1,0,0,0,0,0,0,0,71)
    end
    local owner,partner={name="Owner"},{name="Partner"}
    local h,g=attach(owner,32000),attach(partner,33000)
    local catalog
    h.events["dyom:lobbyCatalog"]=function(id,rows)
        assert(id==catalogKey)
        catalog=rows
    end
    h.triggerServerEvent("dyom:scanLobbySkins",resourceRoot,catalogKey)
    flush()
    assert(#catalog==1 and catalog[1].customModel=="guard")
    h.triggerServerEvent("dyom:invite",resourceRoot,key,partner,false,{[2]={customModel="guard",model=99}})
    flush()
    commands.dyomjoin(partner)
    h.triggerServerEvent("dyom:assignLobbySkin",resourceRoot,2,{customModel="../invalid"})
    flush()
    if legacy then
        local m={legacy=true,start=mission.start,player=mission.player,peds={},vehicles={},pickups={},objectives=mission.objectives}
        DyomCore.startForLobby(owner,m,false)
    else
        h.triggerServerEvent("dyom:startCoop",resourceRoot)
    end
    flush()
    local session=assert(DyomCore.running[owner])
    assert(#session.package.used==2 and session.package.visuals.actors.guard)
    assert(h.downloads==2 and g.downloads==2)
    timers[250]()
    flush()
    assert(not owner.tag and partner.tag[1]==session.dim and partner.tag[2]=="guard" and partner.tag[3]==7)
    assert(session.guestSkins[partner].customModel=="guard" and not session.guestSkins[partner].model)
    source=partner
    events.onPlayerQuit("Timed out")
    assert(not partner.tag)
    local back={name=partner.name}
    attach(back,34000)
    commands.dyomrejoin(back)
    flush()
    assert(back.tag and back.tag[2]=="guard")
end
print("Native and Legacy custom guest skins load on both clients and survive rejoin.")
