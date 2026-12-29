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
clock.now=clock.now+500 -- Start holding halfway through the first shot.
skip("hold",first.sequence)
assert(relay[1]==guest and relay[2]==first.sequence and relay[3])
client=guest
skip("cancel",first.sequence)
skip("sequence",first.sequence)
assert(relay[3] and not s.cutsceneSequence.committed)
clock.now=clock.now+500
tm[1000]()
local second=shots[2]
assert(second.sequence==first.sequence and second.loadFirst and s.cutsceneLoaded)
source=guest
ev.onPlayerQuit("Timed out")
local back={name=guest.name}
cmd.dyomrejoin(back)
assert(joined.sequence==first.sequence and joined.holdElapsed==500 and joined.loadFirst)
client,source=host,resourceRoot
clock.now=clock.now+450
skip("sequence",first.sequence)
assert(s.idx==2,"A short interval between packets must still take one second")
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
clock.now=clock.now+1000
skip("sequence",seq)
assert(s.done and not s.failed and not s.cutsceneElement)

local noop=function() end
local no=function() return false end
local handlers,keys,sent={}, {}, {}
local pressed,chat,arc,ring,label,captionBottom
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
function dxGetTextWidth(text,scale) return #text*8*scale end
function dxDrawCircle(x,y,r,a,b,color)
    if not ring then
        assert(label and label.right < x-r and label.y==y)
        assert(math.abs((label.left+x+r)/2-640)<0.001,"Center the label and icon together")
        assert(720-y-r>0 and 720-y-r<8,"Keep a small bottom margin")
    end
    ring=true
    if color==199 then
        assert(a==(arc==0 and 180 or 0) and b<=360)
        arc=arc+b-a
    end
end
dxDrawRectangle,dxDrawPrimitive,setPlayerHudComponentVisible,toggleAllControls=noop,noop,noop,noop
isPlayerHudComponentVisible,isMTAWindowActive,isCursorShowing,guiGetInputEnabled=no,no,no,no
DyomAudio={stop=noop}
DyomText={
    draw=function(text,left,top,right,bottom,_,scale,font)
        if text=="Dialogue" then captionBottom=bottom; return end
        assert(text=="Skip cutscene")
        assert(math.abs(right-left-dxGetTextWidth(text,scale*(DyomTextScale or 1),font))<0.001)
        label={left=left,right=right,y=(top+bottom)/2}
    end,
    clean=function(text) return text end,
    captionLayout=function(text) return {body=text,h=28,scale=1,font="default"} end,
}
DyomMissionAssets={translate=function(text) return text end}
setCameraMatrix=noop
dofile("client/cutscene.lua")
local function render(ms)
    clock.now=clock.now+ms
    arc,ring,label,captionBottom=0,false,nil,nil
    handlers.onClientRender()
    assert(ring==(label~=nil),"The label and ring appear together")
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
assert(render(500)==180)
render(800)
assert(#sent==0,"A partner never completes the host's hold")
handlers["dyom:objective"]("",0,5)
play(first,nil,host)
render(300)
assert(not ring,"No skip UI at mission start")
down()
render(249)
assert(not ring,"A tap must not flash the ring")
assert(render(251)==180)
up()
assert(sent[#sent][1]=="cancel" and render(100)==90 and render(100)==0)
assert(not ring)
down(); render(80); up()
assert(not ring and sent[#sent][1]=="tap" and sent[#sent][3]==first.ticket)
play(shots[4],nil,host)
down(); up()
assert(sent[#sent][1]=="tap" and sent[#sent][3]==shots[4].ticket)
play(first,nil,host)
down()
assert(render(500)==180)
handlers["dyom:objective"]("",0,2)
play(second,nil,host)
assert(render(250)==270 and render(249)<360 and sent[#sent][1]=="hold")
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
for _,bars in ipairs({false,true}) do
    first.bars,first.text=bars,"Dialogue"
    DyomTextScale=1.4
    play(first,nil,host)
    handlers.onClientPreRender(500)
    down()
    render(500)
    assert(ring and captionBottom<675,"Dialogue must clear the prompt with or without bars")
    up()
    render(250)
    assert(not ring and (bars or captionBottom==702))
    handlers["dyom:banner"]()
end
print("Cutscene taps, sequence timing, stage changes, host-only skips, rejoining and ring progress passed.")

-- Slow motion: the game slows down while the shot plays (not while it loads), the next shot keeps or ends it, and
-- the end of the cutscenes brings the player's own game speed back.
do
    local speed,normal=1.2,1.2
    function getGameSpeed() return speed end
    function setGameSpeed(v) speed=v end
    local slowShot={}
    for key,value in pairs(first) do slowShot[key]=value end
    slowShot.slow,slowShot.loadFirst=0.35,nil
    play(slowShot,nil,host)
    assert(speed==normal)
    handlers.onClientPreRender(20)
    assert(math.abs(speed-0.42)<1e-9 and dyomGameRate==0.35)
    play(slowShot,nil,host)
    handlers.onClientPreRender(20)
    assert(math.abs(speed-0.42)<1e-9,"two slow shots in a row do not add up")
    slowShot.slow=1
    play(slowShot,nil,host)
    handlers.onClientPreRender(20)
    assert(speed==normal)
    slowShot.slow=0.2
    play(slowShot,nil,host)
    handlers.onClientPreRender(20)
    handlers["dyom:banner"]()
    assert(speed==normal and dyomGameRate==1,"normal speed after the mission")
    -- the server sends the rate with the shot
    local o=assert(DyomCore.clean({name="Slow",start={},objectives={
        {type="cutscene",mode="static",seconds=4,cx=10,cy=2,cz=5,lx=8,ly=2,lz=4,slowMotion="slow"}}}))
    assert(o.objectives[1].slowMotion=="slow" and DyomOptions.slowRates.slow==0.35)
end
print("Slow motion shots change the game's speed and give it back.")

-- "Copy previous shot"
do
    local D=DyomOptions
    local list={
        {type="cutscene",mode="linear",fov=60,endFov=35,bars=false,shake=2,shakeSeconds=1,smooth=true,slowMotion="gentle",
            cx=1,cy=2,cz=3,lx=4,ly=5,lz=6,ex=11,ey=12,ez=13,elx=14,ely=15,elz=16,cameraInterior=-1,endCameraInterior=3,text="A",seconds=9},
        {type="message"},
        {type="cutscene",mode="static"},
        {type="cutscene",mode="player first person",fov=80,target=2,bars=true},
        {type="cutscene",mode="static"},
    }
    local c=assert(D.copyPreviousShot(list,3,"static"))
    assert(c.cx==11 and c.lz==16 and c.fov==35 and c.cameraInterior==3,"the last frame of the moving shot")
    assert(c.bars==false and c.shake==2 and c.slowMotion=="gentle" and c.mode==nil and c.text==nil and c.seconds==nil)
    c=assert(D.copyPreviousShot(list,5,"static"))
    assert(c.mode=="player first person" and c.target==2 and c.fov==80,"a shot without a frame of its own")
    assert(not D.copyPreviousShot(list,1),"nothing before the first")
    list[1].ex,list[1].elx,list[1].ely,list[1].elz=nil,nil,nil,nil
    assert(not D.copyPreviousShot(list,3),"no frame set yet")
end
print("A cutscene can go on from the last frame of the one before it.")
