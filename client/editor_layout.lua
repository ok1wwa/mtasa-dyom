local sw,sh = guiGetScreenSize()
local width,height = 900,675
local scale = math.min(1.2,(sw-24)/width,(sh-24)/height)
local defaultLeft,defaultTop = sw-width*scale-12,(sh-height*scale)/2
local left,top = defaultLeft,defaultTop
local pageX,pageY = 58,151
local clearImage = "client/ui/clear.png"
local tabs,buttons = {},{}
local tabFontSize
local selected
local white = tocolor(255,255,255)
local shadow = tocolor(82,61,44,55)
local headingFont = "default-bold"
local paperFonts = {
    regular="default",bold=headingFont,italic=headingFont,title=headingFont,small=headingFont,
    button=headingFont,tab=headingFont,
}

addEventHandler("onClientResourceStart",resourceRoot,function()
    local styles = {
        regular={"Regular",12},bold={"Bold",12},italic={"BoldItalic",14},
        title={"Bold",19},small={"Bold",10},button={"Bold",9},tab={"Bold",8},
    }
    for key,style in pairs(styles) do
        local pixels = math.max(5,math.floor(style[2]*scale+0.5))
        paperFonts[key] = dxCreateFont("client/ui/LiberationSerif-"..style[1]..".ttf",pixels,false,"antialiased")
            or paperFonts[key]
    end
    tabFontSize = nil
end)
local dossier = {
    ink=tocolor(61,32,17),accent=tocolor(135,36,23),hover=tocolor(255,245,219),
    selection=tocolor(152,74,46,39),rowHover=tocolor(148,102,65,25),
    track=tocolor(118,84,55,64),arrow=tocolor(127,97,68),thumb=tocolor(161,120,87),
    input=tocolor(152,116,76,45),
    buttons={
        gold={fill=tocolor(252,235,196,180),line=tocolor(107,83,56,180)},
        green={fill=tocolor(245,226,194,225),line=tocolor(124,49,38),text=tocolor(124,49,38)},
        red={fill=tocolor(239,204,176,175),line=tocolor(151,57,44),text=tocolor(124,49,38)},
        neutral={fill=tocolor(205,179,136,225),line=tocolor(138,109,74)},
    },
}
local neon = {
    ink=tocolor(246,242,255),accent=tocolor(255,107,185),hover=tocolor(83,65,130),
    selection=tocolor(221,62,151,82),rowHover=tocolor(120,98,201,58),
    track=tocolor(101,83,164,92),arrow=tocolor(70,54,112),thumb=tocolor(237,94,181),
    input=tocolor(49,44,81,240),
    buttons={
        gold={fill=tocolor(53,45,91),line=tocolor(142,121,188)},
        green={fill=tocolor(168,25,103),line=tocolor(255,136,205),hover=tocolor(192,35,125)},
        red={fill=tocolor(91,26,63),line=tocolor(220,82,140),text=tocolor(255,203,222)},
        neutral={fill=tocolor(47,40,78),line=tocolor(60,48,94)},
    },
}
local themes = {dossier="Paper dossier",neon="Neon",native="Default MTA GUI"}
local theme, colors = "dossier", dossier
local positions = {}
local formTop = 25
local paperLists = {}
local nativeLabels = {}
local nativeMode = false
local savedCursorAlpha
local textSlider
local settings
local formInsets = {}
local iconAssets = {
    armour="client/ui/armour.png", weapon="client/ui/rifle.png", hand="client/ui/hand.png",
}

DyomLayout = {scale=scale}
local L = DyomLayout
L.formTop = formTop
local settingsGeometry = {x=20,menuY=52,menuWidth=326,sliderY=121,previewY=184,waypointsY=242,versionY=438}
local neonFrame = {x=45,y=41,w=812,h=586,header=66}
local neonSettings = {
    x=20, appearanceY=62, menuY=88, menuWidth=350,
    textSizeY=145, sliderY=164, sliderWidth=295,
    previewTitleY=215, previewY=239, waypointsY=302, versionY=435,
    missionX=472, missionY=172, missionWidth=358, missionHeight=36,
}
local neonPink = tocolor(255,29,143)
local neonField = {fill=tocolor(42,33,76),line=tocolor(120,98,165),hover=tocolor(58,44,96)}
local neonMission = {fill=tocolor(30,26,63),line=tocolor(84,69,123),hover=tocolor(48,34,83)}
local dossierSettings = {
    x=79, menuY=219, menuWidth=339, sliderY=284, sliderWidth=282,
    waypointsY=357,
}
L.settingsGeometry = settingsGeometry
L.window = guiCreateStaticImage(left,top,width*scale,height*scale,clearImage,false)
local nativeX,nativeY,nativeWidth = 49,72,803
local nativeWindow = guiCreateWindow(left+nativeX*scale,top+nativeY*scale,nativeWidth*scale,552*scale,"Mission Editor",false)
guiWindowSetSizable(nativeWindow,false)
guiWindowSetMovable(nativeWindow,false)
guiSetVisible(nativeWindow,false)
guiSetVisible(L.window,false)

local function showNativeWindow(visible)
    guiSetVisible(nativeWindow,visible)
    if visible then guiMoveToBack(nativeWindow) end
end

function L.setVisible(visible)
    guiSetVisible(L.window,visible)
    showNativeWindow(visible and nativeMode)
end

local function rect(x,y,w,h,color)
    dxDrawRectangle(left+x*scale,top+y*scale,w*scale,h*scale,color)
end

