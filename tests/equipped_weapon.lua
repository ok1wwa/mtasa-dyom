-- Run from the repository root with Lua 5.1.
dofile("modules/options.lua")
local D=DyomOptions
local player={weapon=25,ammo=33,weapons="22,100;31,200"}
assert(D.initialEquipped(player)==25)
assert(table.concat(D.availableEquipment(player),",")=="0,25,22,31")
assert(D.cycleEquipment(player,1)==22)
assert(D.cycleEquipment(player,-1)==0)
player.equippedWeapon=0
assert(D.initialEquipped(player)==0 and D.cycleEquipment(player,-1)==31)
player.equippedWeapon=31
assert(D.cycleEquipment(player,1)==0 and D.cycleEquipment(player,-1)==22)
player.weapons="22,100"
assert(D.initialEquipped(player)==25)
player.ammo=0
assert(D.initialEquipped(player)==0)
player.equippedWeapon=nil
assert(D.initialEquipped(player)==0)
player.equippedWeapon="22"
assert(D.initialEquipped(player)==22)
player.equippedWeapon=999
assert(D.initialEquipped(player)==0)
print("Initial and cycled equipped weapons preserve backward compatibility.")
