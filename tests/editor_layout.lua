-- Lua 5.1. Exercise the DX layout without a running MTA client.
root,resourceRoot = {},{}
local handlers,tabs,labels,sw,sh,mx,my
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
function guiSetText(e,v) e.text=v end
function guiGetText(e) return e.text end
function guiCheckBoxGetSelected() return true end
function guiScrollBarGetScrollPosition(e) return e.value end
function guiScrollBarSetScrollPosition(e,v) e.value=v end
function guiGridListGetRowCount(e) return e.count or 0 end
function guiGridListGetSelectedItem() return -1 end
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

for _,size in ipairs({{800,600},{1280,720},{1920,1080},{3440,1440}}) do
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
    assert(#tabs==8 and not L.stats)
    for i,tab in ipairs(tabs) do
        assert(tab.y+tab.h<L.mission.y)
        if i>1 then assert(tabs[i-1].x+tabs[i-1].w<=tab.x+0.01) end
        tab.click("left","up")
        emit("onClientRender")
    end
    assert(L.selectedPage()==L.settings)
    assert(labels["Mission statistics"] and labels["Text preview"] and labels["Player preview"])
    local function point(x,y)
        mx,my=L.window.x+x*L.scale,L.window.y+y*L.scale
    end
    local g=L.settingsGeometry
    point(58+g.x+g.sliderWidth*0.75,151+g.sliderY+10)
    emit("onClientClick","left","down")
    assert(math.abs(slider.value-75)<0.01)
    emit("onClientClick","left","up")
    L.selectPage(L.actors)
    point(510,238)
    assert(L.hoveredRow()==1)
    emit("onClientKey","mouse_wheel_down",true)
    assert(L.hoveredRow()==2)
end
print("Editor tabs, preview headings, slider and list hit testing passed at four resolutions.")
