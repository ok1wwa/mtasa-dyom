-- Simulate the mission overlay with deterministic font widths.
local events,now,chat,typing,box,area,body,zone = {},0,true,false,nil,nil,nil,"Jefferson"
localPlayer={}
function addEvent() end
function addEventHandler(name,_,fn) events[name]=fn end
function getTickCount() return now end
function tocolor(...) return {...} end
function isChatVisible() return chat end
function showChat(on) chat=on end
function isChatBoxInputActive() return typing end
function getElementInterior() return 0 end
function getElementPosition() return 0,0,0 end
function getZoneName() return zone end
function isPlayerHudComponentVisible(id) return id=="radar" end
function dyomCutsceneTitleInset() return 0 end
function dxGetTextWidth(text,scale) return #text*6*scale end
function dxGetFontHeight(scale) return 14*scale end
function dxDrawRectangle(x,y,w,h) box={x=x,y=y,w=w,h=h} end
function dxDrawText(text,_,_,x,y,color,_,font)
    if font=="diploma" then area={text=text,x=x,y=y,alpha=color[4]} end
end
dofile("client/textcolors.lua")
function DyomText.draw(text,_,_,_,_,_,_,_,ax) if ax=="left" then body=text end end
local function render(tick)
    now,box,area,body=tick,nil,nil,nil
    events.onClientRender()
end
for _,size in ipairs({{720,405},{1920,1080},{2048,864},{640,480}}) do
    local w,h=unpack(size)
    function guiGetScreenSize() return w,h end
    dofile("client/hud.lua")
    local unit=math.min(w/720,h/405)
    now,zone,DyomTextScale=0,"Jefferson",1
    events["dyom:playStarted"](localPlayer,{},"Intro")
    events["dyom:objective"]("Use UP, DOWN, LEFT~n~and RIGHT to move~n~Carl.",0,1,1)
    render(500)
    assert(not area and not chat and box.x==20*unit and box.y==16*unit)
    assert(box.w==151*unit and math.abs(box.h-52*unit)<0.01)
    render(6100)
    render(6500)
    render(6800)
    assert(area.text=="Jefferson" and area.x==w-22*unit and area.y==h-16*unit and area.alpha==255)
    render(11100)
    assert(not area)
    zone="Ganton"
    render(11500)
    assert(area.text==zone)
    DyomTextScale=1.4
    local long="Idź do ~r~celu~s~ "..string.rep("Łódź",60)
    events["dyom:objective"](long,0,1,1)
    render(11800)
    assert(body:gsub("\n",""):gsub(" ","")==long:gsub(" ","") and box.h<=h*0.42)
    typing=true
    render(11900)
    assert(chat and box.y>16*unit)
    typing=false
    render(12000)
    assert(not chat)
    events["dyom:ended"]()
    render(12001)
    assert(chat and not box and not area)
    events["dyom:playStarted"](localPlayer,{{}},"")
    events["dyom:objective"]("Go",0,1,1)
    render(12100)
    assert(chat and box.y>16*unit)
    events["dyom:ended"]()
end
print("Mission HUD layout passed.")
