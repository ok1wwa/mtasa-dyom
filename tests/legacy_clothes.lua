-- Real mission start and co-op rejoin with simulated MTA clothing slots.
function triggerClientEvent() end
local events,commands,timers=dofile("tests/support/coop_server.lua")
function getElementModel(p) return p.skin or 0 end
function getPedClothes(p,slot) return (p.clothes or {})[slot] end
function removePedClothes(p,slot) p.clothes[slot]=nil end
function addPedClothes(p,texture,model,slot)
    p.clothes=p.clothes or {}
    p.clothes[slot]=texture.."/"..model
    return true
end
function getClothesByTypeIndex(slot,index)
    if index<2 then return "texture"..index,"model"..slot end
end
function getPedStat(p,id) return (p.stats or {})[id] or 0 end
function setPedStat(p,id,value)
    p.stats=p.stats or {}
    p.stats[id]=value
end
local function signature(p)
    local c=p.clothes
    assert(c and c[0] and c[2] and c[3] and not c[17])
    assert(c[1] or c[16])
    local pieces={p.stats[21],p.stats[23]}
    for i=0,16 do pieces[#pieces+1]=c[i] or "-" end
    return table.concat(pieces,":")
end
local mission={legacy=true,start={x=0,y=0,z=0,rot=0,int=0},
    player={skin=0,health=100,weapon=0,weapons="",clothes=""},
    vehicles={},peds={},pickups={},objectives={{type="countdown",timeLimit=0,seconds=10}}}
local host,guest={name="host",clothes={[17]="suit"}},{name="guest"}
local roll=1
math.random=function(n) return math.min(roll,n) end
local spawn=spawnPlayer
function spawnPlayer(p,...)
    if p==guest then roll=2 end
    return spawn(p,...)
end
function createPed() roll=3; return {} end
DyomPedSync={initial=function() end}
mission.peds={{model=0,spawn=1,hide=0,health=100,weapon=0,vehicle=0,block="",actions={}}}
DyomCore.start(host,mission,false,{guest})
timers[1200]()
assert(signature(DyomCore.running[host].peds[1])==signature(host))
local first,guestOutfit=signature(host),signature(guest)
assert(first~=guestOutfit)
assert(host.clothes[13] and host.clothes[14] and host.clothes[15] and host.clothes[16])
roll=2
source=guest
events.onPlayerQuit("Timed out")
local back={name=guest.name}
commands.dyomrejoin(back)
assert(signature(back)==guestOutfit)
local other={name="other"}
DyomCore.start(other,mission,false,{})
assert(signature(other)~=first and signature(host)==first and mission.player.clothes=="")
assert(other.stats[21]>=700 and other.stats[23]<180 and other.clothes[1])
for i=3,4 do
    roll=i
    local player={name="build"..i}
    DyomCore.start(player,mission,false,{})
    assert(player.stats[23]>=700 and (player.stats[21]>=700)==(i==4))
end
function isElementAttached() return false end
function setPedAnimation() end
function setElementModel(p,id) p.skin=id end
source,client=resourceRoot,other
events["dyom:stop"]()
assert(other.stats[21]==0 and other.stats[23]==0 and not next(other.clothes))
mission.player.fat,mission.player.muscle=150,450
mission.legacy=false
local editor={name="editor"}
DyomCore.start(editor,mission,false,{})
assert(not editor.clothes and editor.stats[21]==150 and editor.stats[23]==450)
mission.player.clothes="0,vest,vest"
local dressed={name="dressed"}
DyomCore.start(dressed,mission,false,{})
assert(dressed.clothes[0]=="vest/vest" and not dressed.clothes[2])
print("Legacy CJ outfits, independent runs, co-op reconnects and editor clothing passed.")
