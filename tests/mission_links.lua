-- Lua 5.1: mission files from links and the mission's own animations. Links are checked, files land in the right
-- folders, missing files and linked pictures are fetched before a mission starts, .ifp files are listed and played.
root,resourceRoot={},{}
local files,handlers,sent={}, {}, {}
function addEvent() end
function addEventHandler() end
DyomGame={on=function(name,_,fn) handlers[name]=fn end}
function hash(_,s) local n=0; for i=1,#s do n=(n*31+s:byte(i))%4294967296 end return ("%064x"):format(n) end
function isElement(e) return type(e)=="table" end
function getTickCount() return 0 end
function setTimer() end
local chat={}
function outputChatBox(text) chat[#chat+1]=text end
function outputServerLog() end
function triggerClientEvent(to,name,_,...) sent[#sent+1]={to,name,...} end
function getResourceName() return "dyom" end
function getThisResource() return {} end
local allowed=true
function hasObjectPermissionTo() return allowed end
function getValidPedModels() return {0,7} end
function getVehicleNameFromModel(id) return "Car"..id end
function getWeaponNameFromID(id) return "Weapon"..id end
function encodeString(_,s) return s end
function toJSON() return "" end
-- a file system in memory
function fileExists(p) return files[p]~=nil end
function fileOpen(p) return files[p] and {p=p} end
function fileCreate(p) files[p]=""; return {p=p} end
function fileGetSize(f) return #files[f.p] end
function fileRead(f) return files[f.p] end
function fileWrite(f,data) files[f.p]=data; return #data end
function fileClose() end
function fileDelete(p) files[p]=nil; return true end
function fileRename(a,b) files[b],files[a]=files[a],nil; return true end
function pathIsFile(p) return files[p]~=nil end
function pathIsDirectory(p) for name in pairs(files) do if name:sub(1,#p+1)==p.."/" then return true end end return false end
function pathListDir(p)
    local list={}
    for name in pairs(files) do
        local rest=name:sub(1,#p+1)==p.."/" and name:sub(#p+2)
        if rest and not rest:find("/") then list[#list+1]=rest end
    end
    return list
end
function xmlLoadFile() end
DyomSkinNames={}
DyomCore={running={}}
DyomObjects={decode=function() return {} end}
dofile("modules/options.lua")
dofile("modules/ifp.lua")
dofile("server/server_mission_packages.lua")
dofile("server/server_pictures.lua")
dofile("server/server_mission_links.lua")
local L,P=DyomLinks,DyomPackages

-- which links and names are taken
assert(L.address("https://drive.google.com/file/d/AbC_-1/view?usp=sharing")=="https://drive.google.com/uc?export=download&id=AbC_-1")
assert(L.address(" https://www.dropbox.com/s/x/a.dff?dl=0 "))
for _,bad in ipairs({"https://drive.google.com/drive/folders/XYZ","http://127.0.0.1/secret","https://example.org/a.dff","audio:x.mp3",""}) do
    assert(not L.address(bad),bad)
end
assert(L.folder("a.DFF","vehicles")=="vehicles" and not L.folder("a.dff") and L.folder("walk.ifp","actors")=="animations"
    and L.folder("a.png")=="images" and L.folder("a.ogg")=="audio" and not L.folder("a.exe","actors"))
local link="https://drive.google.com/uc?export=download&id="
assert(#L.clean({{url=link.."1",dir="actors",name="cop.dff"},{url=link.."2",dir="actors",name="Cop.dff"}})==1,"one link per file")
assert(not L.clean({{url=link.."1",dir="actors",name="../../meta.xml"}}))
assert(not L.clean({{url=link.."1",dir="audio",name="cop.dff"}}))
assert(#L.clean(nil)==0)

-- animation libraries
local function int(n) return string.char(n%256,math.floor(n/256)%256,math.floor(n/65536)%256,0) end
local function pad(s,n) return s..("\0"):rep(n-#s) end
local function anp3(names)
    local out={}
    for _,name in ipairs(names) do
        out[#out+1]=pad(name,24)..int(1)..int(20)..int(1)..pad("Normal",24)..int(3)..int(2)..int(0)..("\1"):rep(20)
    end
    local body=pad("custom",24)..int(#names)..table.concat(out)
    return "ANP3"..int(#body)..body
end
local function anpk(names)
    local out={}
    for _,name in ipairs(names) do
        local text=name.."\0"
        local size=math.ceil(#text/4)*4
        out[#out+1]="NAME"..int(#text)..pad(text,size).."DGAN"..int(8)..("\1"):rep(8)
    end
    local info=int(#names)..pad("dance",8)
    local body="INFO"..int(#info)..info..table.concat(out)
    return "ANPK"..int(#body)..body
end
local dance=anp3({"Spin","Moonwalk"})
assert(table.concat(DyomIfpFile.clips(dance),",")=="Spin,Moonwalk")
assert(table.concat(DyomIfpFile.clips(anpk({"Wave","Bow_low"})),",")=="Wave,Bow_low")
assert(not DyomIfpFile.clips(dance:sub(1,-10)),"a truncated file")
assert(not DyomIfpFile.clips("ANP3"..("\255"):rep(80)))

-- the web
local web,requests={},0
function fetchRemote(url,_,fn)
    requests=requests+1
    local reply=web[url] or {status=404}
    fn(reply.data or "",{success=reply.data~=nil,statusCode=reply.status or 200,headers=reply.name and
        {["Content-Disposition"]='attachment; filename="'..reply.name..'"; filename*=UTF-8\'\''..reply.name} or {}})
    return true
end
local dff="\16\0\0\0\1\0\0\0\0\0\0\0a"
local txd="\22\0\0\0\1\0\0\0\0\0\0\0a"
local png="\137PNG\r\n\26\n\0\0\0\13IHDR..."
web[link.."skin"]={data=dff,name="cop.dff"}
web[link.."skintex"]={data=txd,name="cop.txd"}
web[link.."dance"]={data=dance,name="dance.ifp"}
web[link.."noname"]={data=png}
web[link.."private"]={data="<!DOCTYPE html><html>Sign in</html>"}
web[link.."fake"]={data="not a model",name="fake.dff"}

-- added in the editor
local p={}
DyomCore.editingFolder=function(who,key) if who==p and key=="mine" then return "Heist" end return nil,"No." end
source,client=resourceRoot,p
handlers["dyom:addMissionLinks"]("mine","actors",{"https://drive.google.com/file/d/skin/view",link.."skintex",link.."dance",
    link.."noname",link.."noname | card.png",link.."private",link.."fake","https://drive.google.com/drive/folders/1"})
local reply=sent[#sent]
assert(reply[2]=="dyom:missionLinks" and #reply[4]==4 and #reply[5]==4,#reply[4].." "..#reply[5])
assert(files["missions/Heist/actors/cop.dff"]==dff and files["missions/Heist/actors/cop.txd"]==txd
    and files["missions/Heist/animations/dance.ifp"]==dance and files["missions/Heist/images/card.png"]==png)
assert(not files["missions/Heist/actors/fake.dff"])
allowed=false
handlers["dyom:addMissionLinks"]("mine","actors",{link.."skin"})
assert(sent[#sent][5][1]:find("aclrequest"),"tells the owner what to allow")
allowed=true
handlers["dyom:addMissionLinks"]("other","actors",{link.."skin"})
assert(#sent[#sent][4]==0,"only one's own mission")
local rows=P.visuals("Heist",false)
assert(rows.animations[1].id=="dance" and rows.animations[1].clips[2]=="Moonwalk" and #rows.actors==1)

-- up to 2 MB: a bigger file is refused, and stopped on the way when the website tells its size
web[link.."big"]={data=dff..("x"):rep(L.MAX_BYTES),name="big.dff"}
handlers["dyom:addMissionLinks"]("mine","actors",{link.."big"})
assert(#sent[#sent][4]==0 and sent[#sent][5][1]:find("2 MB") and not files["missions/Heist/actors/big.dff"])
do
    local plain,oldTimer,clock=fetchRemote,setTimer,0
    local tick,aborted,info
    fetchRemote=function() return {} end
    setTimer=function(fn) tick=fn; return {} end
    isTimer=function() return true end
    killTimer=function() tick=nil end
    getRemoteRequestInfo=function() return info end
    abortRemoteRequest=function() aborted=true end
    getTickCount=function() return clock end
    local function ask() aborted,info=nil,nil; handlers["dyom:addMissionLinks"]("mine","actors",{link.."slow"}) end
    ask(); tick(); assert(not aborted)
    local n=#sent
    handlers["dyom:addMissionLinks"]("mine","actors",{link.."slow"})
    assert(#sent==n+1 and sent[#sent][5][1]:find("still downloading"),"never without an answer")
    info={bytesReceived=1000,bytesTotal=L.MAX_BYTES+1}; tick()
    assert(aborted and not tick and sent[#sent][5][1]:find("2 MB"))
    ask(); clock=clock+L.FILE_TIMEOUT+1; tick()
    assert(aborted and sent[#sent][5][1]:find("too long"))
    fetchRemote,setTimer,getTickCount=plain,oldTimer,function() return 0 end
end
-- animations: recognised by what is in them, whatever the name or the choice in the list
web[link.."beach"]={data=dance}
web[link.."beach2"]={data=dance,name="moves.txt"}
handlers["dyom:addMissionLinks"]("mine","animations",{link.."beach | beach",link.."beach2"})
assert(#sent[#sent][5]==0 and files["missions/Heist/animations/beach.ifp"]==dance and files["missions/Heist/animations/moves.ifp"]==dance)
-- some tools write a wrong size for an animation's frames
local wrong=dance:sub(1,64)..int(9999)..dance:sub(69)
assert(#wrong==#dance and table.concat(DyomIfpFile.clips(wrong),",")=="Spin,Moonwalk")
do
    local add=addEventHandler
    dofile("client/mission_links.lua")
    local lines=DyomMissionLinks.lines("https://a/b\n | beach.ifp\n\nhttps://c\n")
    assert(#lines==2 and lines[1]=="https://a/b  | beach.ifp" and lines[2]=="https://c","a name on a line of its own")
end

-- a mission that came without its files, with a linked picture
for path in pairs(files) do if path:find("^missions/Heist/") then files[path]=nil end end
files["missions/Heist/mission.json"]="{}"
local picture="https://example.org/photo.png"
web[picture]={data=png}
local m={packageFolder="Heist",links=L.clean(reply[4]),player={customModel="cop",actions={{kind="animation",block="ifp:dance",anim="Spin"}}},
    peds={},objectives={{type="picture",image=picture},{type="picture",image="https://example.org/gone.png"}}}
local s={m=m,player=p,package=P.prepare(m)}
DyomCore.running[p]=s
DyomCore.audience=function() return p end
DyomCore.after=function() end
DyomCore.eachParticipant=function(_,fn) fn(p) end
local launched=0
L.prepare(s,function() launched=launched+1 end)
assert(launched==1 and not s.pendingAssets)
assert(files["missions/Heist/animations/dance.ifp"] and s.package.visuals.animations.dance and s.package.visuals.actors.cop)
assert(#s.package.issues==0,s.package.issues[1])
local token=s.package.pictures[picture]
local kinds={}
for _,entry in ipairs(s.package.used) do kinds[entry.dir or "audio"]=(kinds[entry.dir or "audio"] or 0)+1 end
assert(token and kinds.images==1 and kinds.actors==2 and kinds.animations==1,"all of it goes out before the start")
DyomPictures.show(p,picture,{},s.package)
assert(sent[#sent][2]=="dyom:picture" and sent[#sent][3]==token and sent[#sent][4]=="local","already there when it is shown")
local before=requests
L.prepare(s,function() launched=launched+1 end)
assert(launched==2 and requests==before,"a retry downloads nothing")
s.package=P.prepare(m)
m.objectives={}
L.prepare(s,function() launched=launched+1 end)
assert(launched==3 and requests==before,"files that are here are not fetched again")
print("Drive links land in the mission's folders; missing files and linked pictures come before the start.")

-- playing them: the block is known under another name in MTA
do
    handlers={}
    function addEventHandler(name,_,fn) handlers[name]=fn end
    local native={}
    function setPedAnimation(ped,block,clip) native[ped]=block and {block,clip} or nil; return true end
    function getPedAnimation(ped) if native[ped] then return "ped","gateway" end return false end
    local loaded={}
    function engineLoadIFP(path,name) loaded[name]=path; return {} end
    DyomMissionAssets={fetch=function(t,fn) fn("cache/"..t) end,cached=function(t) return "cache/"..t end}
    DyomAnimations={PED={"WALK_civi"}}
    dofile("client/ifp.lua")
    local ped={}
    assert(not setPedAnimation(ped,"ifp:dance","Spin"),"not without its file")
    DyomIfp.catalog({{id="dance",name="dance",token="asset:ifp:"..("a"):rep(64),clips={"Spin"}}})
    assert(DyomAnimations["ifp:dance"][1]=="Spin" and DyomAnimations.PED)
    assert(setPedAnimation(ped,"ifp:dance","Spin",-1,true) and native[ped][1]:find("^dyom%.") and loaded[native[ped][1]])
    local block,clip=getPedAnimation(ped)
    assert(block=="ifp:dance" and clip=="Spin")
    setPedAnimation(ped,"PED","WALK_civi")
    assert(getPedAnimation(ped)=="ped")
    setPedAnimation(ped,"ifp:dance","Spin"); native[ped]=nil
    assert(not getPedAnimation(ped),"it ended")
    -- a mission's own file with the same name comes first while it runs
    DyomIfp.startRun({dance={name="dance",token="asset:ifp:"..("b"):rep(64)}})
    assert(DyomIfp.block("ifp:dance"):find("bbb"))
    handlers["dyom:ended"]()
    assert(DyomIfp.block("ifp:dance"):find("aaa"))
    DyomIfp.catalog({})
    assert(not DyomAnimations["ifp:dance"] and DyomAnimations.PED)
end
print("Custom animation blocks join the lists and play.")
