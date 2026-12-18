-- Exercise both download paths, retries and terminal states without the live website.
local events,_,timers=dofile("tests/support/coop_server.lua")
localPlayer,source={name="Host"},resourceRoot
client=localPlayer
local serverDownload,files,allowed=true,{},true
local pending,permission,upload
function pathListDir() return files end
function hasObjectPermissionTo() return serverDownload end
function outputServerLog() end
function isBrowserDomainBlocked() return not allowed end
function requestBrowserDomains(_,_,callback) permission=callback end
function fetchRemote(url,options,callback)
    if options.queueName~="dyomRandomList" then pending=callback end
    return true
end
function encodeString(_,bytes) return bytes end
function decodeString(_,bytes) return bytes end
function triggerLatentServerEvent(name,_,_,_,id,data)
    upload=function() events[name](id,data) end
    return true
end
function triggerServerEvent(name,_,...)
    events[name](...)
    return true
end
function triggerClientEvent(target,name,_,...)
    if name=="dyom:legacyRandomStatus" then
        assert(#target==1 and target[1]==client)
    else
        assert(target==client)
    end
    events[name](...)
    return true
end
DyomMenuUI={tr=function(en) return en end}
function DyomLegacy.inUse() return false end
function DyomLegacy.convert() return {name="Test"},nil,{skipped={}} end
function DyomLegacy.remember() end
function DyomLegacy.load() return {name="Local"} end
function DyomPackages.write() return true end
function DyomCore.startForLobby(p,m)
    DyomCore.running[p]=m
    events["dyom:started"]()
end
dofile("server/server_data.lua")
dofile("server/server_legacy_random.lua")
dofile("client/legacy_random.lua")
local R=DyomRandom
local bytes=string.rep("x",100)
local ok={success=true}
client.car={}
R.request()
assert(not R.loading and R.message:find("vehicle"))
client.car=nil
R.request()
assert(R.loading and R.message:find("1/10"))
pending("<html>",ok)
assert(R.message:find("2/10"))
pending(bytes,ok)
assert(not R.loading and not R.message and DyomCore.running[client].name=="Test")
DyomCore.running[client]=nil

-- No server ACL. An ignored browser prompt expires and an old callback cannot
-- affect the next attempt.
serverDownload,allowed=false,false
R.request()
assert(R.loading and R.message:find("Allow"))
local oldPrompt=permission
timers[120000]()
assert(not R.loading and R.message:find("timed out"))
R.request()
oldPrompt(false)
assert(R.loading and R.message:find("Allow"))
permission(false)
assert(not R.loading and R.message:find("No playable"))
local oldTimeout=timers[120000]
allowed=true
R.request()
oldTimeout()
assert(R.loading and R.message:find("1/10"))
pending(bytes,ok)
assert(R.loading and R.message:find("Sending"))
upload()
assert(not R.loading and not R.message and DyomCore.running[client].name=="Test")
DyomCore.running[client]=nil

files={"local.dat"}
R.request()
pending(nil,{success=false,statusCode=0})
assert(not R.loading and not R.message and DyomCore.running[client].name=="Local")
print("Random Legacy progress, retries, timeout, client upload and local fallback passed.")
