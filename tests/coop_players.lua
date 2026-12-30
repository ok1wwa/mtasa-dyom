-- Run from the repository root with Lua 5.1: places and skins of their own for co-op players 2 to 4, at the start of
-- the mission and in a Teleport player objective, also after a retry and a rejoin.
local events,commands,timers,clock=dofile("tests/support/mission_sim.lua")
local C=DyomCoopPlayers

-- the text they are kept in
assert(next(C.read(""))==nil and next(C.read(nil))==nil)
local text="2:10.00:20.00:3.00:90.0:0:23:|4::::::7:guard"
local players=C.read("2:10:20:3:90:0:23:|4::::::7:guard")
assert(players[2].x==10 and players[2].rot==90 and players[2].skin==23 and not players[3])
assert(not players[4].x and players[4].skin==7 and players[4].customModel=="guard")
assert(C.write(players)=="2:10.00:20.00:3.00:90.0:0:23:|4::::::guard" or C.write(players)=="2:10.00:20.00:3.00:90.0:0:23:|4:::::::guard",C.write(players))
assert(C.write(C.read(C.write(players)))==C.write(players),"reads what it writes")
assert(C.summary(C.write(players))=="2, 4" and C.summary("")=="")
for _,bad in ipairs({"1:1:2:3:0:0::","5:1:2:3:0:0::","2:1:2::0:0::","2:1:2:3:0:0:","2:1:2:3:400:0::","2:nan:2:3:0:0::","2:1:2:3:0:1.5::",
    "2:1:2:3:0:0::|2:1:2:3:0:0::","2:1:2:3:0:0::../x","hello",5}) do assert(C.read(bad)==nil,tostring(bad)) end
