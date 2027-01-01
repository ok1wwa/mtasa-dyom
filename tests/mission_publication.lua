-- Exercise the real listing, load, lobby, finish and library event handlers together.
local events,_,timers,clock=dofile("tests/support/mission_sim.lua")
local L=DyomLibrary
function DyomObjects.decode() return {} end
function DyomPackages.prepareVisuals() end
local owner,guest={name="Writer"},{name="Reader"}
assert(not L.public({author="Writer",managed=true}),"a pre-publication save stays private")
assert(L.public({author="External",file="unowned.json"}),"an authorless server import remains playable")
local function mission()
    return {name="Night",author="Writer",description="The docks",start={},player={skin=7},
        objectives={{type="countdown",seconds=5}}}
end
local index={night=L.saved(mission(),"Night")}
function L.load() return index end
function L.save(updated) index=updated; return true end
function getPlayerAccount(p) return p.name end
function getAccountName(a) return a end
function isGuestAccount() return false end
function aclGetGroup() return false end
function pathIsDirectory() return false end
function pathIsFile() return false end
function pathListDir() return {} end
function fileExists(path) return path=="missions/Night/mission.json" end
function fileOpen(path) return path end
function fileGetSize() return 2 end
function fileRead() return "{}" end
function fileClose() end
function fromJSON() return mission() end
function getElementsByType(t) if t=="player" then return {owner,guest} end return {} end
function triggerClientEvent(p,ev,_,a,b)
    if ev=="dyom:homeList" or ev=="dyom:coopList" or ev=="dyom:list" then p.rows=a
    elseif ev=="dyom:missionDetails" then p.details=b
    elseif ev=="dyom:libraryResult" then p.status=b
    elseif ev=="dyom:invitePrompt" then p.invite=a
    elseif ev=="dyom:reviewPrompt" then
        assert(a=="night" and b=="Night")
        p.prompts=(p.prompts or 0)+1
    end
end
local function emit(p,event,...)
    source,client=resourceRoot,p
    p.status,p.rows,p.details=nil,nil,nil
    clock.now=clock.now+1000
    events["dyom:"..event](...)
end
for _,kind in ipairs({"home","coop",true}) do
    emit(owner,"requestList",kind)
    assert(#owner.rows==1 and owner.rows[1].key=="night")
    emit(guest,"requestList",kind)
    assert(#guest.rows==0)
end
emit(owner,"invite","night",guest)
assert(not guest.invite and not DyomCore.lobby(owner))
emit(guest,"playSaved","night")
assert(not DyomCore.running[guest])
assert(not DyomCore.openMission(guest,"night"))
emit(guest,"missionDetails","night")
assert(guest.status=="unavailable" and not guest.details)
emit(guest,"publish","night",true,{})
assert(guest.status=="unavailable")
for _,tags in ipairs({{"other"},{"crime","crime"},{"crime","sci-fi","drama","horror"},{[2]="war"}}) do
    emit(owner,"publish","night",true,tags)
    assert(owner.status=="invalid" and not index.night.published)
end
emit(owner,"publish","night",true,{"crime","sci-fi","drama"})
assert(owner.status=="published")
emit(guest,"requestList","coop")
assert(#guest.rows==1 and guest.rows[1].published and guest.rows[1].tags[2]=="sci-fi")
emit(guest,"publish","night",false,{})
assert(guest.status=="invalid" and index.night.published)
emit(guest,"missionDetails","night",1)
assert(guest.details.description=="The docks")
for _,score in ipairs({0,6,2.5,"5"}) do
    emit(guest,"review","night",score,"")
    assert(guest.status=="invalid")
end
emit(guest,"review","night",1,string.rep("x",401))
assert(guest.status=="invalid")
emit(guest,"review","night",1," rough ")
assert(guest.status=="reviewed" and guest.rows[1].rating==1)
emit(guest,"review","night",4,"Better")
emit(owner,"review","night",5,"")
assert(owner.rows[1].rating==4.5 and owner.rows[1].votes==2)
index.night=L.saved(mission(),"Night",index.night)
emit(guest,"missionDetails","night",1)
assert(guest.details.mine.text=="Better" and guest.details.reviews[1].author=="Writer")
emit(owner,"invite","night",guest)
assert(guest.invite and DyomCore.lobby(owner))
emit(owner,"publish","night",false,{"crime"})
assert(owner.status=="private" and not DyomCore.lobby(owner))
emit(guest,"review","night",2,"")
assert(guest.status=="unavailable")
emit(owner,"publish","night",true,{"crime"})
local function complete()
    local s=assert(DyomCore.running[owner])
    assert(s.m.libraryKey=="night")
    timers[1200]()
    DyomCore.advance(owner)
    timers[6000]()
    assert(not DyomCore.running[owner])
end
emit(owner,"playSaved","night")
complete()
assert(owner.prompts==1 and not guest.prompts)
emit(owner,"invite","night",guest)
emit(guest,"answerInvite",guest.invite,true)
emit(owner,"startCoop")
complete()
assert(owner.prompts==2 and guest.prompts==1)
print("Private drafts, publication, tags, permissions, votes, withdrawal and per-player review prompts passed.")
