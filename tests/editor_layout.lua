-- Lua 5.1. Exercise the DX layout without a running MTA client.
root,resourceRoot = {},{}
local handlers,tabs,labels,sw,sh,mx,my,mouseDown
local function noop() end
function addEventHandler(event,target,fn)
    if event=="onClientGUIClick" then target.click=fn; return end
    handlers[event] = handlers[event] or {}
    table.insert(handlers[event],fn)
end
local function emit(event,...)
    for _,fn in ipairs(handlers[event]) do fn(...) end
end
function guiGetScreenSize() return sw,sh end
function guiCreateStaticImage(x,y,w,h,_,_,parent)
    local element = {x=x,y=y,w=w,h=h,children={}}
    if parent then table.insert(parent.children,element) end
    return element
end
function guiCreateButton(...)
    local b = guiCreateStaticImage(...)
    table.insert(tabs,b)
    return b
end
function guiSetPosition(e,x,y) e.x,e.y=x,y end
function guiSetSize(e,w,h) e.w,e.h=w,h end
function guiGetPosition(e) return e.x,e.y end
function guiGetSize(e) return e.w,e.h end
function getElementChildren(e) return e.children or {} end
function getKeyState(key) return key=="mouse1" and mouseDown end
function isMTAWindowActive() return false end
function getCursorAlpha() return 255 end
function setCursorAlpha() end
function dxDrawImage() end
function guiSetVisible(e,v) e.visible=v end
function guiGetVisible(e) return e.visible end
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
function isCursorShowing() return mx~=nil end
function getCursorPosition() return mx/sw,my/sh end
guiCreateMemo,guiCreateGridList=guiCreateStaticImage,guiCreateStaticImage
guiSetProperty,guiSetAlpha,guiMemoSetReadOnly=noop,noop,noop
guiGridListAddColumn,guiGridListSetSortingEnabled,guiGridListSetSelectionMode=noop,noop,noop
dxDrawCircle,dxDrawRectangle,dxDrawLine,cancelEvent=noop,noop,noop,noop
DyomPlayerPreview={draw=noop,interrupt=noop}
DyomText={colour=noop}

for _,size in ipairs({{800,600},{1280,720},{2048,864},{1920,1080},{3440,1440}}) do
    sw,sh=size[1],size[2]
    handlers,tabs,labels,mx,my={},{},{}
    dofile("client/editor_layout.lua")
    local L=DyomLayout
    local slider={value=50}
    L.registerTextSlider(slider,noop)
    L.registerSettingsControls({},{text="110%"},{text="Version 1"})
    L.registerMissionSummary({text="Test mission"})
    L.registerStats({count=40})
    L.createRightList(L.actors).count=50
    L.setVisible(true)
    assert(#tabs==9 and L.stats)
    assert(L.window.w<sw and L.window.h<sh)
    if sw==2048 then assert(math.abs(L.scale - (864/1100)*1.05)<0.00001) end
    assert(L.covers(L.window.x+5,L.window.y+5,1,1))
    assert(not L.covers(0,0,1,1))
    for i,tab in ipairs(tabs) do
        assert(tab.x+tab.w<L.mission.x and tab.y+tab.h<L.window.h)
        if i>1 then assert(tabs[i-1].y+tabs[i-1].h<=tab.y+0.01) end
        tab.click("left","up")
        emit("onClientRender")
    end
    assert(L.selectedPage()==L.settings)
    assert(labels["Mission statistics"] and labels["Text preview"] and labels["Player preview"])
    local function point(x,y)
        mx,my=L.window.x+L.mission.x+x*L.scale,L.window.y+L.mission.y+y*L.scale
    end
    local g=L.settingsGeometry
    point(g.x+g.sliderWidth*0.75,g.sliderY+10)
    emit("onClientClick","left","down")
    assert(math.abs(slider.value-75)<0.01)
    emit("onClientClick","left","up")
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
    L.filterRows(L.actors,{},true)
    assert(not L.hoveredRow() and not L.moveRowSelection("home"))
    local initialScale,initialWidth,initialTabX = L.scale,L.window.w,tabs[1].x
    mx,my = L.window.x+L.window.w-4,L.window.y+L.window.h-4
    mouseDown = true
    emit("onClientClick","left","down")
    mx,my = mx-90,my-50
    emit("onClientRender")
    mouseDown = false
    emit("onClientClick","left","up")
    assert(L.scale<initialScale and L.window.w<initialWidth)
    assert(math.abs(tabs[1].x/initialTabX-L.scale/initialScale)<0.001)
    point(40,117)
    L.filterRows(L.actors,nil,true)
    assert(L.hoveredRow()==1)
    local smaller = L.scale
    mx,my = L.window.x+L.window.w-4,L.window.y+L.window.h-4
    mouseDown = true
    emit("onClientClick","left","down")
    mx,my = mx+90,my+50
    emit("onClientRender")
    mouseDown = false
    emit("onClientClick","left","up")
    assert(L.scale>smaller and L.window.x>=0 and L.window.y>=0)
    assert(L.window.x+L.window.w<=sw+0.001 and L.window.y+L.window.h<=sh+0.001)
    L.setVisible(false)
    assert(not L.covers(L.window.x+5,L.window.y+5,1,1))
end
print("Editor tabs, preview headings, slider and list hit testing passed at five resolutions.")
