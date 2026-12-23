local W=dofile("tests/support/combat_world.lua")
local C=DyomCombat
function getNetworkStats() return {bytesReceived=2*W.now,bytesSent=W.now} end
function outputChatBox() end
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
