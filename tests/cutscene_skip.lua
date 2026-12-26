-- Lua 5.1. Real mission transitions, followed by the Space binding and ring renderer.
local ev,cmd,tm,clock = dofile("tests/support/mission_sim.lua")
local host,guest = {name="Host"},{name="Guest"}
local shots,sounds,relay,joined,objective = {},0
function triggerClientEvent(to,name,_,a,b,c)
    if name=="dyom:cutscene" then
        assert(c==host)
        if to.name then joined=a else shots[#shots+1]=a end
    elseif name=="dyom:objectiveSound" then sounds=sounds+1
    elseif name=="dyom:objective" then objective={to,c}
    elseif name=="dyom:cutsceneHold" then relay={to[1],a,b} end
end
local function shot(seconds,x,sound)
    return {type="cutscene",mode="static",seconds=seconds,cx=x,cy=2,cz=5,lx=x-2,ly=2,lz=4,sound=sound}
end
local m=assert(DyomCore.clean({name="Skip",start={},vehicles={{model=411,spawn=3},{model=411,spawn=2,hide=3}},
    objectives={shot(1,10),shot(5,350),shot(6,450,"https://example.org/skip.ogg"),shot(2,450),
        {type="countdown",seconds=12},shot(5,10),shot(4,10)}}))
m.player.skin=7
DyomCore.start(host,m,false,{guest})
local s=DyomCore.running[host]
tm[1200]()
local first=shots[1]
local skip=ev["dyom:skipCutscene"]
assert(first.lastShot==4 and first.sequence)
client,source=guest,resourceRoot
skip("tap",first.sequence,first.ticket)
skip("hold",first.sequence)
skip("sequence",first.sequence)
assert(s.idx==1 and not relay)
client=host
skip("sequence",first.sequence)
assert(s.idx==1 and not s.cutsceneSequence.committed)
skip("hold",first.sequence)
assert(relay[1]==guest and relay[2]==first.sequence and relay[3])
client=guest
skip("cancel",first.sequence)
skip("sequence",first.sequence)
assert(relay[3] and not s.cutsceneSequence.committed)
clock.now=clock.now+1000
tm[1000]()
local second=shots[2]
assert(second.sequence==first.sequence and second.loadFirst and s.cutsceneLoaded)
source=guest
ev.onPlayerQuit("Timed out")
local back={name=guest.name}
cmd.dyomrejoin(back)
assert(joined.sequence==first.sequence and joined.holdElapsed==1000 and joined.loadFirst)
client,source=host,resourceRoot
clock.now=clock.now+450
skip("sequence",first.sequence)
assert(s.idx==2,"A short interval between packets must still take 1.5 s")
clock.now=clock.now+50
tm[50]()
assert(s.idx==5 and #shots==2 and sounds==0 and not s.cutsceneLoaded)
assert(isElement(s.vehs[1]) and not isElement(s.vehs[2]),"Spawn and hide across skipped stages")
assert(objective[1][1]==host and objective[1][2]==back and objective[2]==5)
assert(host.x<5 and back.x<5 and getElementAlpha(back)==255 and not s.cutsceneElement)
ev["dyom:cutsceneReady"](2,second.ticket)
tm[3500]()
tm[1000]()
assert(s.idx==5,"Stale load and shot timers cannot advance gameplay")
tm[12000]()
local nextShot=shots[3]
assert(nextShot.sequence~=first.sequence and nextShot.lastShot==7)
skip("hold",first.sequence)
skip("tap",first.sequence,first.ticket)
assert(s.idx==6 and not s.cutsceneSequence.heldAt)
skip("hold",nextShot.sequence)
skip("cancel",nextShot.sequence)
assert(not relay[3] and not s.cutsceneSequence.heldAt)
skip("tap",nextShot.sequence,nextShot.ticket)
skip("tap",nextShot.sequence,nextShot.ticket)
assert(s.idx==7 and not s.done,"A tap cannot skip the next shot as well")
skip("tap",nextShot.sequence,shots[4].ticket)
assert(s.done and not s.cutsceneSequence)

-- A sequence ending the mission in solo play.
host={name="Solo"}
DyomCore.start(host,m,false,{},false,nil,6)
tm[1200]()
s=DyomCore.running[host]
client=host
local seq=s.lastObjective.shot.sequence
skip("hold",seq)
clock.now=clock.now+1500
skip("sequence",seq)
assert(s.done and not s.failed and not s.cutsceneElement)

local noop=function() end
local no=function() return false end
local handlers,keys,sent={}, {}, {}
local pressed,chat,arc,ring
localPlayer=host
function addEventHandler(name,_,fn) handlers[name]=fn end
function bindKey(name,state,fn) if name=="space" then keys[state]=fn end end
function getKeyState() return pressed end
function isChatBoxInputActive() return chat end
function guiGetScreenSize() return 1280,720 end
function triggerServerEvent(name,_,action,sequence,ticket)
    assert(name=="dyom:skipCutscene")
    sent[#sent+1]={action,sequence,ticket}
end
function tocolor(r,g,b) return g end
function dxDrawCircle(x,y,_,a,b,color)
    assert(x==640 and y==360,"The skip ring must be centered on the screen")
    ring=true
    if color==199 then
        assert(a==(arc==0 and 180 or 0) and b<=360)
        arc=arc+b-a
    end
end
dxDrawRectangle,dxDrawPrimitive,setPlayerHudComponentVisible,toggleAllControls=noop,noop,noop,noop
isPlayerHudComponentVisible,isMTAWindowActive,isCursorShowing,guiGetInputEnabled=no,no,no,no
DyomAudio={stop=noop}
DyomText={draw=function() error("Unexpected skip text") end,clean=noop}
DyomMissionAssets={translate=noop}
dofile("client/cutscene.lua")
local function render(ms)
    clock.now=clock.now+ms
    arc,ring=0,false
    handlers.onClientRender()
    return arc
end
local function down() pressed=true; keys.down() end
local function up() pressed=false; keys.up() end
local play=handlers["dyom:cutscene"]
play(first,nil,guest)
down(); render(1600); up()
assert(#sent==0 and not ring)
handlers["dyom:cutsceneHold"](first.sequence,true)
render(100)
assert(not ring)
handlers["dyom:cutsceneHold"](first.sequence,false)
render(200)
assert(not ring,"A partner should not see a flash after a tap")
handlers["dyom:cutsceneHold"](first.sequence,true)
assert(render(750)==180)
render(800)
assert(#sent==0,"A partner never completes the host's hold")
handlers["dyom:objective"]("",0,5)
play(first,nil,host)
render(300)
assert(not ring,"No skip UI at mission start")
down()
render(249)
assert(not ring,"A tap must not flash the ring")
assert(render(126)==90)
up()
assert(sent[#sent][1]=="cancel" and render(100)==45 and render(100)==0)
assert(not ring)
down(); render(80); up()
assert(not ring and sent[#sent][1]=="tap" and sent[#sent][3]==first.ticket)
play(shots[4],nil,host)
down(); up()
assert(sent[#sent][1]=="tap" and sent[#sent][3]==shots[4].ticket)
play(first,nil,host)
down()
assert(render(750)==180)
handlers["dyom:objective"]("",0,2)
play(second,nil,host)
assert(render(375)==270 and render(374)<360 and sent[#sent][1]=="hold")
assert(render(1)==360 and sent[#sent][1]=="sequence" and sent[#sent][2]==first.sequence)
local n=#sent
render(50); up()
assert(#sent==n)
handlers["dyom:objective"]("",0,5)
play(nextShot,nil,host)
down(); chat=true; render(1500); chat=false; up()
assert(sent[#sent][1]=="cancel")
down(); handlers["dyom:banner"](); up()
assert(sent[#sent][1]=="hold" and not dyomCutsceneActive)
dyomStartCutscene(first,nil,{preview=true})
down(); up()
assert(not dyomCutsceneActive and sent[#sent][1]=="hold")
print("Cutscene taps, sequence timing, stage changes, host-only skips, rejoining and ring progress passed.")