local function rounded(x,y,w,h,r,color)
    rect(x,y+r,w,h-2*r,color)
    rect(x+r,y,w-2*r,r,color)
    rect(x+r,y+h-r,w-2*r,r,color)
    local centers = {{x+r,y+r,180},{x+w-r,y+r,270},{x+w-r,y+h-r,0},{x+r,y+h-r,90}}
    for _, corner in ipairs(centers) do
        dxDrawCircle(left+corner[1]*scale,top+corner[2]*scale,r*scale,corner[3],corner[3]+90,color,color,8)
    end
end

local function textAt(text,x,y,w,h,color,size,font,align,outline)
    x,y,w,h = left+x*scale,top+y*scale,w*scale,h*scale
    if outline then
        local offset = outline*scale
        dxDrawText(text,x+offset,y+offset,x+w+offset,y+h+offset,shadow,size*scale,font,align,"center",true)
    end
    dxDrawText(text,x,y,x+w,y+h,color,size*scale,font,align,"center",true)
end

local function paperFit(text,w,font,size)
    return math.min(size,w*scale/math.max(1,dxGetTextWidth(text,1,font)))
end

local function paperText(text,x,y,w,h,color,font,align,size)
    size = paperFit(text,w,font,size or 1)
    local x1,y1 = math.floor(left+x*scale+0.5),math.floor(top+y*scale+0.5)
    local x2,y2 = math.floor(left+(x+w)*scale+0.5),math.floor(top+(y+h)*scale+0.5)
    dxDrawText(text,x1,y1,x2,y2,color,size,font,align,"center",true)
end

local function contains(x,y,w,h,mx,my)
    return mx and mx>=x and mx<x+w and my>=y and my<y+h
end

local function cursor()
    if not isCursorShowing() then return end
    local x,y = getCursorPosition()
    if x then return (x*sw-left)/scale,(y*sh-top)/scale end
end

local function stroke(x1,y1,x2,y2,color,lineWidth)
    dxDrawLine(left+x1*scale,top+y1*scale,left+x2*scale,top+y2*scale,color,lineWidth*scale)
end

local arc = {{1,0},{0.924,0.383},{0.707,0.707},{0.383,0.924},{0,1}}
local function roundedOutline(x,y,w,h,r,color,lineWidth)
    stroke(x+r,y,x+w-r,y,color,lineWidth)
    stroke(x+r,y+h,x+w-r,y+h,color,lineWidth)
    stroke(x,y+r,x,y+h-r,color,lineWidth)
    stroke(x+w,y+r,x+w,y+h-r,color,lineWidth)
    local corners = {{x+r,y+r,-1,-1},{x+w-r,y+r,1,-1},{x+r,y+h-r,-1,1},{x+w-r,y+h-r,1,1}}
    for _,c in ipairs(corners) do
        for i=1,#arc-1 do
            local a,b = arc[i],arc[i+1]
            stroke(c[1]+a[1]*r*c[3],c[2]+a[2]*r*c[4],
                c[1]+b[1]*r*c[3],c[2]+b[2]*r*c[4],color,lineWidth)
        end
    end
end

local function paintControl(x,y,w,h,palette,hover)
    local fill = hover and (palette.hover or colors.hover) or palette.fill
    if theme == "dossier" then
        rounded(x,y,w,h,4,fill)
        local lineWidth = math.max(1/scale,1.1)
        local inset = lineWidth/2
        roundedOutline(x+inset,y+inset,w-lineWidth,h-lineWidth,4-inset,palette.line,lineWidth)
        return
    end
    rounded(x,y,w,h,4,palette.line)
    rounded(x+1,y+1,w-2,h-2,3,fill)
end

local function paintButton(item,mx,my,style)
    local x,y,w,h = item.x,item.y,item.w,item.h
    local palette = colors.buttons[style]
    local hover = contains(x,y,w,h,mx,my)
    paintControl(x,y,w,h,palette,hover)
    local label = item.page and item.label or guiGetText(item.element)
    if theme == "dossier" then
        local font = item.page and paperFonts.tab or paperFonts.button
        paperText(label,x+3,y,w-6,h,palette.text or colors.ink,font,"center",item.page and tabFontSize)
    else
        local size = math.min(1.02,(w-8)/math.max(1,dxGetTextWidth(label,1,headingFont)))
        textAt(label,x,y,w,h,palette.text or colors.ink,size,headingFont,"center")
    end
    return hover
end

local tabX,tabY,tabHeight = 62,124,26
local dossierTabBar = {x=69,right=441,y=143,h=23,gap=2,lineY=128}

