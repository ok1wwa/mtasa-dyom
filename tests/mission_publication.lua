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
local unowned=L.imported(mission(),"","night.json")
local external=L.imported(mission(),"External","other.json")
assert(L.public(unowned) and not L.owns(unowned,"External"))
assert(not L.public(external) and L.owns(external,"External"))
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
local present=true
function fileExists(path) return present and path=="missions/Night/mission.json" end
function fileDelete(path) assert(fileExists(path)); present=false; return true end
function fileOpen(path) return path end
function fileGetSize() return 2 end
function fileRead() return "{}" end
function fileClose() end
function toJSON() return "index" end
function DyomPackages.write() return true end
local manifest=mission()
function fromJSON(data) return data=="index" and index or manifest end
function getElementsByType(t) if t=="player" then return {owner,guest} end return {} end
function triggerClientEvent(p,ev,_,a,b)
    if ev=="dyom:homeList" or ev=="dyom:coopList" or ev=="dyom:list" then p.rows=a
    elseif ev=="dyom:missionHidden" then p.hidden=a
    elseif ev=="dyom:missionPackageSaved" and not a then p.detached=true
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
-- the checklist: tags, a description and one run by the author to the end
emit(owner,"publish","night",true,{"crime"})
assert(owner.status=="checklist" and not index.night.published,"the author has not finished it")
local function finishDraft(p,spoil)
    emit(p,"playSaved","night")
    local s=assert(DyomCore.running[p])
    timers[1200]()
    if spoil then s.m.skipped=true end
    DyomCore.advance(p)
    timers[6000]()
end
finishDraft(owner,true)
assert(not index.night.completed,"a run with a skipped objective does not count")
finishDraft(owner)
assert(index.night.completed)
index.night=L.saved(mission(),"Night",index.night)
assert(index.night.completed,"saving it again keeps that")
emit(owner,"publish","night",true,{})
assert(owner.status=="checklist","no tags")
manifest.description=" "
emit(owner,"publish","night",true,{"crime"})
assert(owner.status=="checklist","no description")
manifest.description="The docks"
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
assert(type(guest.details.mine.created)=="number","a review carries its date")
assert(guest.details.mine.text=="Better" and guest.details.reviews[1].author=="Writer")
assert(DyomCore.openMission(guest,"night"))
emit(owner,"invite","night",guest)
assert(guest.invite and DyomCore.lobby(owner))
emit(owner,"publish","night",false,{"crime"})
assert(owner.status=="private" and not DyomCore.lobby(owner))
assert(guest.hidden=="night" and guest.detached and not owner.hidden)
assert(not DyomCore.openMission(owner,"night",true),"an old lobby must not open a private save")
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
emit(guest,"playSaved","night")
timers[1200]()
emit(owner,"publish","night",false,{"crime"})
assert(DyomCore.running[guest] and not DyomCore.running[guest].m.libraryKey)
DyomCore.advance(guest)
timers[6000]()
assert(not DyomCore.running[guest] and guest.prompts==1)
emit(owner,"publish","night",true,{"crime"})
emit(owner,"invite","night",guest)
emit(guest,"answerInvite",guest.invite,true)
assert(DyomCore.lobby(owner))
emit(owner,"delete","night","home")
assert(not DyomCore.lobby(owner) and not index.night and owner.hidden=="night" and #owner.rows==0)

-- A restored folder can contain a different author's work. Do not copy
-- publication, tags or votes from the previous author to the replacement.
index.night=L.saved(mission(),"Night")
index.night.published,index.night.tags,index.night.reviews=true,{"war"},{{author="Reader",rating=5,text="Nice"}}
emit(owner,"requestList","home")
assert(index.night.missing)
present,manifest.author=true,"Reader"
emit(owner,"requestList","home")
assert(#owner.rows==0 and not index.night.published and not index.night.managed)
emit(guest,"requestList","home")
assert(#guest.rows==1 and guest.rows[1].owned and guest.rows[1].votes==0 and #guest.rows[1].tags==0)
print("Private drafts, publication, tags, permissions, votes, withdrawal, deletion, restored folders and reviews passed.")
