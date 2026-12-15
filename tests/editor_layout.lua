-- Lua 5.1. Exercise the DX layout without a running MTA client.
root,resourceRoot = {},{}
local handlers,tabs,labels,sw,sh,mx,my
local function noop() end
local clicks = 0
function dyomEditorClick() clicks = clicks + 1 end
function addEventHandler(event,target,fn)
    if event=="onClientGUIClick" then target.click=fn; return end
    handlers[event] = handlers[event] or {}
    table.insert(handlers[event],fn)
end
local function emit(event,...)
    for _,fn in ipairs(handlers[event]) do fn(...) end
end
function guiGetScreenSize() return sw,sh end
function guiCreateStaticImage(x,y,w,h) return {x=x,y=y,w=w,h=h} end
function guiCreateButton(...)
    local b = guiCreateStaticImage(...)
    table.insert(tabs,b)
    return b
end
function guiSetPosition(e,x,y) e.x,e.y=x,y end
function guiSetSize(e,w,h) e.w,e.h=w,h end
function guiSetVisible(e,v) e.visible=v end
function guiGetVisible(e) return e.visible end
function guiGetEnabled(e) return e.enabled~=false end
function guiSetText(e,v) e.text=v end
function guiGetText(e) return e.text end
function guiCheckBoxGetSelected() return true end
function guiScrollBarGetScrollPosition(e) return e.value end
function guiScrollBarSetScrollPosition(e,v) e.value=v end
function guiGridListGetRowCount(e) return e.count or 0 end
function guiGridListGetSelectedItem(grid) return grid.selected or -1 end
function guiGridListSetSelectedItem(grid,row) grid.selected=row end
function guiGridListGetItemText() return "Test" end
function tocolor(r,g,b) return r*65536+g*256+b end
function dxDrawText(value,x,y,x2,y2)
    assert(x>=0 and y>=0 and x2<=sw and y2<=sh and x2>x and y2>y,value)
    labels[value]=true
end
function dxGetTextWidth(value) return #value*8 end
function isCursorShowing() return mx~=nil end
function getCursorPosition() return mx/sw,my/sh end
function isMTAWindowActive() return false end
function getCursorAlpha() return 255 end
function setCursorAlpha(alpha) assert(alpha==255,"The editor hid the native cursor") end
function getKeyState() return false end
function getTickCount() return 1000 end
guiCreateMemo,guiCreateGridList=guiCreateStaticImage,guiCreateStaticImage
guiSetProperty,guiSetAlpha,guiMemoSetReadOnly=noop,noop,noop
guiGridListAddColumn,guiGridListSetSortingEnabled,guiGridListSetSelectionMode=noop,noop,noop
dxDrawCircle,dxDrawRectangle,dxDrawLine,cancelEvent=noop,noop,noop,noop
DyomPlayerPreview={draw=noop,interrupt=noop}
DyomText={colour=noop}

