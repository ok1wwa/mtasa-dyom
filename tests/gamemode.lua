-- Real 0.9.6 account gate, runtime and dimension allocation; only MTA is simulated.
local events,commands,timers=assert(loadfile("tests/support/coop_server.lua"))("gamemode")
DyomConfig.sharedEditor=false       -- everybody in a private world; tests/codesign_server.lua covers the shared one
local accounts,players={},{}
local reveals={}
function fadeCamera(player,visible,duration)
    assert(visible and duration==0,"timed camera fade changes GTA volume")
    reveals[player]=(reveals[player] or 0)+1
end
local noop=function() end
local function no() return false end
getElementsByType=function() return players end
function getServerName() return "Local" end
function getServerPort() return 22003 end
function getPlayerAccount(p) return p.account end
function getAccountName(a) return a.name end
function getAccount(name) return accounts[name] end
function addAccount(name,pass)
    if accounts[name] then return false end
    accounts[name]={name=name,pass=pass}
    return accounts[name]
end
function logIn(p,a,pass)
    if pass~=a.pass then return false end
    p.account=a
    return true
end
function logOut(p) p.account=nil; return true end
function setElementFrozen(p,b) p.frozen=b end
function setElementCollisionsEnabled(p,b) p.collisions=b end
function setElementAlpha(p,n) p.alpha=n end
function setElementDimension(p,n) p.dim=n end
function triggerClientEvent(p,ev,_,value,info,host,port,rejoin,canRegister)
    if ev=="dyom:screen" then p.canRegister=canRegister; p.screen=value; p.shown=(p.shown or 0)+1 end
    if ev=="dyom:accountResult" then p.error=value end
    if ev=="dyom:invitePrompt" then p.invited=value end
    if ev=="dyom:lobby" then p.lobby,p.members=info,value end
    if ev=="dyom:coopError" then p.problem=value end
    return true
end
function isPedDead(p) return p.dead end
function addPedClothes(p,texture,model,slot)
    if slot==0 then p.top=texture.."/"..model end
    return true
end
function spawnPlayer(p,x,y,z,rot,skin,int,dim)
    p.dim,p.dead=dim,false
    return true
end
-- A new aclrequest is pending (denied) until approved. Existing accounts
-- must work on a stock MTA server without granting registration privileges.
local meta=assert(io.open("meta.xml"))
local manifest=meta:read("*a")
meta:close()
assert(not manifest:find('name="function.logIn"',1,true))
assert(not manifest:find('name="function.logOut"',1,true))
assert(manifest:find('name="function.addAccount"',1,true))
local deny
isGuestAccount,isElementAttached=no,no
function hasObjectPermissionTo(_,right,default) return right~=deny and (right=="function.addAccount" or default) end
setPedAnimation,setElementModel,setElementVelocity=noop,noop,noop
local function emit(p,event,...)
    source,client=resourceRoot,p
    events["dyom:"..event](...)
