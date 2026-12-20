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
local function signature(p)
    local c=p.clothes
    assert(c and c[0] and c[2] and c[3] and not c[17])
    return c[0]..":"..c[2]..":"..c[3]
end
local mission={legacy=true,start={x=0,y=0,z=0,rot=0,int=0},
    player={skin=0,health=100,weapon=0,weapons="",clothes=""},
    vehicles={},peds={},pickups={},objectives={{type="countdown",timeLimit=0,seconds=10}}}
local host,guest={name="host",clothes={[17]="suit"}},{name="guest"}
local roll=1
math.random=function(n) return math.min(roll,n) end
DyomCore.start(host,mission,false,{guest})
timers[1200]()
local first,guestOutfit=signature(host),signature(guest)
roll=2
source=guest
events.onPlayerQuit("Timed out")
local back={name=guest.name}
commands.dyomrejoin(back)
assert(signature(back)==guestOutfit)
local other={name="other"}
DyomCore.start(other,mission,false,{})
assert(signature(other)~=first and signature(host)==first and mission.player.clothes=="")
mission.legacy=false
local editor={name="editor"}
DyomCore.start(editor,mission,false,{})
assert(not editor.clothes)
mission.player.clothes="0,vest,vest"
local dressed={name="dressed"}
DyomCore.start(dressed,mission,false,{})
assert(dressed.clothes[0]=="vest/vest" and not dressed.clothes[2])
print("Legacy CJ outfits, independent runs, co-op reconnects and editor clothing passed.")
