-- Simulate the mission overlay with deterministic font widths.
local events,now,area,zone,captions = {},0,nil,"Jefferson",{}
local notice,title,inset
localPlayer={}
DyomView={}
local nativeArea=false
function isPlayerMapVisible() return false end
function setPlayerHudComponentVisible(id,on)
    assert(id=="area_name")
    nativeArea=on
    return true
end
function addEvent() end
function addEventHandler(name,_,fn) events[name]=fn end
function getTickCount() return now end
function tocolor(...) return {...} end
function showChat() error("Objectives must leave chat alone") end
function getElementInterior() return 0 end
function getElementPosition() return 0,0,0 end
function getZoneName() return zone end
function isPlayerHudComponentVisible(id) return id=="radar" or (id=="area_name" and nativeArea) end
function dyomCutsceneTitleInset() return inset or 0 end
function dxGetTextWidth(text,scale) return #text*6*scale end
function dxGetFontHeight(scale) return 14*scale end
function dxDrawRectangle() error("Unexpected objective panel") end
function dxDrawText(text,left,top,x,y,color,scale,font,ax,ay)
    if font=="pricedown" and ax=="right" and color[1]>0 then title={scale=scale,bottom=y} end
    if font=="diploma" then area={text=text,x=x,y=y,alpha=color[4]} end
    if text=="Checkpoint set!" and color[1]>0 then
        assert(ax=="center" and ay=="center" and font=="pricedown")
        notice={x=(left+x)/2,y=(top+y)/2}
    end
end
DyomMissionAssets={translate=function(text) return text end}
dofile("client/textcolors.lua")
function DyomText.draw(text,left,top,right,bottom,color,scale,font,ax,ay)
    if ax=="right" then assert(math.abs(scale-1.35)<0.001); return end -- objective counter
    assert(ax=="center" and ay=="bottom" and font=="default-bold")
    assert(color[1]==255 and color[2]==255 and color[3]==255) -- objectives and subtitles are white
    captions[#captions+1]={text=text,left=left,top=top,right=right,bottom=bottom,scale=scale}
end
local function render(tick)
    now,area,captions,notice,title=tick,nil,{},nil,nil
    events.onClientHUDRender()
    events.onClientRender()
    return captions[1]
end
for _,size in ipairs({{720,405},{1920,1080},{2048,864},{2560,1080},{640,480}}) do
    local w,h=unpack(size)
    function guiGetScreenSize() return w,h end
    dofile("client/hud.lua")
    local unit=math.min(w/720,h/405)
    now,zone,DyomTextScale=0,"Jefferson",1
    inset,DyomTextScale=h*0.11,1.4
    events["dyom:playStarted"](localPlayer,{},"Operation [0]")
    render(400)
    local introScale=title.scale
    assert(math.abs(introScale-h*0.065*1.5*0.85/14)<0.0001)
    inset,DyomTextScale=0,1
    events["dyom:objective"]("Use UP, DOWN, LEFT~n~and RIGHT to move~n~Carl.",0,1,1)
    local objective=render(500)
    assert(title.scale==introScale)
    assert(math.abs(objective.scale-1.95)<0.001)
    assert(not area and objective.text=="Use UP, DOWN, LEFT\nand RIGHT to move\nCarl.")
    assert(objective.left==w*0.2 and objective.right==w*0.8 and objective.bottom==h-60)
    -- DYOM's "_": a lone one is no text, others are spaces
    events["dyom:objective"]("_",0,2,2)
    assert(render(520)==nil,"a lone _ shows nothing")
    events["dyom:objective"]("Go_to_the~n~car",0,2,2)
    assert(render(530).text=="Go to the\ncar")
    events["dyom:subtitle"]("_",1000)
    local shown=render(530); assert(shown and shown.text=="Go to the\ncar", shown and shown.text)
    events["dyom:objective"]("",0,2,2)
    events["dyom:subtitle"]("Timeout",1000)
    local timeout=render(550)
    assert(title.scale==introScale)
    if h==1080 then assert(title.bottom<timeout.top) end
    assert(timeout.bottom==objective.bottom and timeout.scale==objective.scale)
    render(6100)
    render(6500)
    render(6800)
    assert(area.text=="Jefferson" and area.x==w-22*unit and area.y==h-16*unit and area.alpha==255)
    render(11100)
    assert(not area)
    zone="Ganton"
    render(11500)
    assert(area.text==zone)
    nativeArea=true
    render(11900)
    assert(not area and nativeArea)
    DyomView.compact=true
    zone="Idlewood"
    events.onClientHUDRender()
    assert(not nativeArea)
    events.onClientRender()
    assert(nativeArea and area.text=="Idlewood")
    events["dyom:subtitle"]("Dialogue",1000)
    assert(render(11920).text=="Dialogue" and not area and nativeArea)
    events["dyom:subtitle"]("_",0)
    events.onClientHUDRender()
    events.onClientResourceStop()
    assert(nativeArea)
    DyomView.compact,nativeArea=false,false
    DyomTextScale=1.4
    local long="Idź do ~r~celu~s~ "..string.rep("Łódź",60)
    events["dyom:objective"](long,0,1,1)
    local wrapped=render(11950)
    assert(wrapped.text:gsub("\n",""):gsub(" ","")==long:gsub(" ","") and wrapped.bottom-wrapped.top<=h*0.42)
    events["dyom:ended"]()
    assert(not render(12001) and not area)
    events["dyom:playStarted"](localPlayer,{{}},"")
    events["dyom:checkpointSet"]()
    events["dyom:objective"]("Go",0,6,6)
    assert(render(12100).bottom==h-60)
    assert(notice.x==w/2 and notice.y==h/2)
    events["dyom:teamWaiting"]("Waiting")
    events["dyom:subtitle"]("Dialogue",1000)
    render(12200)
    assert(#captions==3 and captions[2].bottom<captions[1].top and captions[3].bottom<=captions[2].top)
    events["dyom:ended"]()
end
print("Mission HUD layout passed.")
