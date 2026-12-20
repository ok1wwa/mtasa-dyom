local events=assert(loadfile("tests/support/coop_server.lua"))()
dofile("server/server_data.lua")
dofile("server/server_legacy.lua")
local path="legacy/Example.DaT"
local files={[path]=true,[path..".deleted"]=true}
local result,rows,admin,lobby,groupMember,manage
client,source={name="Manager"},resourceRoot
function DyomCore.canManageLibrary() return admin end
function getPlayerAccount() return "Manager" end
function isGuestAccount() return false end
function getAccountName(a) return a end
function aclGroupList() return {"Everyone","Operators"} end
function isObjectInACLGroup(user,group)
    return user=="user.Manager" and (group=="Everyone" or groupMember)
end
function aclGroupListACL(group) return group=="Operators" and {"Moderator","Admin"} or {"Default"} end
function aclGetName(acl) return acl end
function DyomCore.legacyLobbyOpen(key) return lobby==key end
function pathListDir() return files[path] and {"Example.DaT","Example.DaT.deleted"} or {} end
function fileExists(p) return files[p] end
pathIsFile=fileExists
function fileRename(old,new)
    assert(old==path and new==path..".1.deleted")
    files[old],files[new]=nil,true
    return true
end
function outputServerLog() end
function DyomLegacy.load() return {name="Example",objectives={}},nil,{author="Me",skipped={},digest="abc"} end
function triggerClientEvent(_,event,_,value,allowed)
    if event=="dyom:legacyList" then rows,manage=value,allowed else result=value end
end
local delete=events["dyom:legacyDelete"]
events["dyom:legacyRequest"]()
assert(not rows[1].filename)
delete("Example.DaT","abc")
assert(result=="denied")
groupMember=true
events["dyom:legacyRequest"]()
assert(manage==true and rows[1].filename=="Example.DaT")
groupMember=false
delete("Example.DaT","abc")
assert(result=="denied" and files[path])
admin=true
events["dyom:legacyRequest"]()
assert(rows[1].filename=="Example.DaT")
delete("../Example.DaT","abc")
assert(result=="changed")
delete("Example.DaT","stale")
assert(result=="changed")
lobby="Example"
delete("Example.DaT","abc")
assert(result=="busy")
lobby=nil
DyomCore.running[1]={m={legacyKey="Example"}}
delete("Example.DaT","abc")
assert(result=="busy" and files[path])
DyomCore.running[1]=nil
delete("Example.DaT","abc")
assert(result=="deleted" and #rows==0 and not files[path] and files[path..".1.deleted"])
print("Legacy removal permissions, selection, usage and archival passed.")
