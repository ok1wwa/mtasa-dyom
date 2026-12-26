local ev,cmd,tm=dofile("tests/support/coop_server.lua")
dofile("vehicles/vehicle_colors.lua")
dofile("vehicles/vehicle_customization.lua")
dofile("modules/carrec.lua")
dofile("modules/race_course.lua")
dofile("server/server_carrec.lua")
function getVehicleType() return "Automobile" end
function getPlayerAccount() return "Jan" end
function isGuestAccount() return false end
function getAccountName(a) return a end
function aclGetGroup() return false end
function pathListDir() return {} end
function pathIsDirectory() return false end
function pathIsFile() return false end
function xmlLoadFile() return false end
local message
function outputServerLog() end
function outputChatBox(x) message=x end
local files,values={},{}
function fileCreate(p) files[p]=""; return p end
function fileExists(p) return files[p]~=nil end
function fileOpen(p) return p end
function fileGetSize(p) return #files[p] end
function fileRead(p) return files[p] end
function fileWrite(p,data) files[p]=data; return #data end
function fileDelete(p) files[p]=nil; return true end
function fileRename(p,q) files[q],files[p]=files[p],nil; return true end
function fileClose() end
local function encode(t)
    if type(t)=="string" then return string.format("%q",t) end
    if type(t)~="table" then return tostring(t) end
    local out={}
    if #t>0 then
        for i,k in ipairs(t) do out[i]=encode(k) end
        return "["..table.concat(out,",").."]"
    end
    for k,v in pairs(t) do out[#out+1]=encode(tostring(k))..":"..encode(v) end
    return "{"..table.concat(out,",").."}"
end
function toJSON(t) local raw=encode(t);values[raw]=t; return raw end
function fromJSON(s) return values[s] end
local key
function triggerClientEvent(_,e,_,k) if e=="dyom:missionPackageSaved" then key=k end end
source,client=resourceRoot,{name="Jan"}
local m={name="Routes",start={x=0,y=0,z=0,int=0,rot=0},player={skin=7},peds={},vehicles={{model=411}},pickups={},objectives={}}
m.objectives[1]={type="countdown",seconds=3}
ev["dyom:save"](m,10)
assert(key,message)
local path=DyomPackages.root(key).."mission.json"
local previous=assert(files[path])
local n=22
for j=1,n do
    local frames={}
    for i=1,850 do frames[i]={(i-1)*100,1000+i,1200+j,15,0,0,90,0.2,0,0,0,0} end
    local rec=assert(DyomCarrec.encode(frames))
    m.objectives[j]={type="vehicleRoute",routeAction="drive",target=1,routeRec=rec,drivePath=DyomCarrec.summaryWaypoints(rec),waitForRoute=true}
end
local clean,why=DyomCore.clean(m)
assert(clean,why)
local size=0
for _,o in ipairs(clean.objectives) do size=size+#o.routeRec end
assert(size>1024*1024)
key,message=nil,nil
ev["dyom:save"](m,11)
assert(not key and message:find("too large"),message)
assert(files[path]==previous and not files[path..".bak"])
message=nil
m.name="Copy"
ev["dyom:copyMissionPackage"](m,12)
assert(not key and message:find("too large"),message)
assert(not files[DyomPackages.root("Jan_Copy").."mission.json"])
print("Oversized recordings cannot replace or copy a valid package.")