local function layoutTabs()
    local x,gap,widthScale = tabX,1,1
    local y,h = tabY,tabHeight
    if theme == "neon" then
        x,gap = neonFrame.x+3,0
        y,h = neonFrame.y+neonFrame.header,43
    end
    if theme ~= "native" then
        local totalWidth = 0
        for _,tab in ipairs(tabs) do totalWidth = totalWidth+tab.width end
        if theme == "neon" then
            widthScale = (neonFrame.w-6)/totalWidth
        else
            x,y,h,gap = dossierTabBar.x,dossierTabBar.y,dossierTabBar.h,dossierTabBar.gap
            widthScale = math.min(1,(dossierTabBar.right-x-(#tabs-1)*gap)/totalWidth)
        end
    end
    for _,tab in ipairs(tabs) do
        tab.x,tab.y,tab.w,tab.h = x,y,tab.width*widthScale,h
        guiSetPosition(tab.element,tab.x*scale,y*scale,false)
        guiSetSize(tab.element,tab.w*scale,h*scale,false)
        x = x+tab.w+gap
    end
    tabFontSize = nil
end

local function syncTabs()
    for _, tab in ipairs(tabs) do
        guiSetText(tab.element,nativeMode and tab.label or "")
        guiSetAlpha(tab.element,nativeMode and 1 or 0)
        -- Dossier pages overlap the lower part of the tab bar. Keep the click
        -- targets above the page even when a field or the page gains focus.
        guiSetProperty(tab.element,"AlwaysOnTop",theme == "dossier" and "True" or "False")
    end
end
function L.registerTab(key,label,w,onSelect)
    local page = guiCreateStaticImage(pageX*scale,pageY*scale,785*scale,468*scale,clearImage,false,L.window)
    L[key] = page
    if not selected then selected = page end
    guiSetVisible(page,page==selected)
    local hit = guiCreateButton(tabX*scale,tabY*scale,w*scale,tabHeight*scale,"",false,L.window)
    local tab = {y=tabY,h=tabHeight,width=w,label=label,page=page,element=hit,onSelect=onSelect}
    tabs[#tabs+1] = tab
    layoutTabs()
    syncTabs()
    addEventHandler("onClientGUIClick",hit,function(button,state)
        if button ~= "left" or (state and state ~= "up") or (L.blocked and L.blocked()) then return end
        selected = page
        for _,tab in ipairs(tabs) do guiSetVisible(tab.page,tab.page==selected) end
        if tab.onSelect then tab.onSelect() end
    end,false)
    return page
end
function L.onTabSelected(page, callback)
    for _,tab in ipairs(tabs) do
        if tab.page == page then tab.onSelect = callback; return end
    end
end

for _,entry in ipairs({{"mission","Mission",41},{"player","Player",40},{"objectives","Objectives",53},
    {"actors","Actors",39},{"vehicles","Vehicles",45},{"pickups","Pick-ups",46},{"objects","Objects",43},
    {"stats","Stats",32},{"settings","Settings",40}}) do
    L.registerTab(unpack(entry))
end

function L.styleButton(element,parent,label,x,y,w,h)
    if not L.isPanel(parent) then return end
    guiSetAlpha(element,nativeMode and 1 or 0)
    buttons[#buttons+1] = {
        element=element,parent=parent,label=label,x=x+(parent==L.window and 0 or pageX),y=y+(parent==L.window and 0 or pageY),
        w=w,h=h,style=(label=="Delete" or label=="Delete selected") and "red" or "gold",
    }
end

function L.isPanel(parent)
    return parent==L.window or parent==L.mission or parent==L.actors or parent==L.vehicles
        or parent==L.pickups or parent==L.objectives or parent==L.stats or parent==L.player or parent==L.settings
        or parent==L.objects
end

local function recolorLabel(label)
    if theme == "neon" then guiLabelSetColor(label,246,242,255)
    elseif nativeMode then guiLabelSetColor(label,242,242,242)
    else guiLabelSetColor(label,46,34,25) end
end

function L.styleLabel(label)
    nativeLabels[#nativeLabels+1] = label
    recolorLabel(label)
end

function L.createFieldLabel(page,text,x,y,w,h)
    local label = guiCreateLabel(x*scale,y*scale,w*scale,h*scale,text,false,page)
    guiLabelSetVerticalAlign(label,"center")
    L.styleLabel(label)
    return label
end

function L.isNative() return nativeMode end
function L.themeName(id) return themes[id or theme] end
function L.currentTheme() return theme end
function L.selectedPage() return selected end

local list = {x=475,y=270,w=363,h=343,rowHeight=28}
local neonRightList = {x=list.x,y=213,w=list.w,h=list.y+list.h-213,rowHeight=list.rowHeight}
local nativeRightTop = formTop
local nativeRightHeight = list.y+list.h-pageY-nativeRightTop
local idWidth,stageWidth,detailWidth,lastWidth = 36,68,132,99
local wideWidth = detailWidth+lastWidth
local pickupListWidth = 310
local rightColumns = {
    [L.actors]={{"ID",idWidth},{"Spawn ID",stageWidth},{"Actor",detailWidth},{"Group",lastWidth}},
    [L.vehicles]={{"ID",idWidth},{"Spawn ID",stageWidth},{"Vehicle",wideWidth}},
    [L.pickups]={{"ID",idWidth},{"Spawn ID",stageWidth},{"Pick-up",pickupListWidth-idWidth-stageWidth-28}},
    [L.objects]={{"ID",idWidth},{"Stage",stageWidth},{"Object",wideWidth}},
    [L.objectives]={{"ID",idWidth},{"Category",stageWidth},{"Objective",detailWidth},{"Text",lastWidth}},
}

local function rightListBox(page)
    local box = theme == "neon" and neonRightList or list
    if page == L.pickups then
        return {x=box.x,y=box.y,w=pickupListWidth,h=box.h,rowHeight=box.rowHeight}
    end
    return box
end

function L.registerList(page,grid,columns,paperOnly,options)
    options = options or {}
    local box = options.x and {x=pageX+options.x,y=pageY+options.y,
        w=options.w,h=options.h,rowHeight=options.rowHeight} or rightListBox(page)
    local paper = {grid=grid,columns=columns,offset=0,paperOnly=paperOnly,box=box,
        right=not options.x,visibleRows=math.floor((box.h-30)/box.rowHeight),
        select=options.select,icon=options.icon,empty=options.empty}
    paperLists[page] = paperLists[page] or {}
    table.insert(paperLists[page],paper)
    guiSetVisible(grid,nativeMode and not paperOnly)
    return function() paper.offset = 0 end
end

function L.createRightList(page,options)
    local box = rightListBox(page)
    local grid = guiCreateGridList((box.x-pageX)*scale,nativeRightTop*scale,
        box.w*scale,nativeRightHeight*scale,false,page)
    local columns = rightColumns[page]
    for _,column in ipairs(columns) do guiGridListAddColumn(grid,column[1],column[2]/box.w) end
    guiGridListSetSortingEnabled(grid,false)
    L.registerList(page,grid,columns,false,options)
    return grid
end

local function paperAt(mx,my)
    if nativeMode then return end
    for _,paper in ipairs(paperLists[selected] or {}) do
        local b = paper.box
        if contains(b.x,b.y,b.w,b.h,mx,my) then return paper end
    end
end

local function paperScroll(paper)
    local b = paper.box
    local count = guiGridListGetRowCount(paper.grid)
    local limit = math.max(0,count-paper.visibleRows)
    paper.offset = math.min(paper.offset,limit)
    local trackHeight = b.h-52
    local thumbHeight = math.max(15,trackHeight*math.min(1,paper.visibleRows/math.max(1,count)))
    local travel = trackHeight-thumbHeight
    return limit,b.y+26+(limit>0 and travel*paper.offset/limit or 0),thumbHeight,travel
end

local rows = {}
local function selectPickup(row)
    L.pickupIndex = row >= 0 and row+1 or nil
end
local nativePickups = L.createRightList(L.pickups,{
    select=selectPickup,empty="No pick-ups placed",
    icon=function(row) return rows[row+1] and rows[row+1].kind end,
})
addEventHandler("onClientGUIClick",nativePickups,function(button,state)
    if button ~= "left" or (state and state ~= "up") then return end
    selectPickup(guiGridListGetSelectedItem(nativePickups))
end,false)
function L.setPickups(updated)
    rows = updated
    if L.pickupIndex and L.pickupIndex > #rows then L.pickupIndex = nil end
    guiGridListClear(nativePickups)
    for i,pickup in ipairs(rows) do
        local row = guiGridListAddRow(nativePickups)
        guiGridListSetItemText(nativePickups,row,1,tostring(i),false,true)
        guiGridListSetItemText(nativePickups,row,2,tostring(pickup.spawn or 0),false,true)
        guiGridListSetItemText(nativePickups,row,3,pickup.caption,false,false)
    end
    if L.pickupIndex then guiGridListSetSelectedItem(nativePickups,L.pickupIndex-1,1) end
end

local function image(path,x,y,w,h,postGUI)
    dxDrawImage(left+x*scale,top+y*scale,w*scale,h*scale,path,0,0,0,white,postGUI)
end

local function icon(kind,x,y)
    local color = tocolor(122,230,107)
    if kind == "armour" then
        image(iconAssets.armour,x,y,23,23)
    elseif kind == "weapon" then
        image(iconAssets.weapon,x-5,y,33,24)
    elseif kind == "health" then
        rect(x+3,y+8,14,4,color)
        rect(x+8,y+3,4,14,color)
    else
        rounded(x+4,y+4,12,12,2,color)
        rect(x+9,y+4,2,12,tocolor(43,83,44))
    end
end

local function restoreCursor()
    if savedCursorAlpha then
        setCursorAlpha(savedCursorAlpha)
        savedCursorAlpha = nil
    end
end
addEventHandler("onClientResourceStop",resourceRoot,restoreCursor)

local function currentSettingsGeometry()
    return theme == "neon" and neonSettings or theme == "dossier" and dossierSettings or settingsGeometry
end

local function syncSettings()
    if not settings then return end
    local paper = theme == "dossier"
    local geometry = currentSettingsGeometry()
    local x = paper and geometry.x-pageX or geometry.x
    local menuY = paper and geometry.menuY-pageY or geometry.menuY
    local waypointsY = paper and geometry.waypointsY-pageY or geometry.waypointsY
    for _,field in ipairs(settings.labels) do guiSetAlpha(field[1],nativeMode and 1 or 0) end
    guiSetVisible(settings.mission,theme == "neon")
    guiSetVisible(settings.menuButton,not nativeMode)
    guiSetPosition(settings.menuButton,x*scale,menuY*scale,false)
    guiSetSize(settings.menuButton,geometry.menuWidth*scale,(paper and 21 or 31)*scale,false)
    guiSetPosition(settings.menu,x*scale,menuY*scale,false)
    guiSetSize(settings.menu,geometry.menuWidth*scale,settings.menuHeight,false)
    guiSetPosition(settings.waypoints,x*scale,waypointsY*scale,false)
    guiSetAlpha(settings.waypoints,nativeMode and 1 or 0)
    guiSetAlpha(settings.menu,nativeMode and 1 or 0)
    settings.menuOpen = nil
    L.updateWaypointGuidesCaption()
end

local function waypointGuidesCaption()
    return guiCheckBoxGetSelected(settings.waypoints) and "Waypoint guides: On" or "Waypoint guides: Off"
end

function L.updateWaypointGuidesCaption()
    local caption = waypointGuidesCaption()
    guiSetText(settings.waypoints,theme == "dossier" and "Waypoint guides" or caption)
end

function L.formInset(page)
    local inset = formInsets[page]
    return inset and inset.amount or 0
end

local function syncFormInset(page,inset)
    local offset = L.formInset(page)
    for element,position in pairs(inset.positions) do
        guiSetPosition(element,position[1],position[2]+offset*scale,false)
    end
    for _,button in ipairs(buttons) do
        local position = inset.positions[button.element]
        if position then button.y = pageY+position[2]/scale+offset end
    end
    if inset.catalog then inset.catalog.box.y = inset.catalogY+offset end
end

function L.setFormPosition(page,element,x,y)
    local inset = formInsets[page]
    if inset then
        inset.positions[element] = {x*scale,y*scale}
        syncFormInset(page,inset)
    else
        guiSetPosition(element,x*scale,y*scale,false)
    end
end

function L.alignFormTop(page,firstY,catalog)
    local inset = {positions={},amount=formTop-firstY}
    for _,element in ipairs(getElementChildren(page)) do inset.positions[element] = {guiGetPosition(element,false)} end
    for _,paper in ipairs(paperLists[page] or {}) do
        if paper.grid == catalog then
            inset.catalog,inset.catalogY = paper,paper.box.y
            break
        end
    end
    formInsets[page] = inset
    syncFormInset(page,inset)
end

function L.setTheme(id)
    if not themes[id] then return false end
    if id ~= theme then
        positions[theme] = {left,top}
        local position = positions[id] or {defaultLeft,defaultTop}
        left,top = position[1],position[2]
        guiSetPosition(L.window,left,top,false)
        guiSetPosition(nativeWindow,left+nativeX*scale,top+nativeY*scale,false)
    end
    theme, colors = id, id == "neon" and neon or dossier
    nativeMode = id == "native"
    local enabled = nativeMode
    restoreCursor()
    showNativeWindow(enabled and guiGetVisible(L.window))
    for page,lists in pairs(paperLists) do
        for _,paper in ipairs(lists) do
            if paper.right then
                paper.box = rightListBox(page)
                paper.visibleRows = math.floor((paper.box.h-30)/paper.box.rowHeight)
            end
            guiSetVisible(paper.grid,enabled and not paper.paperOnly)
        end
    end
    if L.statsMemo then guiSetVisible(L.statsMemo,enabled) end
    if textSlider then guiSetVisible(textSlider.element,nativeMode) end
    syncSettings()
    layoutTabs()
    syncTabs()
    for _, item in ipairs(buttons) do guiSetAlpha(item.element,enabled and 1 or 0) end
    for _, label in ipairs(nativeLabels) do recolorLabel(label) end
    return true
end

function L.registerSettingsControls(menu,waypoints,labels,scaleValue,versionLabel,openMissions)
    local g = neonSettings
    local mission = guiCreateButton((g.missionX-pageX)*scale,(g.missionY-pageY)*scale,
        g.missionWidth*scale,g.missionHeight*scale,"",false,L.settings)
    guiSetAlpha(mission,0)
    addEventHandler("onClientGUIClick",mission,function(button,state)
        if button == "left" and (not state or state == "up") and not (L.blocked and L.blocked()) then
            openMissions()
        end
    end,false)
    local menuButton = guiCreateButton(g.x*scale,g.menuY*scale,g.menuWidth*scale,31*scale,"",false,L.settings)
    guiSetAlpha(menuButton,0)
    addEventHandler("onClientGUIClick",menuButton,function(button,state)
        if button == "left" and (not state or state == "up") and not (L.blocked and L.blocked()) then
            guiComboBoxSetOpen(menu,true)
        end
    end,false)
    local _,menuHeight = guiGetSize(menu,false)
    settings = {menu=menu,menuButton=menuButton,menuHeight=menuHeight,waypoints=waypoints,
        labels=labels,mission=mission,scaleValue=scaleValue,versionLabel=versionLabel}
    syncSettings()
end

function L.registerTextSlider(element,onChange)
    textSlider = {element=element,change=onChange}
    guiSetVisible(element,nativeMode)
end

function L.useNative(enabled)
    return L.setTheme(enabled and "native" or "dossier")
end

function L.createStatsMemo()
    local memo = guiCreateMemo(10*scale,formTop*scale,
        list.w*scale,list.h*scale,"",false,L.stats)
    guiMemoSetReadOnly(memo,true)
    L.statsMemo = memo
    guiSetVisible(memo,nativeMode)
    return memo
end

function L.registerStats(grid)
    L.registerList(L.stats,grid,{{"Mission statistics",335}},true,{
        x=10,y=formTop,w=list.w,h=list.h,rowHeight=list.rowHeight,
    })
end

local function drawPaperList(paper,mx,my)
    local box = paper.box
    local x,y,w,h = box.x,box.y,box.w,box.h
    if theme == "neon" then rounded(x,y,w,h,7,tocolor(13,15,37,220)) end
    local _,thumbY,thumbHeight = paperScroll(paper)
    local count = guiGridListGetRowCount(paper.grid)
    local selectedRow = guiGridListGetSelectedItem(paper.grid)
    local offsetX = x+8
    for _,column in ipairs(paper.columns) do
        textAt(column[1],offsetX,y,column[2]-8,24,colors.ink,theme == "dossier" and 0.8 or 0.86,"sans","left")
        offsetX = offsetX+column[2]
    end
    rect(x+7,y+23,w-31,1,colors.ink)
    for i=1,paper.visibleRows do
        local row = paper.offset+i-1
        if row >= count then break end
        local rowY = y+26+(i-1)*box.rowHeight
        if row == selectedRow then
            rect(x+5,rowY,w-23,box.rowHeight,colors.selection)
            rect(x+5,rowY,2,box.rowHeight,colors.accent)
        elseif contains(x+5,rowY,w-23,box.rowHeight,mx,my) then
            rect(x+5,rowY,w-23,box.rowHeight,colors.rowHover)
        end
        offsetX = x+8
        for columnIndex,column in ipairs(paper.columns) do
            local value = guiGridListGetItemText(paper.grid,row,columnIndex) or ""
            textAt(value,offsetX,rowY,column[2]-8,box.rowHeight,colors.ink,theme == "dossier" and 0.85 or 0.94,"sans","left")
            offsetX = offsetX+column[2]
        end
        local kind = paper.icon and paper.icon(row)
        if kind then icon(kind,x+8+idWidth+stageWidth-28,rowY+2) end
    end
    if count == 0 then textAt(paper.empty or "No entries",x+14,y+32,w-36,27,colors.accent,theme == "dossier" and 0.8 or 0.88,"sans","left") end
    rect(x+w-15,y+25,11,h-48,colors.track)
    rect(x+w-15,y+12,11,12,colors.arrow)
    rect(x+w-15,y+h-22,11,12,colors.arrow)
    rounded(x+w-14,thumbY,9,thumbHeight,2,colors.thumb)
    textAt("^",x+w-15,y+9,11,15,white,0.7,"default-bold","center")
    textAt("v",x+w-15,y+h-22,11,15,white,0.7,"default-bold","center")
end

local function drawNeonFrame(title,subtitle)
    local frame = neonFrame
    local x,y,w,h = frame.x,frame.y,frame.w,frame.h
    image("client/ui/neon-frame.png",x,y,w,h)
    rect(x+3,y+frame.header,w-6,43,tocolor(39,29,69))
    rect(x+3,y+frame.header,w-6,1,tocolor(111,83,147))
    textAt("MISSION EDITOR",75,y+2,720,frame.header,white,2.4,headingFont,"left")
    if selected == L.settings then
        textAt(title:upper(),78,162,352,43,white,2.05,headingFont,"left")
    else
        textAt(title:upper(),475,153,363,29,white,1.35,headingFont,"left")
        textAt(subtitle,475,184,363,24,colors.ink,1.05,headingFont,"left")
    end
end

local function paintNeonTab(tab,mx,my)
    local hover = contains(tab.x,tab.y,tab.w,tab.h,mx,my)
    local active = tab.page == selected
    if active or hover then
        rect(tab.x,tab.y+1,tab.w,tab.h-1,active and tocolor(92,30,89) or tocolor(62,45,95))
    end
    if active then rect(tab.x,tab.y+tab.h-4,tab.w,4,neonPink) end
    textAt(tab.label,tab.x,tab.y,tab.w,tab.h-3,white,1.08,headingFont,"center")
    return hover
end

local function drawNeonSettings(mx,my)
    if not settings then return false end
    local g = neonSettings
    local x = pageX+g.x
    for _,field in ipairs(settings.labels) do
        local element,_,originalY,_,row = unpack(field)
        local y = pageY+(g[row] or originalY)
        local labelX = row == "sliderY" and x+g.sliderWidth+16 or x
        local labelSize = row == "versionY" and 1.03 or 1.17
        local labelWidth = row == "sliderY" and 60 or g.menuWidth
        textAt(guiGetText(element),labelX,y,labelWidth,24,colors.ink,labelSize,headingFont,"left")
    end

    local open = guiComboBoxIsOpen(settings.menu)
    if open ~= settings.menuOpen then
        guiSetAlpha(settings.menu,open and 1 or 0)
        guiSetVisible(settings.menuButton,not open)
        settings.menuOpen = open
    end
    local menuY = pageY+g.menuY
    local overMenu = contains(x,menuY,g.menuWidth,31,mx,my)
    if not open then
        paintControl(x,menuY,g.menuWidth,31,neonField,overMenu)
        textAt(L.themeName(),x+14,menuY,g.menuWidth-48,31,colors.ink,1.13,headingFont,"left")
        local arrowX = x+g.menuWidth-23
        stroke(arrowX-5,menuY+13,arrowX,menuY+18,white,2)
        stroke(arrowX,menuY+18,arrowX+5,menuY+13,white,2)
    end

    local sliderY = pageY+g.sliderY
    local fill = g.sliderWidth*guiScrollBarGetScrollPosition(textSlider.element)/100
    rounded(x,sliderY+9,g.sliderWidth,6,3,tocolor(114,91,168))
    if fill>=6 then rounded(x,sliderY+9,fill,6,3,tocolor(250,79,176)) end
    rounded(x+fill-5,sliderY+2,10,20,4,white)

    local previewY = pageY+g.previewY
    paintControl(x,previewY,g.menuWidth,43,neonField,false)
    textAt("Mission text preview",x+14,previewY,g.menuWidth-28,43,colors.ink,DyomTextScale or 1,headingFont,"left")

    local switchY = pageY+g.waypointsY
    local checked = guiCheckBoxGetSelected(settings.waypoints)
    rounded(x,switchY+2,44,22,11,checked and neonPink or neonField.fill)
    rounded(x+(checked and 25 or 3),switchY+5,16,16,8,white)
    textAt(waypointGuidesCaption(),x+58,switchY,292,26,colors.ink,1.15,headingFont,"left")

    local overMission = contains(g.missionX,g.missionY,g.missionWidth,g.missionHeight,mx,my)
    paintControl(g.missionX,g.missionY,g.missionWidth,g.missionHeight,neonMission,overMission)
    textAt("Mission file",g.missionX+15,g.missionY,g.missionWidth-48,g.missionHeight,
        colors.ink,1.26,headingFont,"left")
    local arrowX,arrowY = g.missionX+g.missionWidth-21,g.missionY+g.missionHeight/2
    stroke(arrowX,arrowY-6,arrowX+6,arrowY,white,2)
    stroke(arrowX+6,arrowY,arrowX,arrowY+6,white,2)
    return not open and (overMenu or overMission or contains(x,sliderY,g.sliderWidth,24,mx,my)
        or contains(x,switchY,355,26,mx,my))
end

local dragging, windowDrag
local function sliderBounds()
    if theme == "dossier" then
        return dossierSettings.x+7,dossierSettings.sliderY,dossierSettings.sliderWidth
    end
    return pageX+neonSettings.x,pageY+neonSettings.sliderY,neonSettings.sliderWidth
end

local function setSliderFromCursor(mx)
    local x,_,w = sliderBounds()
    local position = math.max(0,math.min(100,(mx-x)/w*100))
    guiScrollBarSetScrollPosition(textSlider.element,position)
    textSlider.change()
end

local function drawDossierSettings(mx,my)
    local x,y,w = dossierSettings.x,dossierSettings.menuY,dossierSettings.menuWidth
    local regular,bold = paperFonts.regular,paperFonts.bold
    local ink = dossier.ink
    local open = guiComboBoxIsOpen(settings.menu)
    if open ~= settings.menuOpen then
        guiSetAlpha(settings.menu,open and 1 or 0)
        guiSetVisible(settings.menuButton,not open)
        settings.menuOpen = open
    end

    paperText("Interface appearance",x,184,w,27,ink,bold,"left")
    if not open then
        local hover = contains(x,y,w,21,mx,my)
        rounded(x,y,w,21,4,hover and dossier.hover or tocolor(239,223,193,245))
        roundedOutline(x,y,w,21,4,ink,1.2)
        paperText(L.themeName(),x+9,y,w-35,21,ink,regular,"left")
        for i=0,3 do
            stroke(x+w-16+i,y+8+i,x+w-8-i,y+8+i,ink,1.1)
        end
    end

    local sx,sy,sw = sliderBounds()
    local thumb = sx+sw*guiScrollBarGetScrollPosition(textSlider.element)/100
    local hover = contains(sx-6,sy,sw+12,20,mx,my)
    paperText("Text size",x,252,w,27,ink,bold,"left")
    stroke(sx,sy+10,sx+sw,sy+10,ink,1.8)
    dxDrawCircle(left+thumb*scale,top+(sy+10)*scale,8*scale,0,360,dossier.hover,dossier.hover,24)
    local color = hover and dossier.accent or ink
    dxDrawCircle(left+thumb*scale,top+(sy+10)*scale,7*scale,0,360,color,color,24)
    paperText(guiGetText(settings.scaleValue),x+w-48,sy,48,20,ink,regular,"right")

    y = dossierSettings.waypointsY
    paperText("Gameplay guides",x,326,w,26,ink,bold,"left")
    roundedOutline(x+2,y+3,15,15,2,ink,1.2)
    if guiCheckBoxGetSelected(settings.waypoints) then
        stroke(x+5,y+10,x+8,y+14,ink,1.8)
        stroke(x+8,y+14,x+14,y+6,ink,1.8)
    end
    paperText(guiGetText(settings.waypoints),x+27,y,w-27,22,ink,regular,"left")
    paperText(guiGetText(settings.versionLabel),x,589,w,20,ink,regular,"left")

    local textScale = DyomTextScale or 1
    paperText("TEXT PREVIEW",495,258,335,25,ink,bold,"left")
    paperText("A Quiet Arrival",495,284,333,36,ink,paperFonts.italic,"left",textScale)
    paperText("Meet your contact near the old garage.",495,326,333,44,ink,regular,"left",textScale)
    stroke(495,376,828,376,dossier.buttons.gold.line,1)
    paperText("OBJECTIVE",495,381,335,25,ink,bold,"left")
    paperText("Reach the marked location.",495,407,333,32,ink,regular,"left",textScale)

    return hover or contains(x,y,w,26,mx,my)
end

local function overTitle(mx,my)
    if nativeMode then return contains(nativeX,nativeY,nativeWidth,24,mx,my) end
    if theme == "neon" then return contains(neonFrame.x,neonFrame.y,neonFrame.w,neonFrame.header,mx,my) end
    return contains(69,88,372,40,mx,my)
end

addEventHandler("onClientClick",root,function(button,state)
    if button~="left" then return end
    if state=="up" then
        dragging,windowDrag = nil,nil
        return
    end
    if not guiGetVisible(L.window) or (L.blocked and L.blocked()) then return end
    local mx,my = cursor()
    if not nativeMode and selected == L.settings then
        if settings and guiComboBoxIsOpen(settings.menu) then return end
        local x,y,w = sliderBounds()
        local hit = theme == "dossier" and contains(x-6,y,w+12,20,mx,my)
            or theme == "neon" and contains(x,y,w,24,mx,my)
        if textSlider and hit then
            dragging = "textSlider"
            setSliderFromCursor(mx)
            return
        end
    end
    if overTitle(mx,my) then
        windowDrag = {x=mx*scale,y=my*scale}
        return
    end
    local paper = paperAt(mx,my)
    if paper then
        local box = paper.box
        local count = guiGridListGetRowCount(paper.grid)
        local limit,thumbY,thumbHeight = paperScroll(paper)
        if mx>=box.x+box.w-17 then
            if my<box.y+26 then paper.offset=math.max(0,paper.offset-1)
            elseif my>=box.y+box.h-25 then paper.offset=math.min(limit,paper.offset+1)
            elseif my>=thumbY and my<thumbY+thumbHeight then
                dragging={paper=paper,page=selected,offset=my-thumbY}
            elseif my<thumbY then paper.offset=math.max(0,paper.offset-paper.visibleRows)
            else paper.offset=math.min(limit,paper.offset+paper.visibleRows) end
        elseif my>=box.y+26 then
            local row=paper.offset+math.floor((my-box.y-26)/box.rowHeight)
            if row<count and row<paper.offset+paper.visibleRows then
                guiGridListSetSelectedItem(paper.grid,row,1)
                if paper.select then paper.select(row) end
            end
        end
        return
    end
end)

addEventHandler("onClientKey",root,function(key,down)
    if not down or nativeMode or (key~="mouse_wheel_up" and key~="mouse_wheel_down")
        or not guiGetVisible(L.window) or (L.blocked and L.blocked()) then return end
    local mx,my=cursor()
    local paper=paperAt(mx,my)
    if paper then
        local limit=paperScroll(paper)
        paper.offset=math.max(0,math.min(limit,paper.offset+(key=="mouse_wheel_up" and -1 or 1)))
        cancelEvent()
        return
    end
end)

addEventHandler("onClientRender",root,function()
    if not guiGetVisible(L.window) then
        dragging,windowDrag = nil,nil
        restoreCursor()
        return
    end
    local mx,my
    if not (L.blocked and L.blocked()) then mx,my = cursor() end
    if windowDrag and mx and getKeyState("mouse1") then
        left = math.max(0,math.min(sw-width*scale,left+mx*scale-windowDrag.x))
        top = math.max(0,math.min(sh-height*scale,top+my*scale-windowDrag.y))
        guiSetPosition(L.window,left,top,false)
        guiSetPosition(nativeWindow,left+nativeX*scale,top+nativeY*scale,false)
        mx,my = cursor()
    else windowDrag = nil end
    if dragging == "textSlider" and not nativeMode and selected == L.settings and mx and getKeyState("mouse1") then
        setSliderFromCursor(mx)
    elseif not nativeMode and type(dragging)=="table" and my and selected==dragging.page and getKeyState("mouse1") then
        local paper=dragging.paper
        local limit,_,_,travel=paperScroll(paper)
        if travel>0 then
            local fraction=math.max(0,math.min(1,(my-dragging.offset-paper.box.y-26)/travel))
            paper.offset=math.floor(fraction*limit+0.5)
        end
    else dragging=nil end
    local previewY = pageY+settingsGeometry.previewY
    if nativeMode then
        if not (L.blocked and L.blocked()) then
            for _,tab in ipairs(tabs) do
                if tab.page == selected then
                    dxDrawRectangle(left+(tab.x+5)*scale,top+(tab.y+tab.h-3)*scale,
                        (tab.w-10)*scale,2*scale,tocolor(139,160,225),true)
                    break
                end
            end
        end
        if selected==L.settings then
            dxDrawText("Mission text preview",left+78*scale,top+previewY*scale,left+434*scale,top+(previewY+42)*scale,
                white,(DyomTextScale or 1)*scale,"default-bold","left","center",false,false,true)
        end
        return
    end
    local pageTitle = "Mission notes"
    for _, tab in ipairs(tabs) do if tab.page == selected then pageTitle = tab.label end end
    local subtitle = selected==L.pickups and "Pick-up list" or selected==L.objects and "Placed objects" or "Mission file"
    if theme == "neon" then
        drawNeonFrame(pageTitle,subtitle)
    else
        image("client/ui/dossier-clear.png",0,0,width,height)
        stroke(dossierTabBar.x,dossierTabBar.lineY,dossierTabBar.right,dossierTabBar.lineY,dossier.buttons.gold.line,1.4)
        paperText("TOP SECRET",268,16,94,27,colors.accent,paperFonts.small,"center")
        paperText("MISSION EDITOR",71,88,370,36,colors.ink,paperFonts.title,"left")
        if selected == L.settings then
            paperText("MISSION FILE",486,100,191,36,colors.accent,paperFonts.title,"left")
            stroke(484,140,677,140,colors.accent,1.4)
        else
            paperText(pageTitle,478,88,197,45,colors.ink,paperFonts.title,"left")
            paperText(subtitle,479,132,197,28,colors.accent,paperFonts.bold,"left")
        end
    end
    local hand = windowDrag ~= nil or overTitle(mx,my)
    if theme == "dossier" and not tabFontSize then
        tabFontSize = 1
        for _,tab in ipairs(tabs) do
            tabFontSize = paperFit(tab.label,tab.w-6,paperFonts.tab,tabFontSize)
        end
    end
    for _, tab in ipairs(tabs) do
        if theme == "neon" then
            hand = paintNeonTab(tab,mx,my) or hand
        else
            hand = paintButton(tab,mx,my,tab.page==selected and "green" or "neutral") or hand
        end
    end
    for _, item in ipairs(buttons) do
        if item.parent==L.window or item.parent==selected then hand = paintButton(item,mx,my,item.style) or hand end
    end
    for _,paper in ipairs(paperLists[selected] or {}) do drawPaperList(paper,mx,my) end
    if selected==L.settings then
        if theme == "neon" then
            hand = drawNeonSettings(mx,my) or hand
        elseif settings then
            hand = drawDossierSettings(mx,my) or hand
        end
    end
    if hand and mx and not isMTAWindowActive() then
        if not savedCursorAlpha then
            savedCursorAlpha = getCursorAlpha()
            setCursorAlpha(0)
        end
        image(iconAssets.hand,mx-6,my-2,25,25,true)
    else restoreCursor() end
end)