end
local function join(n)
    local p={name=n}
    players[#players+1]=p
    emit(p,"ready")
    assert(p.screen=="login" and p.frozen and p.alpha==0 and not p.collisions)
    return p
end
function setPedWearingJetpack(p,on) p.jet=on end
function isPedWearingJetpack(p) return p.jet==true end
function setElementPosition(p,x,y,z) p.x,p.y,p.z=x,y,z end
function getElementPosition(p) return p.x or 0,p.y or 0,p.z or 0 end
local car
function createVehicle(model) car={model=model}; return car end
function destroyElement(el) el.removed=true end
dofile("gamemode/tools_server.lua")
local reads={}
function getPedClothes() return false end
function getClothesByTypeIndex(slot,i)
    if slot==0 and i==0 then return "tee","tshirt" end
end
function toJSON(look) reads.saved=look; return "outfit" end
function fromJSON(raw) assert(raw=="outfit"); return reads.saved end
function getAccountData(a,k) return a[k] end
function setAccountData(a,k,v) a[k]=v; return true end
local host=join("Host")
deny="function.addAccount"
local guest=join("Guest")
assert(host.canRegister and guest.canRegister==false)
deny=nil
emit(host,"editor",true)
assert(host.dim==0 and not DyomGame.authorized(host))
emit(host,"tool",0,"jetpack")
assert(not host.jet)
emit(host,"invite",DyomCore.RANDOM_KEY,guest)
assert(not guest.invited)
commands.dyomrejoin(host)
deny="function.addAccount"
emit(host,"account","register","Chris","test-pass")
assert(host.error=="aclRegister" and not accounts.Chris)
deny=nil
DyomConfig.registration=false
emit(host,"account","register","Chris","test-pass")
assert(host.error=="closed" and not accounts.Chris)
DyomConfig.registration=true
emit(host,"account","register","Chris","short")
assert(host.error=="format")
emit(host,"account","register","Chris","test-pass")
assert(host.screen=="menu" and DyomGame.authorized(host))
emit(host,"cj","1,tee,tshirt",0,250)
emit(host,"cj","0,tee,tshirt",0,1050)
assert(not host.account["dyom.cj"])
emit(host,"cj","0,tee,tshirt",100,250)
assert(host.top=="tee/tshirt" and reads.saved.fat==100 and reads.saved.muscle==250)
emit(host,"invite",DyomCore.RANDOM_KEY,guest)
assert(not guest.invited,"a guest with no account was invited")
emit(host,"account","logout")
assert(host.screen=="login" and not DyomGame.authorized(host))
deny="function.logIn"
emit(host,"account","login","Chris","test-pass")
assert(host.error=="aclLogin" and not host.account)
deny="function.addAccount"
timers[30000]()
for i=1,DyomConfig.attempts do emit(host,"account","login","Chris","wrong") end
assert(host.error=="invalid")
emit(host,"account","login","Chris","test-pass")
assert(host.error=="limit" and not host.account)
timers[30000]()
emit(host,"account","login","Chris","test-pass")
assert(host.screen=="menu" and host.account==accounts.Chris)
deny="function.logOut"
emit(host,"account","logout")
assert(host.error=="aclLogout" and host.account)
deny=nil
emit(guest,"account","register","Eddie","test-pass")
emit(host,"editor",true)
assert(host.dim==100 and not host.frozen and host.collisions and host.alpha==255)
assert(host.top=="tee/tshirt" and guest.top=="vest/vest","CJ appearance is account-specific and survives login")
assert(host.x==2488.550 and host.y==-1668.836 and host.z==13.344)
emit(host,"account","logout")
assert(host.account,"logout must not abandon an editor")
local m={start={x=0,y=0,z=0,rot=0,int=0},player={skin=7,health=100,weapon=0,weapons=""},
    vehicles={},peds={},pickups={},objectives={{type="countdown",timeLimit=0,seconds=10}}}
local shown=host.shown
assert(not host.jet)
emit(host,"tool",100,"jetpack")
assert(host.jet)
emit(host,"tool",100,"teleport",123,456,789,0)
assert(host.x==123 and host.y==456)
emit(host,"tool",100,"teleport",0/0,0,1,0)
emit(host,"tool",100,"teleport",77,0,1,256)
emit(host,"tool",101,"teleport",1,1,1,0)
assert(host.x==123)
emit(host,"tool",100,"back")
assert(host.x==DyomConfig.editorSpawn[1])
emit(host,"tool",100,"vehicle",411)
assert(car.dim==100 and car.model==411)
fileExists,getPedClothes=no,no
local draft={name="Tools",player=m.player,start=m.start,peds={},vehicles={},pickups={},
    objectives={{type="countdown",seconds=10},{type="countdown",seconds=10}}}
assert(DyomCore.clean(draft).snowMode=="default")
assert(DyomCore.clean(draft).showMissionTime==false)
draft.showMissionTime="false"
assert(DyomCore.clean(draft).showMissionTime==false)
draft.showMissionTime=true
assert(DyomCore.clean(draft).showMissionTime==true)
assert(DyomCore.clean(draft).player.clothes=="0,vest,vest;2,jeansdenim,jeans;3,sneakerbincblk,sneaker")
assert(DyomCore.clean(draft,true).player.clothes=="")
draft.player.clothes="0,vestblack,vest"
assert(DyomCore.clean(draft).player.clothes=="0,vestblack,vest")
draft.player.clothes=nil
draft.snowMode="invalid"
assert(DyomCore.clean(draft).snowMode=="default")
draft.snowMode="disabled"
assert(DyomCore.clean(draft).snowMode=="disabled")
draft.snowMode="enabled"
emit(host,"test",draft)
assert(DyomCore.running[host] and DyomCore.running[host].draftTest)
assert(DyomCore.running[host].snowMode)
assert(DyomCore.running[host].m.showMissionTime)
assert(not host.jet and car.removed)
timers[1200]()
local first=DyomCore.running[host]
assert(first.idx==1)
emit(host,"tool",101,"skip",2)
assert(first.idx==1)
emit(host,"tool",101,"skip",1)
assert(first.idx==2)
emit(host,"tool",101,"restart",2)
assert(DyomCore.running[host]~=first)
timers[1200]()
assert(DyomCore.running[host].idx==2 and DyomCore.running[host].draftTest)
emit(host,"tool",100,"jetpack")
assert(not host.jet)
emit(host,"tool",host.dim,"jetpack")
assert(host.jet)
emit(host,"stop")
assert(host.jet and host.dim==100)
emit(host,"tool",100,"jetpack")
assert(not host.jet)
DyomCore.start(host,m,false)
assert(host.dim==101)
emit(host,"tool",101,"jetpack")
assert(not host.jet,"a saved run from the editor must not grant tools")
emit(guest,"editor",true)
assert(guest.dim==102,"editor dimension was reused during a test")
emit(host,"ready")
assert(host.dim==101,"repeated ready must not interrupt a session")
DyomCore.start(host,m,false)
assert(host.shown==shown,"retry showed menu")
emit(host,"stop")
assert(host.dim==100 and not host.frozen and host.shown==shown)
-- Success returns to the editor while the 9.4 s jingle is still playing.
DyomCore.start(host,m,false)
timers[1200]()
local before=reveals[host]
DyomCore.advance(host)
assert(DyomCore.running[host].done and reveals[host]==before)
timers[6000]()
assert(not DyomCore.running[host] and host.dim==100 and reveals[host]==before+1)
-- Editor vehicles should block launch only, not invitations or acceptance.
host.car,guest.car={},{}
emit(host,"invite",DyomCore.RANDOM_KEY,guest)
assert(guest.invited and host.members[1].player==guest)
emit(guest,"answerInvite",guest.invited,true)
assert(host.members[1].joined and guest.lobby.host==host)
emit(host,"startCoop")
assert(host.problem=="busy")
emit(host,"leaveLobby")
host.car,guest.car=nil,nil
emit(host,"editor",false)
assert(host.screen=="menu" and host.dim==0 and host.frozen)
emit(guest,"editor",false)
emit(host,"invite",DyomCore.RANDOM_KEY,guest)
assert(guest.invited and host.lobby.host==host and host.members[1].player==guest)
emit(host,"startCoop")
assert(host.problem=="wait")
emit(guest,"answerInvite",guest.invited,true)
assert(guest.lobby.host==host and guest.members[1].number==2 and host.members[1].joined)
emit(host,"randomGuestSkins",true)
assert(guest.lobby.randomSkins)
emit(host,"snowMode","true")
assert(not guest.lobby.snowMode)
emit(host,"snowMode",true)
assert(host.lobby.snowMode and guest.lobby.snowMode)
emit(guest,"snowMode",false)
assert(guest.lobby.snowMode and host.lobby.snowMode)
emit(guest,"leaveLobby")
assert(not guest.lobby and not host.lobby)
emit(host,"invite",DyomCore.RANDOM_KEY,guest)
commands.dyomjoin(guest)
emit(host,"leaveLobby")
assert(not guest.lobby and not host.lobby)
emit(host,"invite",DyomCore.RANDOM_KEY,guest)
commands.dyomjoin(guest)
m.objectives={{type="keyInput",inputMode="Press key",inputKey="e",timeLimit=0},
    {type="keyInput",inputMode="Type letters",inputLetters="GROVE",showLetters=true,timeLimit=0},
    {type="countdown",timeLimit=0,seconds=10}}
DyomCore.startForLobby(host,m,false)
timers[1200]()
local coop=DyomCore.running[host]
assert(not coop.snowMode and m.snowMode==nil,"a native mission must ignore the Legacy checkbox even in a random lobby")
local ticket=coop.lastObjective.input.ticket
emit(guest,"keyInputDone",ticket,"a")
assert(coop.idx==1)
coop.downed[guest]=true
emit(guest,"keyInputDone",ticket,"e")
assert(coop.idx==1)
coop.downed[guest]=nil
emit(guest,"keyInputDone",ticket,"e")
assert(coop.idx==2)
emit(host,"keyInputDone",ticket,"GROVE")
assert(coop.idx==2)
emit(host,"keyInputDone",coop.lastObjective.input.ticket,"GROVE")
assert(coop.idx==3)
assert(host.dim==100 and host.dim==guest.dim and guest.alpha==255)
emit(host,"tool",100,"jetpack")
emit(guest,"tool",100,"jetpack")
assert(not host.jet and not guest.jet)
emit(guest,"stop")
assert(guest.dim==0 and guest.frozen and host.dim==100)
emit(host,"stop")
assert(host.dim==0 and host.frozen and host.alpha==0)
print("Local accounts, throttling, editor isolation, retry, co-op and return paths passed.")
