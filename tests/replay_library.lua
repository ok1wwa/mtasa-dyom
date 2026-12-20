-- Simulate MTA file and codec boundaries, including a fresh resource state.
local files,encoded={},{}
function fileCreate(path) return {path=path,pos=0} end
function fileOpen(path) if files[path] then return fileCreate(path) end end
function fileExists(path) return files[path]~=nil end
function fileClose() end
function fileFlush() return true end
function fileSetPos(file,pos) file.pos=pos end
function fileGetSize(file) return #files[file.path] end
function fileRead(file,size)
    local data=files[file.path]:sub(file.pos+1,file.pos+size)
    file.pos=file.pos+#data
    return data
end
function fileWrite(file,...)
    local data=table.concat({...})
    local prior=files[file.path] or ""
    files[file.path]=prior:sub(1,file.pos)..data..prior:sub(file.pos+#data+1)
    file.pos=file.pos+#data
    return #data
end
function fileDelete(path) files[path]=nil; return true end
function getRealTime() return {timestamp=1234567} end
function hash(_,data) return ("%064x"):format(#data) end
function encodeString(_,data) return (data:gsub(".",function(c) return ("%02x"):format(c:byte()) end)) end
function decodeString(_,data) return (data:gsub("..",function(c) return string.char(tonumber(c,16)) end)) end
function toJSON(data)
    local key=tostring(#encoded+1)
    encoded[#encoded+1]=data
    return key
end
function fromJSON(data) return encoded[tonumber(data)] end

dofile("client/replay/data.lua")
dofile("client/replay/library.lua")
local clip=DyomReplay.newClip()
clip.duration,clip.count=300,2
clip.tracks[1]={kind="player",localPlayer=true,{t=0,pose=string.char(0,255),offsets=string.char(128),look={[0]={"shirt","torso"}}}}
clip.vehicleModels={["vehicles:411:411_blue"]={id="411_blue",txd="blueTXD",dff="blueDFF"}}
clip.tracks[2]={kind="vehicle",{t=0,variant="vehicles:411:411_blue",[2]=0.5,[5]=0}}
assert(DyomReplay.saveClip(clip)==1)
clip.missionName="Śródmieście #2"
clip.models={hero={id="hero",dff="heroDFF"},rifle={id="30_ak",txd="rifleTXD"}}
clip.models["vehicles:411:411_blue"]=clip.vehicleModels["vehicles:411:411_blue"]
clip.vehicleModels=nil
clip.tracks[1][1].variant,clip.tracks[1][1].weaponVariant="hero","rifle"
assert(DyomReplay.saveClip(clip)==2)
assert(encoded[1].tracks[1].frames[1].pose=="00ff")
assert(encoded[1].tracks[2].frames[1]["2"]==0.5)
dofile("client/replay/data.lua")
dofile("client/replay/library.lua")
local R=DyomReplay
local list=R.savedClips()
assert(#list==2 and list[1].slot==2 and list[2].duration==300)
assert(not list[2].missionName and list[1].missionName==clip.missionName)
local second=R.loadClip(2)
assert(second.missionName==clip.missionName)
assert(second.models[second.tracks[1][1].variant].dff=="heroDFF")
assert(second.models[second.tracks[1][1].weaponVariant].txd=="rifleTXD")
local restored=assert(R.loadClip(1))
assert(restored.vehicleModels[restored.tracks[2][1].variant].dff=="blueDFF")
assert(restored.tracks[1].localPlayer and restored.tracks[1][1].pose==clip.tracks[1][1].pose)
assert(restored.tracks[1][1].look[0][1]=="shirt" and restored.tracks[2][1][2]==0.5)
files["@dyom-replay-02.dyr"]=files["@dyom-replay-02.dyr"].."broken"
assert(not R.loadClip(2) and R.loadClip(1))
assert(R.deleteClip(2) and #R.savedClips()==1)
print("Replay library preserves earlier attempts, binary poses and numeric keys across reload.")

function setTimer(fn) fn() end
local damaged="@dyom-replay-03.dyr"
local recycled="@dyom-replay-04.dyr"
files[damaged]=string.rep(" ",128).."partial"
files[recycled]=files["@dyom-replay-01.dyr"].."broken"
files["@dyom-replay-05.dyr"]="DYR2 future"
local count
R.scanClips(false,function(n) count=n end)
assert(count==2 and #R.savedClips()==4)
files[recycled]=files["@dyom-replay-01.dyr"]
R.scanClips(true,function(n) count=n end)
assert(count==1 and not files[damaged] and R.loadClip(1) and R.loadClip(4))
assert(files["@dyom-replay-05.dyr"]=="DYR2 future")
