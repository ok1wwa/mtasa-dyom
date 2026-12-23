local W=dofile("tests/support/combat_world.lua")
local C=DyomCombat
function getNetworkStats() return {bytesReceived=2*W.now,bytesSent=W.now} end
function outputChatBox() end
local log={}
function outputDebugString(line) log[#log+1]=line end
function dxDrawRectangle() end
function dxGetTextWidth() return 500 end
function tocolor() return 0 end
function getScreenFromWorldPosition() return 320,200 end
function getPlayerName() return "Host" end
local labels={}
function dxDrawText(t) labels[#labels+1]=t end
dofile("client/combat_debug.lua")
local toggle=W.commands.dyomcombatdebug
W.emit("dyom:started",resourceRoot,{kind="player"},{localPlayer})
toggle()
assert(not C.metrics)
W.emit("dyom:started",resourceRoot,localPlayer,{})
toggle()
localPlayer.x=0
W.ped("enemy1",1,0,9,"ASSAULT")
for i=1,10 do W.tick() end
W.emit("onClientRender",root)
assert(labels[1]:find("NPC 1") and labels[1]:find("p95 frame 16.0") and labels[1]:find("2.0/1.0"))
assert(labels[2]:find("ASSAULT") and labels[2]:find("Host") and labels[2]:find("1/2"))
W.peds[1].simpleTask="TASK_SIMPLE_FALL"
W.tick()
labels={}
W.emit("onClientRender",root)
assert(labels[2]:find("down") and labels[2]:find("0/0"),"saw rest masked knockdown")
W.emit("dyom:ended",resourceRoot)
assert(not C.metrics)
print("Host-only combat overlay, frame percentiles, traffic, role, target and slots passed.")

function setElementHealth(e,hp) e.hp=hp end
function getPedArmor(e) return e.armour or 0 end
function setPedArmor(e,n) e.armour=n end
dofile("client/actor_flags.lua")
dofile("client/legacy_player.lua")
W.peds={}
W.emit("dyom:started",resourceRoot,localPlayer,{})
toggle()
local a,ai=W.ped("enemy1",1,0,0)
local b=W.ped("enemy",2,0,0)
ai.imported,ai.actorId=true,47
b["dyom:guarded"]=true
W.tick()
for _,w in ipairs({0,6,9,15}) do
    assert(W.emit("onClientPedDamage",b,a,w,3,20))
    assert(not C.hurt[b] and not b.hp)
end
assert(C.metrics.blocked==4 and C.metrics.hits==0)
assert(W.emit("onClientPedDamage",b,a,30,3,20) and b.hp==93)
b["dyom:guarded"]=false
b["dyom:group"]="enemy2"
assert(not W.emit("onClientPedDamage",b,a,0,3,20))
a["dyom:group"],b["dyom:group"]="friend","follow"
assert(W.emit("onClientPedDamage",b,a,0,3,20))
ai.combatMode="Classic"
assert(not W.emit("onClientPedDamage",b,a,0,3,20))
a["dyom:group"],ai.combatMode="enemy1","Enhanced"
-- Several shooters hit the same player at the gate. Apply armour once and
-- record raw loss separately from the scaled portion that reaches health.
a["dyom:damageScale"],b["dyom:damageScale"]=0.25,0.25
b["dyom:group"]="enemy1"
localPlayer.armour,localPlayer.hp=4,50
assert(W.emit("onClientPlayerDamage",localPlayer,b,31,3,20))
assert(localPlayer.hp==49 and localPlayer.armour==0)
assert(W.emit("onClientPlayerDamage",localPlayer,a,31,3,20))
assert(localPlayer.hp==44)
W.emit("onClientPedWasted",b,a,31)
labels={}
W.emit("onClientRender",root)
assert(labels[1]:find("Friendly blocked 5"))
assert(labels[3]:find("enemy1 #47") and labels[3]:find("20.0 x 0.25") and labels[3]:find("HP 5.0"))
assert(labels[4]:find("Death") and labels[4]:find("w31"))
assert(#log==3 and log[3]:find("Death"))
localPlayer.hp=5
assert(not W.emit("onClientPlayerDamage",localPlayer,a,31,3,20))
assert(log[4]:find("native finish"))
toggle()
localPlayer.hp=50
W.emit("onClientPlayerDamage",localPlayer,a,31,3,20)
assert(#log==4 and localPlayer.hp==45)
print("Allied melee, hostile gangs, guarded health, scaled Legacy damage and source labels passed.")
