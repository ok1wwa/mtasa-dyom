function triggerClientEvent() end
local events,commands,timers=dofile("tests/support/coop_server.lua")
function getSlotFromWeapon() return 5 end
-- Rejoining must restore the actual inventory, even if the primary was deposited.
function takeAllWeapons(p) p.inventory={} end
function giveWeapon(p,id,amount) p.inventory[5]={id,amount}; return true end
function getPedWeapon(p,slot) return p.inventory and p.inventory[slot] and p.inventory[slot][1] or 0 end
function getPedTotalAmmo(p,slot) return p.inventory and p.inventory[slot] and p.inventory[slot][2] or 0 end
local owner,visitor={name="Owner"},{name="Visitor"}
source,client=resourceRoot,owner
events["dyom:invite"](DyomCore.RANDOM_KEY,visitor)
commands.dyomjoin(visitor)
local loadout={start={x=0,y=0,z=0,rot=0,int=0},player={skin=7,health=100,weapons=""},
    vehicles={},peds={},pickups={},objectives={{type="countdown",timeLimit=0,seconds=10}}}
loadout.player.weapon,loadout.player.ammo,loadout.player.customWeapon=30,50,"30_blue"
DyomCore.startForLobby(owner,loadout,false)
local runState=DyomCore.running[owner]
timers[1200]()
assert(DyomTrunk.variants[visitor][2]=="30_blue")
takeAllWeapons(visitor)
DyomTrunk.setVariants(visitor,nil)
source=visitor
events.onPlayerQuit("Timed out")
local empty={name=visitor.name}
commands.dyomrejoin(empty)
assert(empty.inventory and not next(empty.inventory) and not DyomTrunk.variants[empty])
giveWeapon(empty,31,42)
DyomTrunk.setVariants(empty,{runState.dim,"31_green"})
source=empty
events.onPlayerQuit("Timed out")
local equipped={name=visitor.name}
commands.dyomrejoin(equipped)
assert(getPedWeapon(equipped,5)==31 and getPedTotalAmmo(equipped,5)==42)
assert(DyomTrunk.variants[equipped][2]=="31_green")
print("Co-op rejoin after storing or changing a primary variant passed.")
