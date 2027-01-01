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
local fieldLabel
function guiCreateLabel(x,y,w,h,text)
    fieldLabel={x=x,y=y,w=w,h=h,text=text}
    return fieldLabel
end
function guiSetFont(e,font) e.font=font end
function guiLabelSetVerticalAlign(e,alignment) e.align=alignment end
function guiLabelGetTextExtent(e) return #e.text*6.5 end
guiLabelSetColor=noop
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
function guiCheckBoxGetSelected(box) return box.checked end
function guiScrollBarGetScrollPosition(e) return e.value end
function guiScrollBarSetScrollPosition(e,v) e.value=v end
dofile("modules/options.lua")
function guiGridListClear(grid) grid.count=0 end
function guiGridListAddRow(grid)
    grid.count=grid.count+1
    return grid.count-1
end
guiGridListSetItemText=noop
local images={}
function dxDrawImage(x,y,w,h,path)
    assert(w==h)
    images[#images+1]=path
end
function guiGridListGetRowCount(e) return e.count or 0 end
function guiGridListGetSelectedItem(grid) return grid.selected or -1 end
function guiGridListSetSelectedItem(grid,row) grid.selected=row end
function guiGridListGetItemText() return "Test" end
function tocolor(r,g,b) return r*65536+g*256+b end
function dxDrawText(value,x,y,x2,y2)
    assert(x>=0 and y>=0 and x2<=sw and y2<=sh and x2>x and y2>y,value)
    labels[value]={x=x,y=y}
end
function dxGetTextWidth(value) return #value*8 end
function isCursorShowing() return mx~=nil end
function guiSetEnabled(e,on) e.enabled=on end
function getCursorPosition() return mx/sw,my/sh end
function isMTAWindowActive() return false end
function getCursorAlpha() return 255 end
function setCursorAlpha(alpha) assert(alpha==255,"The editor hid the native cursor") end
local shift=false
function getKeyState(key) return shift and key=="lshift" end
local tick=1000
function getTickCount() return tick end
function getElementChildren(e) return e.children or {} end
function getElementParent(e) return e.parent end
function getElementType(e) return e.kind end
function guiGetPosition(e) return e.x,e.y end
function guiGetSize(e) return e.w,e.h end
function guiScrollPaneGetVerticalScrollPosition(e) return e.percent end
function guiScrollPaneSetVerticalScrollPosition(e,value) e.percent=value end
function guiComboBoxIsOpen(e) return e.expanded end
guiCreateMemo,guiCreateGridList=guiCreateStaticImage,guiCreateStaticImage
function guiSetAlpha(element,alpha) element.alpha=alpha end
guiSetProperty,guiMemoSetReadOnly=noop,noop
guiGridListAddColumn,guiGridListSetSortingEnabled,guiGridListSetSelectionMode=noop,noop,noop
dxDrawCircle,dxDrawRectangle,dxDrawLine,cancelEvent=noop,noop,noop,noop
DyomPlayerPreview={draw=noop,interrupt=noop}
DyomText={colour=noop}

for _,size in ipairs({{800,600},{1280,720},{2048,864},{1920,1080},{3440,1440}}) do
    sw,sh=size[1],size[2]
    handlers,tabs,labels,mx,my={},{},{}
    dofile("client/editor_layout.lua")
    local L=DyomLayout
    assert(L.scrollStep(0,0,0,false)==0)
    assert(L.scrollStep(99,600,600,false)==100)
    assert(L.scrollStep(98,1000,1000,false)<99.5)
    assert(L.scrollStep(80,500,400,false)==80)
    assert(L.scrollStep(2,300,300,true)==0)
    local toggles={{text="Snow mode",checked=false},{text="Show mission time on completion",checked=true},
        {text="Waypoint guides",checked=true}}
    L.registerSettingsControls(toggles,{text="Version 1"})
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
    L.setPickups({
        {kind="weapon",weapon=31,model=356},
        {kind="weapon",weapon=25,model=349},
        {kind="weapon",weapon=33,model=357},
        {kind="armour",weapon=28,model=1242},
    })
    for i,tab in ipairs(tabs) do
        assert(tab.x+tab.w<L.mission.x and tab.y+tab.h<L.window.h)
        if i>1 then assert(tabs[i-1].y+tabs[i-1].h<=tab.y+0.01) end
        tab.click("left","up")
        images={}
        emit("onClientRender")
        if L.selectedPage()==L.pickups then
            assert(images[1]=="client/ui/weapons/31.png")
            assert(images[2]=="client/ui/weapons/25.png")
            assert(images[3]=="client/ui/weapons/33.png")
            assert(images[4]=="client/ui/armour.png")
            L.pickupDraft=function(id)
                if id==2 then return {kind="weapon",weapon=30} end
            end
            images={}
            emit("onClientRender")
            assert(images[2]=="client/ui/weapons/30.png")
            L.pickupDraft=nil
        end
    end
    assert(L.selectedPage()==L.settings)
    assert(labels["Mission statistics"] and labels["World"] and labels["Mission timer & audio"] and not labels["Text preview"] and labels["Player preview"])
    local function point(x,y)
        mx,my=L.window.x+L.mission.x+x*L.scale,L.window.y+L.mission.y+y*L.scale
    end
    local g=L.settingsGeometry
    assert(g.second-g.first==g.third-g.second and g.right+g.menuWidth<=785)
    local reference=L.createFieldLabel(L.mission,"Mission name",11,38,244)
    assert(reference.font=="default-normal" and reference.align=="center" and reference.h==20*L.scale)
    local function checkField(text,x,y,w,h)
        local left,top,width=L.settingsField(text,x,y,w,h)
        assert(fieldLabel.font==reference.font and fieldLabel.align==reference.align)
        assert(fieldLabel.y==top*L.scale and fieldLabel.h==h*L.scale)
        local gap=left*L.scale-fieldLabel.x-guiLabelGetTextExtent(fieldLabel)
        assert(gap>=9 and gap<=14 and fieldLabel.x+fieldLabel.w<left*L.scale)
        assert(math.abs(left+width-x-w)<0.01 and width*L.scale>=75)
    end
    checkField("Weather",g.x,g.first,g.menuWidth,20)
    checkField("Hour",g.x,g.second,160,24)
    checkField("Minute",g.x+180,g.second,170,24)
    checkField("Countdown seconds",g.right,g.second,g.menuWidth,24)
    for i,control in ipairs(toggles) do
        local label=assert(labels[control.text])
        assert(control.alpha==0)
        assert(math.abs(label.x-L.window.x-L.settings.x-g.x*L.scale)<0.01)
        assert(math.abs(label.y-L.window.y-L.settings.y-(204+(i-1)*30)*L.scale)<0.01)
    end
    assert(not labels["Text size"] and not labels["Waypoint guides: On"] and not labels["Snow Mode: Off"])
    assert(not labels["Field of view (FOV)"] and not labels["Compact HUD"])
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
    for i=1,5 do
        tick=tick+10
        emit("onClientKey","mouse_wheel_down",true)
    end
    assert(L.hoveredRow()==2,"duplicate wheel events within 60 ms")
    tick=tick+10
    emit("onClientKey","mouse_wheel_down",true)
    assert(L.hoveredRow()==3)
    emit("onClientKey","mouse_wheel_up",true)
    assert(L.hoveredRow()==2,"reverse direction immediately")

    -- The right pane has long combo drop-downs. Simulate CEGUI applying
    -- its own additional scroll both before and after the custom handler.
    local k=L.scale
    local field={kind="gui-combobox",x=0,y=680*k,w=320*k,h=220*k,visible=true}
    local pane={x=407*k,y=31*k,w=376*k,h=392*k,children={field},visible=true,parent=L.actors,percent=0}
    L.actors.parent=L.window
    local panel={}
    L.registerFormScrollPane(L.actors,pane,panel)
    point(440,145)
    emit("onClientPreRender")
    local function spin(up)
        pane.percent=pane.percent+8
        emit("onClientKey",up and "mouse_wheel_up" or "mouse_wheel_down",true)
        pane.percent=pane.percent+8
        emit("onClientPreRender")
        return pane.percent*508/100
    end
    assert(math.abs(spin()-14)<0.001)
    tick=tick+10
    assert(math.abs(spin()-14)<0.001)
    tick=tick+65
    assert(math.abs(spin()-28)<0.001)
    assert(math.abs(spin(true)-19)<0.001)
    for i=1,35 do tick=tick+70; spin() end
    assert(math.abs(pane.percent*508/100-313)<0.001,"stop at the last visible field")
    pane.percent=23
    emit("onClientPreRender")
    assert(pane.percent==23,"the wheel must not override a manual scrollbar drag")
    field.expanded=true
    emit("onClientKey","mouse_wheel_up",true)
    emit("onClientPreRender")
    assert(pane.percent==23,"a combo handles its own scrolling")
    field.expanded=false
    -- Several hardware events can arrive between two slow render frames.
    -- They must share a single baseline and must never leak to a new row.
    pane.percent=0
    tick=tick+70
    emit("onClientPreRender")
    for i=1,6 do
        pane.percent=pane.percent+8
        emit("onClientKey","mouse_wheel_down",true)
        tick=tick+5
    end
    emit("onClientPreRender")
    assert(math.abs(pane.percent*508/100-14)<0.001)
    tick=tick+70
    emit("onClientKey","mouse_wheel_down",true)
    L.selectRows(L.actors,{4},4)
    pane.percent=0
    emit("onClientPreRender")
    assert(pane.percent==0)
    -- Same selection, different form height: 200 pixels must remain 200.
    pane.percent=100*200/508
    emit("onClientPreRender")
    local restore=panel.captureScroll(false)
    field.y=980*k
    restore()
    assert(math.abs(pane.percent*808/100-200)<0.001,"opening a section moved its header")
    tick=tick+80
    assert(math.abs(spin()*808/508-214)<0.001,"post-layout wheel used stale percentage")
    -- Shrink the content even with a wheel event waiting for the next frame.
    tick=tick+80
    emit("onClientKey","mouse_wheel_down",true)
    restore=panel.captureScroll(false)
    field.y=480*k
    restore()
    emit("onClientPreRender")
    assert(math.abs(pane.percent*308/100-113)<0.001,"clamp after collapse")
    pane.percent=95 -- native scrollbar drag without a pane scroll event
    emit("onClientPreRender")
    assert(math.abs(pane.percent*308/100-113)<0.001)
    restore=panel.captureScroll(true)
    field.y=680*k
    restore()
    assert(pane.percent==0,"a different entity should start at the top")
    pane.enabled=false
    tick=tick+80
    emit("onClientKey","mouse_wheel_down",true)
    emit("onClientPreRender")
    assert(pane.percent==0,"an unselected form scrolled")
    pane.enabled=true
    point(40,117)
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
    local query={text="missing"}
    L.registerSearch(L.actors,query)
    L.resetRightLists(true)
    assert(query.text=="missing" and not L.hoveredRow(),"history should preserve search")
    L.resetRightLists()
    assert(query.text=="" and L.hoveredRow()==1,"old filter hid rows in a new mission")
    L.selectRows(L.actors,{1,1,7,200},200)
    assert(table.concat(L.rowSelection(L.actors),",")=="1,7")
    assert(L.moveRowSelection("arrow_d") and L.rowSelection(L.actors)[1]==8)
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
    -- A blocked change must not move the start of the next Shift selection.
    L.beforeSelectRows=function() return false end
    assert(not L.moveRowSelection("arrow_d"))
    point(40,162)
    emit("onClientClick","left","down")
    emit("onClientClick","left","up")
    assert(objectives.selected==1 and L.hoveredRow()==3)
    L.beforeSelectRows=nil
    shift=true
    point(40,117)
    emit("onClientClick","left","down")
    emit("onClientClick","left","up")
    shift=false
    assert(table.concat(L.rowSelection(L.objectives),",")=="1,2")
    -- "Design together": the page the other player works on takes no input, the tabs do
    local wait="Ola is designing objectives."
    L.setPageBlocked(wait)
    labels={}; emit("onClientRender"); assert(labels[wait] and L.objectives.enabled==false)
    point(40,140); assert(not L.hoveredRow())
    local before=objectives.selected
    emit("onClientClick","left","down"); emit("onClientClick","left","up"); assert(objectives.selected==before)
    L.selectPage(L.actors); L.setPageBlocked()
    labels={}; emit("onClientRender"); assert(not labels[wait] and L.objectives.enabled~=false)
    L.selectPage(L.objectives); point(40,140); assert(L.hoveredRow())
    L.setVisible(false)
    assert(not L.covers(L.window.x+5,L.window.y+5,1,1))
end
print("Editor tabs, wheel input, panel reflow, selection and filters passed at five resolutions.")