for _,size in ipairs({{800,600},{1280,720},{2048,864},{1920,1080},{3440,1440}}) do
    sw,sh=size[1],size[2]
    handlers,tabs,labels,mx,my={},{},{}
    local prefs = {}
    local camera = {player=75,vehicle=75,vehicle_max=100}
    function getCameraFieldOfView(mode) return assert(camera[mode]) end
    function setCameraFieldOfView(mode,value) assert(camera[mode]); camera[mode]=value end
    dofile("client/view_settings.lua")
    DyomView.enableHud=function(enabled) return enabled end
    DyomView.start(function(k) return prefs[k] end,function(k,v) prefs[k]=v; return true end,error)
    dofile("client/editor_layout.lua")
    local L=DyomLayout
    assert(L.scrollStep(0,0,0,false)==0)
    assert(L.scrollStep(99,600,600,false)==100)
    assert(L.scrollStep(98,1000,1000,false)<99.5)
    assert(L.scrollStep(80,500,400,false)==80)
    assert(L.scrollStep(2,300,300,true)==0)
    L.registerSettingsControls({},{text="Version 1"})
    L.registerMissionSummary({text="Test mission"})
    L.registerStats({count=40})
    local draft
    L.createRightList(L.actors,{draft=function(id) if id==15 then return draft end end}).count=50
    local objectives=L.createRightList(L.objectives)
    objectives.count=3
    L.styleButton({text="Add objective...",visible=true},L.objectives,"Add objective...",406,27,370,26)
    L.setVisible(true)
    assert(#tabs==8 and not L.coop and not L.replay and not L.stats)
    assert(L.window.w<sw and L.window.h<sh)
    if sw==2048 then assert(math.abs(L.scale - (864/1100)*1.05*1.15)<0.00001) end
    assert(L.covers(L.window.x+5,L.window.y+5,1,1))
    assert(not L.covers(0,0,1,1))
    for i,tab in ipairs(tabs) do
        assert(tab.x+tab.w<L.mission.x and tab.y+tab.h<L.window.h)
        if i>1 then assert(tabs[i-1].y+tabs[i-1].h<=tab.y+0.01) end
        tab.click("left","up")
        emit("onClientRender")
    end
    assert(L.selectedPage()==L.settings)
    assert(labels["Mission statistics"] and labels["World"] and labels["Mission timer & audio"] and not labels["Text preview"] and labels["Player preview"])
    local function point(x,y)
        mx,my=L.window.x+L.mission.x+x*L.scale,L.window.y+L.mission.y+y*L.scale
    end
    local g=L.settingsGeometry
    assert(g.second-g.first==g.third-g.second and g.right+g.menuWidth<=785)
    assert(not labels["Text size"] and labels["Waypoint guides: On"])
    assert(labels["Field of view (FOV)"] and labels["75°"] and labels["Compact HUD"])
    point(g.x+g.sliderWidth/2,g.fovY+10)
    emit("onClientClick","left","down")
    assert(camera.player==95 and camera.vehicle==95 and camera.vehicle_max==120 and not prefs.fov)
    emit("onClientClick","left","up")
    assert(prefs.fov=="95")
    point(g.right+330,g.hudY+13)
    emit("onClientClick","left","down")
    emit("onClientClick","left","up")
    assert(prefs.compactHud=="true")
    DyomView.stop()
    assert(camera.player==75 and camera.vehicle==75 and camera.vehicle_max==100)
    clicks = 0
    L.selectPage(L.player)
    L.dressing=true
    local fat,commits={visible=true,text="0"},0
    L.registerPlayerSlider(fat,207,function(v) fat.text=tostring(v) end,function() commits=commits+1 end)
    for _,amount in ipairs({0,250,750,1000}) do
        point(19+274*amount/1000,219)
        emit("onClientClick","left","down")
        emit("onClientClick","left","up")
        emit("onClientRender")
        assert(tonumber(fat.text)==amount)
    end
    fat.enabled=false
    point(19,219)
    emit("onClientClick","left","down")
    emit("onClientClick","left","up")
    assert(commits==4 and fat.text=="1000")
    L.dressing=false
    L.selectPage(L.actors)
    point(40,117)
    assert(L.hoveredRow()==1)
    emit("onClientKey","mouse_wheel_down",true)
    assert(L.hoveredRow()==2)
    L.filterRows(L.actors,{4,15,28},true)
    assert(L.hoveredRow()==4)
    L.selectAllVisible(L.actors,4)
    assert(table.concat(L.rowSelection(L.actors),",")=="4,15,28")
    assert(L.moveRowSelection("arrow_d") and L.rowSelection(L.actors)[1]==15)
    draft={[3]="Draft name",[5]="Enemy1"}
    emit("onClientRender")
    assert(labels["Draft name"] and labels.Enemy1)
    draft,labels=nil,{}
    emit("onClientRender")
    assert(not labels["Draft name"] and not labels.Enemy1)
    L.filterRows(L.actors,{},true)
    assert(not L.hoveredRow() and not L.moveRowSelection("home"))
    L.selectPage(L.objectives)
    local objectiveTab=tabs[4]
    mx,my=L.window.x+objectiveTab.x+objectiveTab.w/2,L.window.y+objectiveTab.y+objectiveTab.h/2
    emit("onClientRender")
    point(420,40)
    emit("onClientRender")
    point(40,140)
    emit("onClientClick","left","down")
    emit("onClientClick","left","up")
    emit("onClientRender")
    assert(L.hoveredRow()==2 and objectives.selected==1)
    assert(clicks == 1, "one click for row selection")
    L.setVisible(false)
    assert(not L.covers(L.window.x+5,L.window.y+5,1,1))
end
print("Editor tabs, preview headings, slider, list hit testing and native cursor passed at five resolutions.")
