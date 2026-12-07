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
local dossier = {
    ink=tocolor(34,27,24),accent=tocolor(124,49,38),hover=tocolor(255,245,219),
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
local pickupInputs = {}
local pickupMenu
local pickupDossier = {inputX=108,firstY=24,rowGap=32,menuY=156,buttonY=194,helpY=232}
local paperLists = {}
local nativeLabels = {}
local nativeMode = false
local focusedInput, savedCursorAlpha
local textSlider
local settings
local neonInsets = {}
local iconAssets = {
    armour="client/ui/armour.png", weapon="client/ui/rifle.png", hand="client/ui/hand.png",
}

DyomLayout = {scale=scale}
local L = DyomLayout
local settingsGeometry = {x=20,menuY=52,menuWidth=326,sliderY=121,previewY=184,waypointsY=242,versionY=438}
local dossierSettings = {
    appearanceY=18, menuY=46,
    textSizeY=74, sliderY=102,
    previewTitleY=130, previewY=158,
    waypointsY=183, -- Centre the 26-unit checkbox on the 186–206 row.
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

local function contains(x,y,w,h,mx,my)
    return mx and mx>=x and mx<x+w and my>=y and my<y+h
end

local function cursor()
    if not isCursorShowing() then return end
    local x,y = getCursorPosition()
    if x then return (x*sw-left)/scale,(y*sh-top)/scale end
end

local function paintButton(item,mx,my,style)
    local x,y,w,h = item.x,item.y,item.w,item.h
    local palette = colors.buttons[style]
    local hover = contains(x,y,w,h,mx,my)
    rounded(x,y,w,h,4,palette.line)
    rounded(x+1,y+1,w-2,h-2,3,hover and (palette.hover or colors.hover) or palette.fill)
    if theme == "dossier" and item.page and style == "green" then rect(x+6,y+h-3,w-12,2,colors.accent) end
    local label = item.page and item.label or guiGetText(item.element)
    local fontSize = item.page and tabFontSize
        or math.min(1.02,(w-8)/math.max(1,dxGetTextWidth(label,1,headingFont)))
    if theme == "dossier" then fontSize = math.min(fontSize,item.page and 0.78 or 0.9) end
    textAt(label,x,y,w,h,palette.text or colors.ink,fontSize,headingFont,"center")
    return hover
end

local tabX,tabY = 62,124
local function syncTabs()
    for _, tab in ipairs(tabs) do
        guiSetText(tab.element,nativeMode and tab.label or "")
        guiSetAlpha(tab.element,nativeMode and 1 or 0)
    end
end
function L.registerTab(key,label,w,onSelect)
    local page = guiCreateStaticImage(pageX*scale,pageY*scale,785*scale,468*scale,clearImage,false,L.window)
    L[key] = page
    if not selected then selected = page end
    guiSetVisible(page,page==selected)
    local x = tabX
    tabX = tabX+w+1
    local hit = guiCreateButton(x*scale,tabY*scale,w*scale,26*scale,"",false,L.window)
    local tab = {x=x,y=tabY,w=w,h=26,label=label,page=page,element=hit,onSelect=onSelect}
    tabs[#tabs+1] = tab
    tabFontSize = nil
    syncTabs()
    addEventHandler("onClientGUIClick",hit,function(button,state)
        if button ~= "left" or (state and state ~= "up") or (L.blocked and L.blocked()) then return end
        selected = page
        for _,tab in ipairs(tabs) do guiSetVisible(tab.page,tab.page==selected) end
        syncTabs()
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
        w=w,h=h,pickupY=parent==L.pickups and y or nil,style=(label=="Place pick-up" and "green")
            or ((label=="Delete" or label=="Delete selected") and "red") or "gold",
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

function L.isNative() return nativeMode end
function L.themeName(id) return themes[id or theme] end
function L.currentTheme() return theme end
function L.selectedPage() return selected end

local list = {x=475,y=270,w=363,h=343,rowHeight=28}
local neonRightList = {x=list.x,y=213,w=list.w,h=list.y+list.h-213,rowHeight=list.rowHeight}
local nativeRightTop = 10
local nativeRightHeight = list.y+list.h-pageY-nativeRightTop
local idWidth,stageWidth,detailWidth,lastWidth = 36,68,132,99
local wideWidth = detailWidth+lastWidth
local rightColumns = {
    [L.actors]={{"ID",idWidth},{"Spawn ID",stageWidth},{"Actor",detailWidth},{"Group",lastWidth}},
    [L.vehicles]={{"ID",idWidth},{"Spawn ID",stageWidth},{"Vehicle",wideWidth}},
    [L.pickups]={{"ID",idWidth},{"Spawn ID",stageWidth},{"Pick-up",wideWidth}},
    [L.objects]={{"ID",idWidth},{"Stage",stageWidth},{"Object",wideWidth}},
    [L.objectives]={{"ID",idWidth},{"Category",stageWidth},{"Objective",detailWidth},{"Text",lastWidth}},
}

function L.registerList(page,grid,columns,paperOnly,options)
    options = options or {}
    local box = options.x and {x=pageX+options.x,y=pageY+options.y,
        w=options.w,h=options.h,rowHeight=options.rowHeight} or (theme == "neon" and neonRightList or list)
    local paper = {grid=grid,columns=columns,offset=0,paperOnly=paperOnly,box=box,
        right=not options.x,visibleRows=math.floor((box.h-30)/box.rowHeight),
        select=options.select,icon=options.icon,empty=options.empty}
    paperLists[page] = paperLists[page] or {}
    table.insert(paperLists[page],paper)
    guiSetVisible(grid,nativeMode and not paperOnly)
    return function() paper.offset = 0 end
end

function L.createRightList(page,options)
    local grid = guiCreateGridList((list.x-pageX)*scale,nativeRightTop*scale,
        list.w*scale,nativeRightHeight*scale,false,page)
    local columns = rightColumns[page]
    for _,column in ipairs(columns) do guiGridListAddColumn(grid,column[1],column[2]/list.w) end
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

function L.stylePickupInput(element,x,y,width,label,labelX)
    local nativeLabel = guiCreateLabel(labelX*scale,y*scale,(x-labelX)*scale,24*scale,label,false,L.pickups)
    guiSetVisible(nativeLabel,nativeMode)
    pickupInputs[#pickupInputs+1] = {element=element,x=x,y=y,w=width,
        label=label,labelX=labelX,nativeLabel=nativeLabel}
    guiSetAlpha(element,theme ~= "neon" and 1 or 0)
    addEventHandler("onClientGUIFocus",element,function()
        focusedInput = element
        guiSetAlpha(element,1)
    end,false)
    addEventHandler("onClientGUIBlur",element,function()
        if focusedInput == element then focusedInput = nil end
        guiSetAlpha(element,theme ~= "neon" and 1 or 0)
    end,false)
end

local function pickupInputPosition(input,index)
    if theme == "dossier" then
        return pickupDossier.inputX,pickupDossier.firstY+(index-1)*pickupDossier.rowGap
    end
    return input.x,input.y
end

local function syncPickupLayout()
    local paper = theme == "dossier"
    for index,input in ipairs(pickupInputs) do
        local x,y = pickupInputPosition(input,index)
        guiSetPosition(input.element,x*scale,y*scale,false)
    end
    for _,button in ipairs(buttons) do
        if button.parent == L.pickups then
            local y = paper and pickupDossier.buttonY or button.pickupY
            button.y = pageY+y
            guiSetPosition(button.element,(button.x-pageX)*scale,y*scale,false)
        end
    end
    if pickupMenu then
        local y = paper and pickupDossier.menuY or pickupMenu.y
        guiSetPosition(pickupMenu.element,pickupMenu.x*scale,y*scale,false)
        guiSetAlpha(pickupMenu.element,(not paper or guiComboBoxIsOpen(pickupMenu.element)) and 1 or 0)
    end
end

function L.registerPickupMenu(element,x,y,w)
    pickupMenu = {element=element,x=x,y=y,w=w}
    syncPickupLayout()
end

local function restoreCursor()
    if savedCursorAlpha then
        setCursorAlpha(savedCursorAlpha)
        savedCursorAlpha = nil
    end
end
addEventHandler("onClientResourceStop",resourceRoot,restoreCursor)

local function syncSettings()
    if not settings then return end
    local alpha = theme == "neon" and 0 or 1
    local geometry = theme == "dossier" and dossierSettings or settingsGeometry
    for _,field in ipairs(settings.labels) do
        local element,x,y,_,dossierRow = unpack(field)
        guiSetAlpha(element,alpha)
        guiSetPosition(element,x*scale,((theme == "dossier" and dossierSettings[dossierRow]) or y)*scale,false)
    end
    guiSetPosition(settings.menu,settingsGeometry.x*scale,geometry.menuY*scale,false)
    guiSetPosition(settings.waypoints,settingsGeometry.x*scale,geometry.waypointsY*scale,false)
    guiSetPosition(settings.waypointCaption,(settingsGeometry.x+15)*scale,geometry.waypointsY*scale,false)
    guiSetVisible(settings.waypointCaption,theme == "dossier")
    guiSetPosition(textSlider.element,settingsGeometry.x*scale,geometry.sliderY*scale,false)
    guiSetAlpha(settings.waypoints,alpha)
    guiSetAlpha(settings.menu,alpha)
    settings.menuOpen = nil
    L.updateWaypointGuidesCaption()
end

local function waypointGuidesCaption()
    return guiCheckBoxGetSelected(settings.waypoints) and "Waypoint guides: On" or "Waypoint guides: Off"
end

function L.updateWaypointGuidesCaption()
    local caption = waypointGuidesCaption()
    guiSetText(settings.waypoints,theme == "dossier" and "" or caption)
    guiSetText(settings.waypointCaption,caption)
end

function L.neonInset(page)
    local inset = neonInsets[page]
    return theme == "neon" and inset and inset.amount or 0
end

local function syncNeonInset(page,inset)
    local offset = L.neonInset(page)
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
    local inset = neonInsets[page]
    if inset then
        inset.positions[element] = {x*scale,y*scale}
        syncNeonInset(page,inset)
    else
        guiSetPosition(element,x*scale,y*scale,false)
    end
end

function L.registerNeonInset(page,amount,catalog)
    local inset = {positions={},amount=amount}
    for _,element in ipairs(getElementChildren(page)) do inset.positions[element] = {guiGetPosition(element,false)} end
    for _,paper in ipairs(paperLists[page] or {}) do
        if paper.grid == catalog then
            inset.catalog,inset.catalogY = paper,paper.box.y
            break
        end
    end
    neonInsets[page] = inset
    syncNeonInset(page,inset)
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
    for _,lists in pairs(paperLists) do
        for _,paper in ipairs(lists) do
            if paper.right then
                paper.box = id == "neon" and neonRightList or list
                paper.visibleRows = math.floor((paper.box.h-30)/paper.box.rowHeight)
            end
            guiSetVisible(paper.grid,enabled and not paper.paperOnly)
        end
    end
    if L.statsMemo then guiSetVisible(L.statsMemo,enabled) end
    if textSlider then guiSetVisible(textSlider.element,id ~= "neon") end
    syncSettings()
    syncPickupLayout()
    for page,inset in pairs(neonInsets) do syncNeonInset(page,inset) end
    syncTabs()
    for _, item in ipairs(buttons) do guiSetAlpha(item.element,enabled and 1 or 0) end
    for _, label in ipairs(nativeLabels) do recolorLabel(label) end
    for _, input in ipairs(pickupInputs) do
        guiSetVisible(input.nativeLabel,enabled)
        guiSetAlpha(input.element,(id ~= "neon" or focusedInput == input.element) and 1 or 0)
    end
    return true
end

function L.registerSettingsControls(menu,waypoints,waypointCaption,labels)
    settings = {menu=menu,waypoints=waypoints,waypointCaption=waypointCaption,labels=labels}
    syncSettings()
end

function L.registerTextSlider(element,x,y,w,onChange)
    textSlider = {element=element,x=pageX+x,y=pageY+y,w=w,change=onChange}
    guiSetVisible(element,theme ~= "neon")
end

function L.useNative(enabled)
    return L.setTheme(enabled and "native" or "dossier")
end

function L.createStatsMemo()
    local memo = guiCreateMemo((list.x-pageX)*scale,nativeRightTop*scale,
        list.w*scale,nativeRightHeight*scale,"",false,L.stats)
    guiMemoSetReadOnly(memo,true)
    L.statsMemo = memo
    guiSetVisible(memo,nativeMode)
    return memo
end

function L.registerStats(grid)
    L.registerList(L.stats,grid,{{"Mission statistics",335}},true)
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

local function stroke(x1,y1,x2,y2,color,lineWidth)
    dxDrawLine(left+x1*scale,top+y1*scale,left+x2*scale,top+y2*scale,color,lineWidth*scale)
end

local arc = {{1,0},{0.924,0.383},{0.707,0.707},{0.383,0.924},{0,1}}
local function neonOutline(x,y,w,h,r,color,lineWidth)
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

local function citySection(x,y,w,h,u,v,uw,vh,tint)
    dxDrawImageSection(left+x*scale,top+y*scale,w*scale,h*scale,u,v,uw,vh,"client/ui/neon-city.jpg",0,0,0,tint or white)
end

local function drawNeonFrame(title,subtitle)
    rounded(41,37,820,594,19,tocolor(255,54,164,35))
    rounded(45,41,812,586,16,tocolor(12,14,34))
    citySection(55,45,792,71,0,5,1448,307)
    rounded(53,115,406,505,11,tocolor(17,19,43))
    citySection(66,405,382,213,0,650,680,436,tocolor(127,114,165,94))
    citySection(469,119,375,495,660,289,788,797)
    for band=0,7 do
        rect(469,119+band*18,375,18,tocolor(9,11,30,152-band*19))
    end
    neonOutline(45,41,812,586,16,tocolor(255,61,163),3.7)
    neonOutline(53,115,406,505,11,tocolor(255,107,185),2)
    neonOutline(465,115,383,505,11,tocolor(255,107,185),2)
    rect(62,154,385,2,tocolor(255,90,176))
    rect(479,154,353,2,tocolor(255,90,176))
    textAt("MISSION EDITOR",51,48,800,54,white,2.2,"default-bold","center",2.5)
    stroke(372,105,530,99,tocolor(255,77,168),4)
    textAt(title:upper(),480,116,348,36,white,1.66,"default-bold","left",1.3)
    rounded(479,168,353,33,5,tocolor(206,39,125))
    textAt(subtitle,492,168,327,33,white,1.19,"default-bold","left")
end

local dragging, windowDrag
local function setSliderFromCursor(x)
    local position = math.max(0,math.min(100,(x-textSlider.x)/textSlider.w*100))
    guiScrollBarSetScrollPosition(textSlider.element,position)
    textSlider.change()
end

local function overTitle(mx,my)
    if nativeMode then return contains(nativeX,nativeY,nativeWidth,24,mx,my) end
    if theme == "neon" then return contains(48,43,806,72,mx,my) end
    return contains(58,73,385,38,mx,my)
end

addEventHandler("onClientClick",root,function(button,state)
    if button~="left" then return end
    if state=="up" then
        dragging,windowDrag = nil,nil
        return
    end
    if not guiGetVisible(L.window) or (L.blocked and L.blocked()) then return end
    local mx,my = cursor()
    if theme == "neon" and selected == L.settings and settings and guiComboBoxIsOpen(settings.menu) then return end
    if theme == "dossier" and selected == L.pickups and pickupMenu and guiComboBoxIsOpen(pickupMenu.element) then return end
    if theme == "neon" and selected == L.settings and textSlider
        and contains(textSlider.x,textSlider.y,textSlider.w,20,mx,my) then
        dragging = "textSlider"
        setSliderFromCursor(mx)
        return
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
    if dragging == "textSlider" and theme == "neon" and selected == L.settings and mx and getKeyState("mouse1") then
        setSliderFromCursor(mx)
    elseif not nativeMode and type(dragging)=="table" and my and selected==dragging.page and getKeyState("mouse1") then
        local paper=dragging.paper
        local limit,_,_,travel=paperScroll(paper)
        if travel>0 then
            local fraction=math.max(0,math.min(1,(my-dragging.offset-paper.box.y-26)/travel))
            paper.offset=math.floor(fraction*limit+0.5)
        end
    else dragging=nil end
    local geometry = theme == "dossier" and dossierSettings or settingsGeometry
    local previewY = pageY+geometry.previewY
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
        textAt("TOP SECRET",262,18,102,24,colors.accent,0.83,"default-bold","center")
        textAt("MISSION EDITOR",60,73,383,39,colors.ink,1.35,"default-bold","center",1)
        textAt(pageTitle,478,88,204,45,colors.ink,1.35,"default-bold","left")
        textAt(subtitle,479,132,197,28,colors.accent,0.98,"default-bold","left")
    end
    local hand = windowDrag ~= nil or overTitle(mx,my)
    if not tabFontSize then
        tabFontSize = 1.02
        for _,tab in ipairs(tabs) do
            tabFontSize = math.min(tabFontSize,(tab.w-8)/math.max(1,dxGetTextWidth(tab.label,1,headingFont)))
        end
    end
    for _, tab in ipairs(tabs) do
        hand = paintButton(tab,mx,my,tab.page==selected and "green" or "neutral") or hand
    end
    for _, item in ipairs(buttons) do
        if item.parent==L.window or item.parent==selected then hand = paintButton(item,mx,my,item.style) or hand end
    end
    for _,paper in ipairs(paperLists[selected] or {}) do drawPaperList(paper,mx,my) end
    if selected==L.settings then
        local x = pageX+settingsGeometry.x
        if theme == "neon" then
            if settings then
                for _,field in ipairs(settings.labels) do
                    textAt(guiGetText(field[1]),pageX+field[2],pageY+field[3],field[4],24,colors.ink,1.18,"default-bold","left")
                end
                local open = guiComboBoxIsOpen(settings.menu)
                if open ~= settings.menuOpen then
                    guiSetAlpha(settings.menu,open and 1 or 0)
                    settings.menuOpen = open
                end
                if not open then
                    local y,w = pageY+settingsGeometry.menuY,settingsGeometry.menuWidth
                    rounded(x,y,w,23,5,tocolor(147,127,190))
                    rounded(x+1,y+1,w-2,21,4,tocolor(55,46,87))
                    textAt(L.themeName(),x+12,y,w-56,23,colors.ink,1.03,"default-bold","left")
                    stroke(x+w-20,y+9,x+w-15,y+14,white,2)
                    stroke(x+w-15,y+14,x+w-10,y+9,white,2)
                end
                local checked = guiCheckBoxGetSelected(settings.waypoints)
                local y = pageY+settingsGeometry.waypointsY
                rounded(x,y+2,21,21,4,checked and tocolor(225,45,138) or colors.input)
                if checked then
                    stroke(x+4,y+12,x+9,y+17,white,2)
                    stroke(x+9,y+17,x+18,y+7,white,2)
                end
                textAt(guiGetText(settings.waypoints),x+31,y,308,26,colors.ink,1.13,"default-bold","left")
            end
            if textSlider then
                local x,y,w = textSlider.x,textSlider.y,textSlider.w
                local fill = w*guiScrollBarGetScrollPosition(textSlider.element)/100
                rounded(x,y+7,w,6,3,tocolor(114,96,164))
                if fill>=6 then rounded(x,y+7,fill,6,3,colors.accent) end
                rounded(x+fill-4,y+2,8,16,3,white)
                hand = hand or contains(x,y,w,20,mx,my)
            end
            rounded(x,previewY,345,42,5,tocolor(134,111,179))
            rounded(x+1,previewY+1,343,40,4,tocolor(52,43,86))
            textAt("Mission text preview",x+12,previewY+1,319,40,colors.ink,DyomTextScale or 1,"default-bold","left")
        else
            textAt("Mission text preview",x,previewY,345,20,colors.ink,DyomTextScale or 1,"default-bold","left")
        end
    end
    if selected==L.pickups then
        local paper = theme == "dossier"
        for index,input in ipairs(pickupInputs) do
            local labelX = pageX+input.labelX
            local x,y = pickupInputPosition(input,index)
            x,y = pageX+x,pageY+y
            textAt(input.label,labelX,y,x-labelX-8,24,colors.ink,paper and 0.95 or 1.15,headingFont,"left")
            if not paper then
                rounded(x,y,input.w,24,3,colors.input)
                if focusedInput ~= input.element then
                    local value = "[ "..guiGetText(input.element).." ]"
                    textAt(value,x+6,y,input.w-12,24,colors.ink,1.12,"sans","left")
                end
            end
        end
        if paper and pickupMenu then
            local element = pickupMenu.element
            local open = guiComboBoxIsOpen(element)
            local alpha = open and 1 or 0
            if guiGetAlpha(element) ~= alpha then guiSetAlpha(element,alpha) end
            if not open then
                local x,y,w = pageX+pickupMenu.x,pageY+pickupDossier.menuY,pickupMenu.w
                local hover = contains(x,y,w,24,mx,my)
                local palette = colors.buttons.gold
                rounded(x,y,w,24,4,palette.line)
                rounded(x+1,y+1,w-2,22,3,hover and colors.hover or palette.fill)
                local selectedItem = guiComboBoxGetSelected(element)
                local label = selectedItem >= 0 and guiComboBoxGetItemText(element,selectedItem) or guiGetText(element)
                textAt(label,x+8,y,w-35,24,colors.ink,0.9,"sans","left")
                stroke(x+w-18,y+10,x+w-14,y+14,colors.ink,1)
                stroke(x+w-14,y+14,x+w-10,y+10,colors.ink,1)
                hand = hover or hand
            end
        end
        local helpY = paper and pageY+pickupDossier.helpY or 397
        local helpSize = paper and 0.88 or 1.02
        textAt("Weapon 0 places an object.",80,helpY,350,24,colors.ink,helpSize,"sans","left")
        textAt("Edit a pick-up to change its type.",80,helpY+(paper and 20 or 25),350,23,colors.ink,helpSize,"sans","left")
    end
    if hand and mx and not isMTAWindowActive() then
        if not savedCursorAlpha then
            savedCursorAlpha = getCursorAlpha()
            setCursorAlpha(0)
        end
        image(iconAssets.hand,mx-6,my-2,25,25,true)
    else restoreCursor() end
end)