assert(C.clean("2::::::333:",function(id) return id==23 end)=="","a skin GTA does not have is dropped")
local longest={}
for id=2,4 do longest[id]={x=-7999.99,y=-7999.99,z=-7999.99,rot=359.9,interior=255,skin=7,customModel=("x"):rep(120)} end
for _,field in ipairs(DyomOptions.objective("teleport")) do
    if field.key=="coopPlayers" then assert(field.hidden and #C.write(longest)<=field.length); longest=nil end
end
assert(not longest)

-- the run
local spawns={}
local spawn=spawnPlayer
function spawnPlayer(p,x,y,z,rot,skin,int,...)
    p.model=skin
    spawns[p]={x,y,z,rot,skin,int}
    return spawn(p,x,y,z,rot,skin,int,...)
end
function setElementModel(p,id) p.model=id end
local moved={}
local setPosition=setElementPosition
function setElementPosition(p,x,y,z,...) moved[p]={x,y,z}; return setPosition(p,x,y,z,...) end
local inside={}
local setInterior=setElementInterior
function setElementInterior(p,int,...) inside[p]=int; return setInterior(p,int,...) end
local function step(ms) clock.now=clock.now+ms; timers[ms]() end
local mission={name="Team",start={x=100,y=200,z=10,rot=0,int=0},player={skin=7,coopPlayers="2:110:200:11:90:0:23:|3:5:6:7:180:3::"},objectives={
    {type="teleport",x=500,y=500,z=20,rot=0,skin=7,coopPlayers="2:510:520:21:270:0::|3::::::23:|4:1:2:3:45:5::guard"},
    {type="retryPoint"},
    {type="teleport",x=600,y=600,z=20,rot=0,skin=-1},
    {type="countdown",seconds=60}
}}
local clean=assert(DyomCore.clean(mission))
clean=assert(DyomCore.clean(clean))
assert(C.read(clean.player.coopPlayers)[3].interior==3 and C.read(clean.objectives[1].coopPlayers)[4].customModel=="guard")
assert(clean.objectives[3].coopPlayers==nil,"nothing is added to missions without it")
mission.player.coopPlayers="broken"; assert(not DyomCore.clean(mission))
mission.player.coopPlayers=""; mission.objectives[1].coopPlayers="2:1"; assert(not DyomCore.clean(mission))
local host,a,b,c={name="host"},{name="a"},{name="b"},{name="c"}
DyomCore.start(host,clean,false,{a,b,c})
local function at(p,x,y,z,rot,int)
    local s=spawns[p]
    return s[1]==x and s[2]==y and s[3]==z and s[4]==rot and s[6]==int
end
assert(at(host,100,200,10,0,0) and at(a,110,200,11,90,0) and at(b,5,6,7,180,3),"their own starting points")
assert(spawns[c][1]~=100 and math.abs(spawns[c][1]-100)<=3.1 and spawns[c][2]==200,"the others beside player 1")
assert(host.model==7 and a.model==23 and b.model==7,"their own skins")
step(1200)
step(150)
assert(moved[host][1]==500 and moved[a][1]==510 and moved[a][2]==520 and inside[a]==0,"their own places in the objective")
assert(moved[c][1]==1 and inside[c]==5 and math.abs(moved[b][1]-500)<=1.5 and moved[b][2]==500 and inside[b]==0)
assert(host.model==7 and a.model==7 and b.model==23 and c.model==7)
assert(c["dyom:missionModel"][2]=="guard" and not a["dyom:missionModel"] and not host["dyom:missionModel"])
step(150)       -- the retry point
step(100)
step(150)       -- the second teleport: together again, skins as they are
assert(moved[a][2]==600 and math.abs(moved[a][1]-600)<=1.5 and moved[c][2]==600 and b.model==23)
source=b
events.onPlayerQuit("Timed out")
b={name=b.name}
commands.dyomrejoin(b)
assert(b.model==23,"back in the skin of player 3")
local s=DyomCore.running[host]
DyomCore.fail(s,"test")
for _,p in ipairs({host,a,b,c}) do p.model=nil end
client,source=host,resourceRoot
events["dyom:retryDecision"](s.retryTicket,true,false)
assert(host.model==7 and a.model==7 and b.model==23 and c["dyom:missionModel"][2]=="guard","a retry keeps the skins of the checkpoint")
events["dyom:stop"]()

-- the editor's window (the classic page is in classic_menu.lua)
local created,active,cancelAction={}
local function element(kind,x,y,w,h,text)
    local e={kind=kind,x=x,y=y,w=w,h=h,text=text,enabled=true,visible=true}
    created[#created+1]=e
    return e
end
function guiCreateLabel(x,y,w,h,label) return element("label",x,y,w,h,label) end
function guiCreateButton(x,y,w,h,label) return element("button",x,y,w,h,label) end
function guiSetText(e,v) e.text=v end
function guiSetEnabled(e,v) e.enabled=v end
function guiSetVisible(e,v) e.visible=v end
for _,name in ipairs({"guiLabelSetHorizontalAlign","guiLabelSetColor","guiSetFont","outputChatBox"}) do _G[name]=function() end end
function addEventHandler(_,e,fn) e.click=fn end
function isElement(e) return type(e)=="table" and not e.gone end
function dyomCameraBusy() return false end
function dyomOpenPanel(_,w,h,cancel) created={}; active=element("window",0,0,w,h); cancelAction=cancel; return active,w,h end
function dyomFinishPanel() active.gone=true; active,cancelAction=nil,nil end
getElementInterior=function() return 0 end
localPlayer={}
DyomSkinNames={[23]="Cowboy"}
DyomMissionModels={id=function(_,id) return id end}
local browse,camera
DyomAssetPreview={browsePlayerSkins=function(player,choose,close) browse={player,choose,close}; return true end}
DyomGlueEditor={startGround=function(...) camera={...}; return true end}
DyomClassicMenu=nil
dofile("client/editor_coop.lua")
local draft={coopPlayers="",skin=-1,x=1,y=2,z=3,rot=40,interior=0}
local reopened,changes=0,0
local action=DyomCoopEditor.action(draft,{skin=0},{reopen=function() reopened=reopened+1 end,changed=function() changes=changes+1 end,
    cancel=function() end,hide=function() end,show=function() end})
assert(action.label=="Co-op players...")
local ok,_,open=action.run({skin=-1,rot=50})
assert(ok and draft.rot==50); open()
local function buttons(title) local list={} for _,e in ipairs(created) do if e.kind=="button" and e.text==title then list[#list+1]=e end end return list end
for _,e in ipairs(created) do assert(e==active or e.x>=0 and e.x+e.w<=active.w and e.y+e.h<=active.h-6,e.text) end
assert(#buttons("Set position")==3 and #buttons("Select skin")==3 and #buttons("Reset")==6)
assert(not buttons("Reset")[1].enabled)
buttons("Set position")[2].click("left")
assert(not active and camera[1]=="Player 3" and camera[3].rz==50 and camera[5].look[2]==2)
camera[4]({x=7,y=8,z=9,rz=370})
assert(active and draft.coopPlayers=="3:7.00:8.00:10.00:10.0:0::" and changes==1 and buttons("Reset")[3].enabled)
buttons("Select skin")[2].click("left")
assert(not active.visible); browse[2]({model=23})
assert(active.visible and draft.coopPlayers=="3:7.00:8.00:10.00:10.0:0:23:")
local shown=false
for _,e in ipairs(created) do shown=shown or e.text=="Skin: Cowboy (23)" end
assert(shown)
buttons("Reset")[3].click("left"); buttons("Reset")[4].click("left")
assert(draft.coopPlayers=="")
buttons("Done")[1].click("left"); assert(not active and reopened==1)
print("Co-op players: format, starting points, teleports, skins, rejoin, retry and the window passed.")
