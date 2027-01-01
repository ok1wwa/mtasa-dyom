-- Old index rows have no file or folder field. Only actual saves should be listed.
local events=assert(loadfile("tests/support/coop_server.lua"))()
source,client=resourceRoot,{name="Player"}
local files={["index.json"]="old",["missions/actual.json"]=true,
    ["missions/__dyom_v2_saved.json.bak"]=true,["missions/package/mission.json"]=true}
function fileExists(path) return files[path]~=nil end
function fileOpen(path) return path end
function fileGetSize(path) return #files[path] end
function fileRead(path) return files[path] end
function fileClose() end
function pathListDir() return {} end
function fromJSON(data)
    assert(data=="old" or data=="current")
    return {ghost={name="Deleted",author="A",published=true},actual={name="Actual",author="B"},
        saved={name="Saved",author="C",published=true},package={name="Package",author="D",folder="package",managed=true,published=true}}
end
function aclGetGroup() return false end
function getPlayerAccount() return "B" end
function isGuestAccount() return false end
function getAccountName(account) return account end
local received
function triggerClientEvent(_,event,_,rows)
    if event~="dyom:lobby" then received=rows end
end
events["dyom:requestList"]("home")
assert(#received==3 and received[1].key=="actual" and received[2].key=="package" and received[3].key=="saved")
assert(received[1].canDelete and not received[2].canDelete and not received[3].canDelete)
received=nil
events["dyom:requestList"]()
assert(received and #received==3,"the home request must not suppress the editor list")
files["mission_library_v2.json"]="current"
files["mission_library_v2.json.recovery"]="current"
events["dyom:requestList"]("coop")
assert(#received==3)
files["missions/ghost.json"]=true
function getTickCount() return 1000 end
events["dyom:requestList"]()
assert(#received==4 and received[2].key=="ghost")
print("Mission lists hide orphaned index rows and retain backups and restored saves.")
