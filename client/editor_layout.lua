local sw,sh = guiGetScreenSize()
-- Keep the page coordinate system stable when the frame is resized or dragged.
local frame = {x=-76,y=100,w=933,h=531,header=42}
local scale = math.min(1.15*1.05*math.min(0.86,math.max(0.76,sh/1100)),(sw-24)/frame.w,(sh-24)/frame.h)
local left = sw-(frame.x+frame.w)*scale-16
local top = (sh-frame.h*scale)/2-frame.y*scale
local pageX,pageY = 58,151
local clearImage = "client/ui/clear.png"
local tabs,buttons = {},{}
local selected
local white = tocolor(255,255,255)
local headingFont = "default-bold"
local colors = {
    ink=tocolor(236,240,251), accent=tocolor(143,178,255), muted=tocolor(173,184,207),
    hover=tocolor(53,66,100), selection=tocolor(43,68,153), rowHover=tocolor(37,47,72),
    track=tocolor(35,42,60), arrow=tocolor(50,61,83), thumb=tocolor(109,131,183),
    panel=tocolor(30,34,47), field=tocolor(17,19,28), line=tocolor(56,66,88),
    blue=tocolor(81,118,255),
    buttons={
        secondary={fill=tocolor(37,44,61),line=tocolor(66,77,101)},
        primary={fill=tocolor(54,85,207),line=tocolor(96,129,255),hover=tocolor(70,105,237)},
        danger={fill=tocolor(65,35,48),line=tocolor(126,65,84),text=tocolor(255,193,201),hover=tocolor(98,43,61)},
        disabled={fill=tocolor(30,35,49),line=tocolor(43,51,69),text=tocolor(138,148,169)},
    },
}
local formTop = 25
local pageLists, rightLists = {}, {}
local popup, lastClick
local clickRow
local missionSummary
local clickShield = guiCreateStaticImage(0,0,1,1,clearImage,false)
guiSetVisible(clickShield,false)
guiSetProperty(clickShield,"AlwaysOnTop","True")
local settings
local formInsets = {}
local formScrollPanes = {}
local wheel = {}
local function wheelStep(target,up)
    local now=getTickCount()
    if wheel.target==target and wheel.up==up and (now-wheel.at)%4294967296<60 then return false end
    wheel.target,wheel.up,wheel.at=target,up,now
    return true
end
local iconAssets = {
    armour="client/ui/armour.png", weapon="client/ui/rifle.png",
}

DyomLayout = {scale=scale}
local L = DyomLayout
L.formTop = formTop
local settingsGeometry = {x=20,right=417,menuWidth=350,first=56,second=100,third=144,toggleY=204,toggleStep=30,versionY=432}
L.settingsGeometry = settingsGeometry
L.window = guiCreateStaticImage(left+frame.x*scale,top+frame.y*scale,frame.w*scale,frame.h*scale,clearImage,false)
guiSetVisible(L.window,false)

-- Keep native window dragging and focus, with the same panel and accent as the editor.
function L.styleWindow(window)
    guiWindowSetSizable(window,false)
    local w,h = guiGetSize(window,false)
    local function strip(y,height,colour)
        local panel = guiCreateStaticImage(4,y,w-8,height,"client/ui/panel.png",false,window)
        guiSetProperty(panel,"ImageColours",("tl:%s tr:%s bl:%s br:%s"):format(colour,colour,colour,colour))
        guiSetEnabled(panel,false)
    end
    strip(23,h-27,"FF191E2C")
    strip(21,2,"FF5176FF")
end

function L.closeRowMenu()
    popup = nil
    guiSetVisible(clickShield,false)
end

-- Classic DYOM menu (client/classic_menu.lua): the editor window stays "visible" for every check in the
-- editor, but it sits off screen, is not drawn and takes no clicks; the classic menu is drawn instead.
L.classic = false
function L.setClassic(on)
    on = on and true or false
    if on == L.classic then return end
    L.classic = on
    wheel = {}
    L.closeRowMenu()
    lastClick = nil
    if on then
        guiSetPosition(L.window,-20000,-20000,false)
        guiSetAlpha(L.window,0)
        guiSetEnabled(L.window,false) -- no hidden edit box keeps the keyboard
        if DyomPlayerPreview then DyomPlayerPreview.interrupt() end
    else
        guiSetPosition(L.window,left+frame.x*scale,top+frame.y*scale,false)
        guiSetAlpha(L.window,1)
        guiSetEnabled(L.window,true)
    end
end

function L.setVisible(visible)
    if not visible then
        wheel = {}
        L.closeRowMenu()
        lastClick = nil
        if DyomPlayerPreview then DyomPlayerPreview.interrupt() end
    end
    guiSetVisible(L.window,visible)
end

local function rect(x,y,w,h,color,postGUI)
    dxDrawRectangle(left+x*scale,top+y*scale,w*scale,h*scale,color,postGUI or false)
end

local function rounded(x,y,w,h,r,color,postGUI)
    rect(x,y+r,w,h-2*r,color,postGUI)
    rect(x+r,y,w-2*r,r,color,postGUI)
    rect(x+r,y+h-r,w-2*r,r,color,postGUI)
    local centers = {{x+r,y+r,180},{x+w-r,y+r,270},{x+w-r,y+h-r,0},{x+r,y+h-r,90}}
    for _, corner in ipairs(centers) do
        dxDrawCircle(left+corner[1]*scale,top+corner[2]*scale,r*scale,corner[3],corner[3]+90,color,color,8,1,postGUI or false)
    end
end

local function textAt(text,x,y,w,h,color,size,font,align)
    x,y,w,h = left+x*scale,top+y*scale,w*scale,h*scale
    dxDrawText(text,x,y,x+w,y+h,color,size*scale,font,align,"center",true)
end

local function contains(x,y,w,h,mx,my)
    return mx and mx>=x and mx<x+w and my>=y and my<y+h
end

-- "Design together" (client/design.lua): the page the other player is working on is shown, but takes no input
local pageBlocked
function L.setPageBlocked(text)
    if pageBlocked and (not text or pageBlocked.page ~= selected) then
        guiSetEnabled(pageBlocked.page,true)
        pageBlocked = nil
    end
    if text and not L.classic then
        if not pageBlocked then
            pageBlocked = {page=selected}
            guiSetEnabled(selected,false)
            L.closeRowMenu()
        end
        pageBlocked.text = text
    end
end

local function cursor()
    if L.classic or not isCursorShowing() then return end
    local x,y = getCursorPosition()
    if not x then return end
    x,y = (x*sw-left)/scale,(y*sh-top)/scale
    if pageBlocked and pageBlocked.page == selected and contains(58,151,788,468,x,y) then return end
    return x,y
end

local function stroke(x1,y1,x2,y2,color,lineWidth)
    dxDrawLine(left+x1*scale,top+y1*scale,left+x2*scale,top+y2*scale,color,lineWidth*scale)
end

local function paintControl(x,y,w,h,palette,hover)
    local fill = hover and (palette.hover or colors.hover) or palette.fill
    rounded(x,y,w,h,4,palette.line)
    rounded(x+1,y+1,w-2,h-2,3,fill)
end

local function paintButton(item,mx,my,style)
    local x,y,w,h = item.x,item.y,item.w,item.h
    local enabled = guiGetEnabled(item.element)
    local palette = colors.buttons[enabled and style or "disabled"]
    local hover = enabled and contains(x,y,w,h,mx,my)
    if hover and dyomHover then dyomHover(item.element) end
    paintControl(x,y,w,h,palette,hover)
    local label = guiGetText(item.element)
    local size = math.min(1.02,(w-8)/math.max(1,dxGetTextWidth(label,1,headingFont)))
    local textX = label=="Workshop" and x+1 or x
    textAt(label,textX,y,w,h,palette.text or colors.ink,size,headingFont,"center")
end

local tabX,tabY,tabHeight = frame.x+6,157,37
function L.registerTab(key,label,icon,onSelect)
    local page = guiCreateStaticImage((pageX-frame.x)*scale,(pageY-frame.y)*scale,785*scale,468*scale,clearImage,false,L.window)
    L[key] = page
    if not selected then selected = page end
    guiSetVisible(page,page==selected)
    local y,w = tabY+#tabs*43,114
    local hit = guiCreateButton((tabX-frame.x)*scale,(y-frame.y)*scale,w*scale,tabHeight*scale,"",false,L.window)
    guiSetAlpha(hit,0)
    tabs[#tabs+1] = {x=tabX,y=y,w=w,h=tabHeight,label=label,icon=icon,page=page,element=hit,onSelect=onSelect}
    addEventHandler("onClientGUIClick",hit,function(button,state)
        if button ~= "left" or (state and state ~= "up") or (L.blocked and L.blocked()) then return end
        L.selectPage(page)
    end,false)
    return page
end
function L.selectPage(page)
    if page~=selected and L.beforeSelectPage and not L.beforeSelectPage(selected,page) then return false end
    L.closeRowMenu()
    lastClick = nil
    if selected == L.player and page ~= selected and DyomPlayerPreview then DyomPlayerPreview.interrupt() end
    if selected ~= page then wheel = {} end
    selected = page
    for _,tab in ipairs(tabs) do
        guiSetVisible(tab.page,tab.page==selected)
        if tab.page == selected and tab.onSelect then tab.onSelect() end
    end
end
function L.onTabSelected(page, callback)
    for _,tab in ipairs(tabs) do
        if tab.page == page then tab.onSelect = callback; return end
    end
end

-- Small line icons in a 16 by 16 grid.
for _,entry in ipairs({
    {"mission","Mission",{2,3,14,3,14,13,2,13,2,3,8,9,14,3}},
    {"player","Player",{2,15,3,11,8,9,5,6,5,3,8,1,11,3,11,6,8,9,13,11,14,15,2,15}},
    {"objectives","Objectives",{3,15,3,2,13,2,11,5,13,8,3,8}},
    {"actors","Actors",{1,14,2,10,5,9,3,6,5,3,7,6,5,9,8,11,11,9,9,6,11,3,13,6,11,9,14,10,15,14,1,14}},
    {"vehicles","Vehicles",{2,14,2,8,4,3,12,3,14,8,2,8,2,12,14,12,14,8,14,14}},
    {"pickups","Pick-ups",{8,1,15,5,8,9,1,5,8,1,15,5,15,12,8,16,8,9,8,16,1,12,1,5}},
    {"objects","Objects",{1,4,15,4,15,7,1,7,1,4,1,7,2,7,2,14,14,14,14,7,8,7,8,10}},
    {"settings","Settings",{1,4,15,4,11,4,11,1,11,7,11,4,15,4,15,12,1,12,5,12,5,9,5,15}},
}) do L.registerTab(unpack(entry)) end

local primary = {["Browse objects"]=true,["Browse pick-ups"]=true,["Add actor"]=true,["Browse vehicles"]=true,["Apply changes"]=true,["Play mission"]=true,["Save mission (Ctrl+S)"]=true,["Starting point"]=true,
    ["Place actor"]=true,["Place vehicle"]=true,["Place pick-up"]=true,["Add objective..."]=true,["Place object"]=true}
function L.styleButton(element,parent,label,x,y,w,h)
    if not L.isPanel(parent) then return end
    guiSetAlpha(element,0)
    buttons[#buttons+1] = {
        element=element,parent=parent,label=label,x=x+(parent==L.window and 0 or pageX),y=y+(parent==L.window and 0 or pageY),
        w=w,h=h,style=primary[label] and "primary" or label:find("^Delete") and "danger" or "secondary",
    }
end

function L.setButtonActive(element,active)
    for _,item in ipairs(buttons) do
        if item.element==element then item.style=active and "primary" or "secondary"; return end
    end
end

function L.isPanel(parent)
    return parent==L.window or parent==L.mission or parent==L.actors or parent==L.vehicles
        or parent==L.pickups or parent==L.objectives or parent==L.player or parent==L.settings
        or parent==L.objects
end
-- The underlying edit owns keyboard focus, selection and clipboard handling.
local inputs = {}
function L.styleInput(element,page,placeholder)
    local input = {element=element,page=page,placeholder=placeholder}
    inputs[#inputs+1] = input
    guiSetAlpha(element,0)
    addEventHandler("onClientGUIFocus",element,function()
        input.focused = true
        guiSetAlpha(element,1)
    end,false)
    addEventHandler("onClientGUIBlur",element,function()
        input.focused = false
        guiSetAlpha(element,0)
    end,false)
end

local function drawInputs(mx,my)
    for _,input in ipairs(inputs) do
        local e = input.element
        if input.page==selected and not input.focused and guiGetVisible(e) then
            local x,y = guiGetPosition(e,false)
            local w,h = guiGetSize(e,false)
            x,y,w,h = pageX+x/scale,pageY+y/scale,w/scale,h/scale
            local enabled = guiGetEnabled(e)
            local hover = enabled and contains(x,y,w,h,mx,my)
            rounded(x,y,w,h,4,hover and colors.blue or colors.line)
            rounded(x+1,y+1,w-2,h-2,3,colors.field)
            local value = guiGetText(e)
            textAt(value=="" and input.placeholder or value,x+5,y,w-10,h,
                enabled and value~="" and colors.ink or colors.muted,1,"default","left")
        end
    end
end

function L.styleLabel(label,font)
    guiLabelSetColor(label,218,226,245)
    guiSetFont(label,font or "default-small")
end
function L.createFieldLabel(page,text,x,y,w,h)
    local label = guiCreateLabel(x*scale,y*scale,w*scale,(h or 20)*scale,text,false,page)
    guiLabelSetVerticalAlign(label,"center")
    L.styleLabel(label,"default-normal")
    return label
end

-- Native GUI fonts have a fixed pixel size even when the editor is scaled.
function L.settingsField(text,x,y,w,h)
    local label = L.createFieldLabel(L.settings,text,x,y,w,h)
    local width = math.ceil(guiLabelGetTextExtent(label))
    guiSetSize(label,width+2,h*scale,false)
    local offset = width/scale+12
    return x+offset,y,w-offset
end

function L.selectedPage() return selected end
function L.covers(x,y,halfWidth,halfHeight)
    return not L.classic and guiGetVisible(L.window) and x+halfWidth>left+frame.x*scale and x-halfWidth<left+(frame.x+frame.w)*scale
        and y+halfHeight>top+frame.y*scale and y-halfHeight<top+(frame.y+frame.h)*scale
end
local list = {x=68,y=230,w=370,h=382,rowHeight=26}
local idWidth,stageWidth,detailWidth,lastWidth = 36,68,132,99
local wideWidth = detailWidth+lastWidth
local rightColumns = {
    [L.actors]={{"ID",36},{"Stage",58},{"Name",100},{"Skin",53},{"Group",94}},
    [L.vehicles]={{"ID",36},{"Stage",58},{"Name",125},{"Model",122}},
    [L.pickups]={{"ID",idWidth},{"Stage",stageWidth},{"Pick-up",wideWidth}},
    [L.objects]={{"ID",idWidth},{"Stage",stageWidth},{"Object",wideWidth}},
    [L.objectives]={{"ID",idWidth},{"Category",stageWidth},{"Objective",detailWidth},{"Text",lastWidth}},
}
function L.registerList(page,grid,columns,options)
    options = options or {}
    local box = options.x and {x=pageX+options.x,y=pageY+options.y,
        w=options.w,h=options.h,rowHeight=options.rowHeight} or list
    local paper = {grid=grid,page=page,columns=columns,offset=0,box=box,
        right=not options.x,visibleRows=math.floor((box.h-(options.x and 30 or 45))/box.rowHeight),
        select=options.select,icon=options.icon,draft=options.draft,empty=options.empty,noScrollbar=options.noScrollbar,multi={}}
    pageLists[page] = pageLists[page] or {}
    table.insert(pageLists[page],paper)
    if paper.right then rightLists[page] = paper end
    guiSetVisible(grid,false)
    return function() paper.offset = 0 end
end

function L.createRightList(page,options)
    local grid = guiCreateGridList((list.x-pageX)*scale,(list.y-pageY)*scale,
        list.w*scale,list.h*scale,false,page)
    local columns = rightColumns[page]
    for _,column in ipairs(columns) do guiGridListAddColumn(grid,column[1],column[2]/list.w) end
    guiGridListSetSortingEnabled(grid,false)
    L.registerList(page,grid,columns,options)
    guiGridListSetSelectionMode(grid,1) -- CEGUI RowMultiple
    return grid
end

local function paperAt(mx,my)
    if selected==L.player and L.dressing then return end
    for _,paper in ipairs(pageLists[selected] or {}) do
        local b = paper.box
        if contains(b.x,b.y,b.w,b.h,mx,my) then return paper end
    end
end

-- Keep selection and editing keyed by mission ID, never by filtered row number.
local function visibleCount(paper)
    return paper.ids and #paper.ids or guiGridListGetRowCount(paper.grid)
end

local searches={}
function L.registerSearch(page,field)
    searches[page]=field
end

function L.clearSearch(page)
    local field=searches[page]
    if field and guiGetText(field)~="" then guiSetText(field,"") end
    -- GUI changes can be delivered after the explicit selection, so also
    -- clear the index immediately when opening a different document.
    if rightLists[page] then L.filterRows(page,nil,false) end
end

function L.filterRows(page,ids,reset)
    local paper = rightLists[page]
    paper.ids,paper.index = ids,nil
    if ids then
        paper.index = {}
        for i,id in ipairs(ids) do paper.index[id]=i end
    end
    if reset then
        wheel = {}
        paper.offset,paper.anchor,lastClick = 0,nil,nil
        L.selectRows(page,{})
    end
end

function L.selectAllVisible(page,primary)
    local paper = rightLists[page]
    local ids = {}
    for i=1,visibleCount(paper) do ids[i]=paper.ids and paper.ids[i] or i end
    L.selectRows(page,ids,primary)
end

local function paperScroll(paper)
    local b = paper.box
    local count = visibleCount(paper)
    local limit = math.max(0,count-paper.visibleRows)
    paper.offset = math.min(paper.offset,limit)
    local trackHeight = b.h-52
    local thumbHeight = math.max(15,trackHeight*math.min(1,paper.visibleRows/math.max(1,count)))
    local travel = trackHeight-thumbHeight
    return limit,b.y+26+(limit>0 and travel*paper.offset/limit or 0),thumbHeight,travel
end

local function rowArea(paper,mx,my)
    local box = paper.box
    return contains(box.x+5,box.y+26,box.w-23,paper.visibleRows*box.rowHeight,mx,my)
end

local function rowAt(paper,mx,my)
    if not rowArea(paper,mx,my) then return end
    local box = paper.box
    paperScroll(paper)
    local row = paper.offset+math.floor((my-box.y-26)/box.rowHeight)+1
    if row <= visibleCount(paper) then return paper.ids and paper.ids[row] or row end
end

function L.hoveredRow()
    local mx,my = cursor()
    local paper = paperAt(mx,my)
    if paper and paper.right then return rowAt(paper,mx,my) end
end

function L.pasteAnchor()
    local mx,my = cursor()
    local paper = paperAt(mx,my)
    if paper and paper.right and rowArea(paper,mx,my) then
        return rowAt(paper,mx,my) or guiGridListGetRowCount(paper.grid)
    end
end

function L.rowSelection(page)
    local paper = rightLists[page]
    local result = {}
    if not paper then return result end
    for i=1,guiGridListGetRowCount(paper.grid) do
        if paper.multi[i] then result[#result+1] = i end
    end
    return result
end

function L.selectRows(page,rows,primary,reveal)
    local paper = rightLists[page]
    if not paper then return end
    local visible,multi,count = {},{},guiGridListGetRowCount(paper.grid)
    for _,id in ipairs(rows) do
        if id>=1 and id<=count and not multi[id] and (not paper.index or paper.index[id]) then
            visible[#visible+1],multi[id]=id,true
        end
    end
    rows=visible
    if not multi[primary] then primary=rows[#rows] end
    if L.beforeSelectRows and not L.beforeSelectRows(page,rows,primary) then return false end
    paper.multi=multi
    if paper.primary~=primary and page==selected and wheel.pane then wheel={} end
    paper.primary = primary
    guiGridListSetSelectedItem(paper.grid,primary and primary-1 or -1,primary and 1 or -1)
    if paper.select then paper.select(primary and primary-1 or -1) end
    if reveal and primary then
        primary = paper.index and paper.index[primary] or primary
        if primary <= paper.offset then paper.offset = primary-1 end
        if primary > paper.offset+paper.visibleRows then paper.offset = primary-paper.visibleRows end
    end
    if L.rowSelectionChanged then L.rowSelectionChanged(page,#rows) end
    return true
end

function L.restoreRows(page)
    local paper = rightLists[page]
    if not paper then return end
    local ids = L.rowSelection(page)
    L.selectRows(page,ids,paper.primary and paper.multi[paper.primary] and paper.primary or nil)
end

function L.resetRightLists(keepFilters)
    wheel = {}
    for page,paper in pairs(rightLists) do
        if not keepFilters then L.clearSearch(page) end
        paper.offset,paper.anchor = 0,nil
        L.selectRows(page,{})
    end
    L.closeRowMenu()
    lastClick = nil
end

local function openRowMenu(row,mx,my,blank)
    lastClick = nil
    local items = L.rowActions and L.rowActions(selected,row,blank)
    if not items or #items == 0 then return end
    dyomEditorClick()
    local rowHeight = 26
    local w,h = 176,rowHeight*#items+8
    local x = math.max(-left/scale,math.min(mx+6,(sw-left)/scale-w-3))
    local y = math.max(-top/scale,math.min(my+4,(sh-top)/scale-h-3))
    popup = {page=selected,items=items,x=x,y=y,w=w,h=h,rowHeight=rowHeight}
    guiSetPosition(clickShield,left+x*scale,top+y*scale,false)
    guiSetSize(clickShield,w*scale,h*scale,false)
    guiSetVisible(clickShield,true)
    guiBringToFront(clickShield)
end

clickRow = function(paper,row,button,mx,my)
    local current = L.rowSelection(selected)
    local containsRow
    for _,id in ipairs(current) do if id == row then containsRow = true; break end end
    if button == "right" then
        lastClick = nil
        if not containsRow then
            if not L.selectRows(selected,{row}) then return end
            paper.anchor = row
        end
        openRowMenu(row,mx,my)
        return
    end
    local now = getTickCount()
    if (getKeyState("lctrl") or getKeyState("rctrl")) and not getKeyState("ralt") then
        if containsRow then
            for i,id in ipairs(current) do if id == row then table.remove(current,i); break end end
        else current[#current+1] = row end
        if not L.selectRows(selected,current,not containsRow and row or nil) then return end
        paper.anchor = row
    elseif (getKeyState("lshift") or getKeyState("rshift")) and paper.anchor then
        local range = {}
        local anchor = math.min(paper.anchor,guiGridListGetRowCount(paper.grid))
        for i=math.min(row,anchor),math.max(row,anchor) do
            if not paper.index or paper.index[i] then range[#range+1] = i end
        end
        if not L.selectRows(selected,range,row) then return end
    else
        if not L.selectRows(selected,{row}) then return end
        paper.anchor = row
        if lastClick and lastClick.page == selected and lastClick.row == row and now-lastClick.tick <= 350
            and math.abs(lastClick.x-mx) <= 7 and math.abs(lastClick.y-my) <= 7 then
            lastClick = nil
            if L.goToRow then L.goToRow(selected,row) end
            return
        end
        lastClick = {page=selected,row=row,tick=now,x=mx,y=my}
        return
    end
    lastClick = nil
end

function L.moveRowSelection(key)
    local paper = rightLists[selected]
    if not paper then return false end
    local count = visibleCount(paper)
    if count == 0 then return false end
    local primary = (paper.index and paper.index[paper.primary]) or paper.primary or 0
    local target = key == "home" and 1 or key == "end" and count
        or math.max(1,math.min(count,primary+(key=="arrow_u" and -1 or 1)))
    if paper.ids then target=paper.ids[target] end
    if not L.selectRows(selected,{target},target,true) then return false end
    paper.anchor = target
    return true
end

local function drawRowMenu()
    if not popup then return end
    if popup.page ~= selected or (L.blocked and L.blocked()) or isMTAWindowActive() then
        L.closeRowMenu()
        return
    end
    local mx,my = cursor()
    if not mx then L.closeRowMenu(); return end
    local x,y,w,h = popup.x,popup.y,popup.w,popup.h
    local function fill(px,py,pw,ph,c)
        dxDrawRectangle(left+px*scale,top+py*scale,pw*scale,ph*scale,c,true)
    end
    local palette = colors.buttons.secondary
    local bg = colors.field
    local ink = colors.ink
    fill(x,y,w,h,palette.line)
    fill(x+1,y+1,w-2,h-2,bg)
    for i,item in ipairs(popup.items) do
        local iy = y+4+(i-1)*popup.rowHeight
        local hover = contains(x+3,iy,w-6,popup.rowHeight,mx,my)
        if hover and item.run then
            if dyomHover then dyomHover(item) end
            fill(x+3,iy,w-6,popup.rowHeight,colors.hover)
        end
        local color = item.run and ink or colors.muted
        local font = headingFont
        dxDrawText(item.label,left+(x+10)*scale,top+iy*scale,left+(x+w-7)*scale,
            top+(iy+popup.rowHeight)*scale,color,0.9*scale,font,"left","center",true,false,true)
    end
end

function L.rowMenuOpen() return popup ~= nil end

local rows = {}
local function selectPickup(row)
    L.pickupIndex = row >= 0 and row+1 or nil
end
local nativePickups = L.createRightList(L.pickups,{
    select=selectPickup,empty="No pick-ups placed",
    draft=function(id) return L.pickupDraft and L.pickupDraft(id) end,
    icon=function(row,draft) return draft or rows[row+1] end,
})
function L.setPickups(updated)
    rows = updated
    guiGridListClear(nativePickups)
    for i,pickup in ipairs(rows) do
        local row = guiGridListAddRow(nativePickups)
        guiGridListSetItemText(nativePickups,row,1,tostring(i),false,true)
        guiGridListSetItemText(nativePickups,row,2,pickup.stage,false,false)
        guiGridListSetItemText(nativePickups,row,3,pickup.caption,false,false)
    end
    if L.filterPickups then L.filterPickups(false) end
    L.restoreRows(L.pickups)
end

local function image(path,x,y,w,h,postGUI)
    dxDrawImage(left+x*scale,top+y*scale,w*scale,h*scale,path,0,0,0,white,postGUI)
end

local function icon(item,x,y)
    local kind = item.kind
    local color = tocolor(122,230,107)
    if kind == "armour" then
        image(iconAssets.armour,x,y,23,23)
    elseif kind == "weapon" then
        if DyomOptions.weaponModel(item.weapon) then
            image(("client/ui/weapons/%d.png"):format(item.weapon),x,y,24,24)
        else
            image(iconAssets.weapon,x-5,y,33,24)
        end
    elseif kind == "bribe" then
        local gold=tocolor(255,208,80)
        for i=0,4 do
            local angle=i*math.pi*0.4
            stroke(x+10+9*math.sin(angle),y+10-9*math.cos(angle),
                x+10+9*math.sin(angle+math.pi*0.8),y+10-9*math.cos(angle+math.pi*0.8),gold,2)
        end
    elseif kind == "jetpack" then
        rect(x+7,y+6,6,6,tocolor(105,124,150))
        for _,offset in ipairs({3,12}) do
            rounded(x+offset,y+2,5,13,2,tocolor(202,217,232))
            rect(x+offset+1,y+16,3,3,tocolor(255,163,66))
        end
    elseif kind == "health" then
        local red=tocolor(255,55,72)
        rect(x+4,y+3,4,2,red)
        rect(x+12,y+3,4,2,red)
        rect(x+2,y+5,7,2,red)
        rect(x+11,y+5,7,2,red)
        rect(x+2,y+7,16,3,red)
        for i=1,5 do
            local width=17-3*i
            rect(x+10-width*0.5,y+8+i*2,width,2,red)
        end
        rect(x+5,y+5,2,2,tocolor(255,173,179))
    else
        rounded(x+4,y+4,12,12,2,color)
        rect(x+9,y+4,2,12,tocolor(43,83,44))
    end
end

function L.registerSettingsControls(toggles,versionLabel)
    settings = {toggles=toggles,versionLabel=versionLabel}
    for _,control in ipairs(toggles) do guiSetAlpha(control,0) end
    guiSetAlpha(versionLabel,0)
end

function L.formInset(page)
    local inset = formInsets[page]
    return inset and inset.amount or 0
end

local function syncFormInset(page,inset)
    local offset = L.formInset(page)
    local shift = inset.shift
    for element,position in pairs(inset.positions) do
        guiSetPosition(element,position[1]+shift*scale,position[2]+offset*scale,false)
    end
    for _,button in ipairs(buttons) do
        local position = inset.positions[button.element]
        if position then
            button.x = pageX+position[1]/scale+shift
            button.y = pageY+position[2]/scale+offset
        end
    end
    if inset.catalog then inset.catalog.box.y = inset.catalogY+offset end
end


function L.alignFormTop(page,firstY,catalog)
    local inset = {positions={},amount=formTop-firstY,shift=396}
    for _,element in ipairs(getElementChildren(page)) do inset.positions[element] = {guiGetPosition(element,false)} end
    for _,paper in ipairs(pageLists[page] or {}) do
        if paper.grid == catalog then
            inset.catalog,inset.catalogY = paper,paper.box.y
            paper.box.x = paper.box.x+inset.shift
            break
        end
    end
    formInsets[page] = inset
    syncFormInset(page,inset)
end

function L.registerStats(grid)
    L.registerList(L.mission,grid,{{"Mission statistics",335}},{
        x=410,y=33,w=363,h=429,rowHeight=23,
    })
end

local function drawList(paper,mx,my)
    local fill,caption = rect,textAt
    local box = paper.box
    local x,y,w,h = box.x,box.y,box.w,box.h
    rounded(x,y,w,h,5,colors.field)
    rect(x+2,y+2,w-4,22,colors.buttons.secondary.fill)
    local _,thumbY,thumbHeight = paperScroll(paper)
    local count = visibleCount(paper)
    local selectedRow = guiGridListGetSelectedItem(paper.grid)
    local ink,accent = colors.ink,colors.accent
    local offsetX = x+8
    for _,column in ipairs(paper.columns) do
        caption(column[1],offsetX,y,column[2]-8,24,ink,0.86,"sans","left")
        offsetX = offsetX+column[2]
    end
    fill(x+7,y+23,w-31,1,colors.line)
    for i=1,paper.visibleRows do
        local row = paper.offset+i-1
        if row >= count then break end
        if paper.ids then row=paper.ids[row+1]-1 end
        local rowY = y+26+(i-1)*box.rowHeight
        if row == selectedRow or paper.multi[row+1] then
            fill(x+5,rowY,w-23,box.rowHeight,colors.selection)
            fill(x+5,rowY,2,box.rowHeight,accent)
        elseif contains(x+5,rowY,w-23,box.rowHeight,mx,my) then
            fill(x+5,rowY,w-23,box.rowHeight,colors.rowHover)
        end
        offsetX = x+8
        -- Filtering changes display order. Drafts are keyed by the original mission row.
        local draft = paper.draft and paper.draft(row+1)
        for columnIndex,column in ipairs(paper.columns) do
            local value = draft and draft[columnIndex] or guiGridListGetItemText(paper.grid,row,columnIndex) or ""
            caption(value,offsetX,rowY,column[2]-8,box.rowHeight,ink,0.94,"sans","left")
            offsetX = offsetX+column[2]
        end
        local item = paper.icon and paper.icon(row,draft)
        if item then icon(item,x+8+idWidth+stageWidth-28,rowY+2) end
    end
    if count == 0 then caption(paper.empty or "No entries",x+14,y+32,w-36,27,accent,0.88,"sans","left") end
    if paper.right and count > 0 then
        local n = #L.rowSelection(paper.page)
        local status = n > 0 and ("%d selected / %d rows"):format(n,count) or ("%d rows"):format(count)
        caption(status,x+8,y+h-17,w-27,15,colors.muted,0.94,"default","left")
    end
    if not paper.noScrollbar then
        fill(x+w-15,y+25,11,h-48,colors.track)
        fill(x+w-15,y+12,11,12,colors.arrow)
        fill(x+w-15,y+h-22,11,12,colors.arrow)
        rounded(x+w-14,thumbY,9,thumbHeight,2,colors.thumb)
        caption("^",x+w-15,y+9,11,15,white,0.7,"default-bold","center")
        caption("v",x+w-15,y+h-22,11,15,white,0.7,"default-bold","center")
    end
end

function L.registerMissionSummary(nameField)
    missionSummary = {nameField=nameField}
end

local function missionTitle()
    local name = missionSummary and guiGetText(missionSummary.nameField)
    if name and name:match("%S") then return name end
    return "Untitled mission"
end

local colourCodes = {
    {"r","Red"},{"g","Green"},{"b","Blue"},{"y","Yellow"},{"p","Purple"},
    {"w","White"},{"l","Black"},{"s","Reset"},{"h","Lighten"},{"n","New line"},
}

local function drawObjectiveColours()
    local x,y,w,h = pageX+406,pageY+147+L.formInset(L.objectives),376,105
    local ink = colors.ink
    local border = colors.line
    rect(x,y,w,h,border,false)
    rect(x+1,y+1,w-2,h-2,colors.field)
    textAt("Text colour codes",x+10,y+3,w-20,25,ink,0.95,headingFont,"left")
    for i,entry in ipairs(colourCodes) do
        local px = x+10+((i-1)%5)*72
        local py = y+31+math.floor((i-1)/5)*32
        local r,g,b = DyomText.colour(entry[1])
        local fill = r and tocolor(r,g,b) or (colors.buttons.secondary.fill)
        rect(px,py,27,23,fill,false)
        local codeInk = r and r*0.299+g*0.587+b*0.114>130 and tocolor(15,15,20) or white
        textAt("~"..entry[1].."~",px,py,27,23,codeInk,0.78,"default-bold","center")
        textAt(entry[2],px+30,py,42,23,ink,0.76,"default","left")
    end
end

local playerPreviewX,playerPreviewWidth,playerPreviewBottom = 475,363,437

function L.playerPreviewButtonPosition()
    return playerPreviewX+70-pageX,playerPreviewBottom-33-pageY,playerPreviewWidth-140
end

local playerSliders = {}
function L.registerPlayerSlider(input,y,change,commit)
    playerSliders[#playerSliders+1] = {input=input,y=pageY+y,change=change,commit=commit}
end

local function playerSlider(slider,mx,my)
    local x,y,w = pageX+19,slider.y,274
    if not guiGetVisible(slider.input) then return end
    local enabled = guiGetEnabled(slider.input)
    local hover = enabled and contains(x-8,y,w+16,24,mx,my)
    local amount = math.min(1000,math.max(0,tonumber(guiGetText(slider.input)) or 0))
    rect(x,y+10,w,4,colors.line)
    rect(x,y+10,w*amount/1000,4,enabled and colors.blue or colors.track)
    local tint = enabled and (hover and white or colors.accent) or colors.line
    dxDrawCircle(left+(x+w*amount/1000)*scale,top+(y+12)*scale,7*scale,0,360,tint,tint,24)
end

local function movePlayerSlider(slider,mx)
    slider.change(math.floor(math.max(0,math.min(1,(mx-pageX-19)/274))*1000+0.5))
end

local function drawPlayerPreview()
    local x,w = playerPreviewX,playerPreviewWidth
    local y = 184
    local h = (L.dressing and 554 or playerPreviewBottom-40)-y
    local bg = colors.field
    local border = colors.buttons.secondary.line
    rect(x,y,w,h,border,false)
    rect(x+1,y+1,w-2,h-2,bg,false)

    local portraitX,portraitY = x+10,y+10
    local portraitWidth,portraitHeight = w-20,h-20
    rect(portraitX-1,portraitY-1,portraitWidth+2,portraitHeight+2,border,false)
    rect(portraitX,portraitY,portraitWidth,portraitHeight,tocolor(42,48,62),false)
    DyomPlayerPreview.draw(left+portraitX*scale,top+portraitY*scale,portraitHeight*scale,false,portraitWidth*scale)
end

local function drawFrame(title,subtitle)
    local x,y,w,h = frame.x,frame.y,frame.w,frame.h
    rounded(x+3,y+6,w,h,10,tocolor(0,0,0,95))
    rounded(x,y,w,h,9,colors.line)
    rounded(x+1,y+1,w-2,h-2,8,colors.field)
    local headerColor = tocolor(25,28,39)
    rounded(x+1,y+1,w-2,frame.header,8,headerColor)
    rect(x+1,y+9,w-2,frame.header-8,headerColor)
    rounded(x+12,y+9,24,24,5,colors.blue)
    textAt("M",x+12,y+9,24,24,white,1.1,headingFont,"center")
    textAt("Mission Editor",x+47,y,143,42,white,1.25,headingFont,"left")
    rect(x+192,y+10,1,22,colors.line)
    textAt("Mission:  "..missionTitle(),x+207,y,w-304,42,colors.muted,1,"default","left")
    rect(x+1,y+42,w-2,1,colors.line)
    rounded(x+5,150,117,470,5,tocolor(24,27,38))
    local function card(cx,cy,cw,ch)
        rounded(cx,cy,cw,ch,6,colors.line)
        rounded(cx+1,cy+1,cw-2,ch-2,5,colors.panel)
    end
    card(58,151,390,468)
    card(454,151,392,selected==L.player and not L.dressing and 290 or 468)
    if selected==L.player and not L.dressing then card(454,448,392,171) end
    local entity = rightLists[selected]
    local prominentTitle = entity or selected==L.mission or selected==L.player or selected==L.settings
    textAt(title,68,152,365,prominentTitle and 36 or 23,white,prominentTitle and 1.4 or 1.06,headingFont,"left")
    if entity then
        local id = entity.primary
        local noun = ({[L.actors]="Actor",[L.vehicles]="Vehicle",[L.objects]="Object",[L.pickups]="Pick-up",[L.objectives]="Objective"})[selected]
        subtitle = id and (noun.."  "..id) or noun.." properties"
        if selected==L.objectives then
            textAt("Create and arrange your mission objectives.",69,188,369,29,colors.muted,1,"default","left")
        end
    end
    if selected==L.settings then
        textAt(subtitle,465,152,368,36,white,1.4,headingFont,"left")
        return
    end
    textAt(subtitle,465,152,(entity and selected~=L.objectives) and 125 or 368,23,white,1.06,headingFont,"left")

end

local function paintTab(tab,mx,my)
    local hover = contains(tab.x,tab.y,tab.w,tab.h,mx,my)
    if hover and dyomHover then dyomHover(tab.element) end
    local active = tab.page == selected
    if active or hover then rounded(tab.x,tab.y,tab.w,tab.h,5,active and colors.selection or colors.hover) end
    if active then rect(tab.x,tab.y+5,3,tab.h-10,colors.blue) end
    local icon = tab.icon
    for i=1,#icon-2,2 do
        stroke(tab.x+10+icon[i],tab.y+10+icon[i+1],tab.x+10+icon[i+2],tab.y+10+icon[i+3],active and white or colors.muted,1.4)
    end
    textAt(tab.label,tab.x+34,tab.y,tab.w-36,tab.h,active and white or colors.ink,1.05,headingFont,"left")
    if L.markedPages and L.markedPages[tab.page] then rounded(tab.x+tab.w-13,tab.y+14,9,9,4,tocolor(255,190,70)) end
end

local dragging, windowDrag

local function drawToggle(x,y,title,enabled)
    textAt(title,x,y,290,26,colors.ink,1,headingFont,"left")
    rounded(x+314,y+4,36,18,8,enabled and colors.blue or colors.line)
    local knob = left+(x+(enabled and 341 or 323))*scale
    dxDrawCircle(knob,top+(y+13)*scale,6*scale,0,360,white,white,20)
end

local function drawSettings()
    if not settings then return end
    local g=settingsGeometry
    local x,y=pageX+g.x,pageY+g.toggleY
    rect(x,y-17,g.menuWidth,1,colors.line)
    for i,control in ipairs(settings.toggles) do
        drawToggle(x,y+(i-1)*g.toggleStep,guiGetText(control),guiCheckBoxGetSelected(control))
    end
    textAt(guiGetText(settings.versionLabel),475,pageY+settingsGeometry.versionY,356,24,colors.muted,0.95,"default","right")
end

local function overTitle(mx,my)
    return contains(frame.x,frame.y,frame.w,frame.header,mx,my)
end

addEventHandler("onClientClick",root,function(button,state)
    if button~="left" and button~="right" then return end
    if state=="up" then
        if dragging and dragging.input then dragging.commit() end
        dragging,windowDrag = nil,nil
        return
    end
    if L.classic or not guiGetVisible(L.window) or (L.blocked and L.blocked()) then return end
    local mx,my = cursor()
    if popup then
        local menu = popup
        L.closeRowMenu()
        if contains(menu.x,menu.y,menu.w,menu.h,mx,my) then
            local item = menu.items[math.floor((my-menu.y-4)/menu.rowHeight)+1]
            if button == "left" and item and item.run then dyomEditorClick(); item.run() end
            return
        end
        if button == "left" then return end
    end
    if button == "right" then
        local paper = paperAt(mx,my)
        local row = paper and paper.right and rowAt(paper,mx,my)
        if row then
            clickRow(paper,row,button,mx,my)
        elseif paper and paper.right and rowArea(paper,mx,my) then
            openRowMenu(guiGridListGetRowCount(paper.grid),mx,my,true)
        end
        return
    end
    if selected == L.player then
        -- A native dropdown can cover the slider below it.
        if guiComboBoxIsOpen then
            for _,e in ipairs(getElementChildren(L.player)) do
                if getElementType(e)=="gui-combobox" and guiGetVisible(e) and guiComboBoxIsOpen(e) then return end
            end
        end
        for _,slider in ipairs(playerSliders) do
            if guiGetVisible(slider.input) and guiGetEnabled(slider.input)
                and contains(pageX+11,slider.y,290,24,mx,my) then
                dragging=slider
                movePlayerSlider(slider,mx)
                return
            end
        end
    end
    if contains(817,101,39,40,mx,my) then dyomEditorClick(); executeCommandHandler("dyom"); return end
    if contains(779,101,38,40,mx,my) then dyomEditorClick(); L.setVisible(false); showCursor(false); return end
    if overTitle(mx,my) then
        lastClick = nil
        windowDrag = {x=mx*scale,y=my*scale}
        return
    end
    local paper = paperAt(mx,my)
    if paper then
        local box = paper.box
        local limit,thumbY,thumbHeight = paperScroll(paper)
        if not paper.noScrollbar and mx>=box.x+box.w-17 then
            lastClick = nil
            if my<box.y+26 then paper.offset=math.max(0,paper.offset-1)
            elseif my>=box.y+box.h-25 then paper.offset=math.min(limit,paper.offset+1)
            elseif my>=thumbY and my<thumbY+thumbHeight then
                dragging={paper=paper,page=selected,offset=my-thumbY}
            elseif my<thumbY then paper.offset=math.max(0,paper.offset-paper.visibleRows)
            else paper.offset=math.min(limit,paper.offset+paper.visibleRows) end
        else
            local row = rowAt(paper,mx,my)
            if row and paper.right then
                dyomEditorClick()
                clickRow(paper,row,button,mx,my)
            else
                lastClick = nil
                if row then
                    dyomEditorClick()
                    guiGridListSetSelectedItem(paper.grid,row-1,1)
                    if paper.select then paper.select(row-1) end
                end
            end
        end
        return
    end
    lastClick = nil
end)

-- Drag a row of a mission list to a new position; editor.lua sets L.onRowMove(page,row,boundary).
local rowDrag
local function rowOrigin(paper)
    paperScroll(paper)
    return paper.box.y+26-paper.offset*paper.box.rowHeight,paper.box.rowHeight
end
local function dragBoundary(paper,my)
    local origin,stride = rowOrigin(paper)
    local count = visibleCount(paper)
    return math.max(0,math.min(count,math.floor((my-origin)/stride+0.5))),origin,stride
end
addEventHandler("onClientClick",root,function(button,state)
    if button ~= "left" or state ~= "down" then return end
    rowDrag = nil
    if L.classic or not L.onRowMove or popup or not guiGetVisible(L.window) or (L.blocked and L.blocked()) then return end
    local mx,my = cursor()
    if not mx then return end
    local paper = paperAt(mx,my)
    local row = paper and paper.right and rowAt(paper,mx,my)
    if row and not paper.ids then rowDrag = {paper=paper,page=paper.page,row=row,x=mx,y=my} end
end)
addEventHandler("onClientRender",root,function()
    if not rowDrag then return end
    local drag = rowDrag
    local mx,my = cursor()
    if not mx or not guiGetVisible(L.window) or popup then rowDrag = nil; return end
    if not drag.active and math.abs(my-drag.y) > 6 then drag.active = true end
    if getKeyState("mouse1") then
        if not drag.active then return end
        local boundary,origin,stride = dragBoundary(drag.paper,my)
        local box = drag.paper.box
        local top0 = box.y+26
        local y = math.max(top0,math.min(box.y+box.h-4,origin+boundary*stride))
        local x1,x2 = box.x+5,box.x+box.w-23
        dxDrawRectangle(left+x1*scale,top+(y-1)*scale,(x2-x1)*scale,2*scale,colors.blue,true)
        dxDrawText(("Move to ID %d"):format(boundary < drag.row and boundary+1 or boundary),
            left+(mx+12)*scale,top+(my+8)*scale,left+(mx+160)*scale,top+(my+30)*scale,
            colors.accent,1,"default-bold","left","top",false,false,true)
        return
    end
    rowDrag = nil
    if drag.active then
        local boundary = dragBoundary(drag.paper,my)
        if L.onRowMove then L.onRowMove(drag.page,drag.row,boundary) end
    end
end)

local function formExtent(pane,height)
    -- Native combo heights include their pop-up lists. Limit scrolling to
    -- the bottom of the visible fields and move at most one row at a time.
    local extent,content=height,height
    for _,child in ipairs(getElementChildren(pane)) do
        if guiGetVisible(child) then
            local _,cy=guiGetPosition(child,false)
            local _,ch=guiGetSize(child,false)
            extent=math.max(extent,cy+ch)
            if getElementType(child)=="gui-combobox" then ch=25*scale end
            content=math.max(content,cy+ch)
        end
    end
    return extent,content
end

local function formRange(pane)
    local _,height=guiGetSize(pane,false)
    local extent,content=formExtent(pane,height)
    return extent-height,content-height
end

local function scrollPercent(offset,range,limit)
    if range<=0 then return 0 end
    return 100*math.max(0,math.min(limit,offset))/range
end

local adjusting=false
local function setPosition(pane,position)
    adjusting=true
    guiScrollPaneSetVerticalScrollPosition(pane,position)
    adjusting=false
end

-- CEGUI retains a percentage when the content changes height. Preserve
-- the pixel offset instead, so the clicked header stays under the cursor.
function L.registerFormScrollPane(page,pane,panel)
    formScrollPanes[page]=pane
    if not panel then return end
    function panel.captureScroll(reset)
        if not reset and (not guiGetVisible(L.window) or page~=selected or L.classic) then return end
        local offset=0
        if not reset then
            local range,limit=formRange(pane)
            local position=wheel.pane==pane and wheel.pending or guiScrollPaneGetVerticalScrollPosition(pane) or 0
            offset=math.min(limit,position*range/100)
        end
        return function()
            local position=scrollPercent(offset,formRange(pane))
            setPosition(pane,position)
            if selected==page then
                if reset then wheel={} end
                wheel.pane,wheel.position,wheel.pending=pane,position,nil
            end
        end
    end
end

-- Scrollbars are native child elements on some versions of CEGUI.
-- The frame handler also checks changes which don't emit a pane event.
local function clampPosition(pane,position)
    local range,limit=formRange(pane)
    local bottom=scrollPercent(limit,range,limit)
    if position>bottom+0.001 then
        setPosition(pane,bottom)
        return bottom
    end
    return position
end
addEventHandler("onClientGUIScroll",root,function()
    local pane=formScrollPanes[selected]
    if adjusting or not pane or source~=pane or not guiGetVisible(pane) then return end
    clampPosition(pane,guiScrollPaneGetVerticalScrollPosition(pane) or 0)
end)

function L.scrollStep(position,range,limit,up)
    if range<=0 then return 0 end
    local offset=math.min(limit,position*range/100)
    local remaining=up and offset or limit-offset
    local step=math.min(remaining,remaining<=32*scale and 9*scale or 14*scale)
    return scrollPercent(offset+(up and -step or step),range,limit)
end

-- A native CEGUI pane can also move for the same wheel input. Use the
-- previous frame as the starting point and commit a single target before
-- drawing. Without a wheel event, scrollbar drags and arrow clicks win.
addEventHandler("onClientPreRender",root,function()
    local pane=formScrollPanes[selected]
    if not pane or L.classic or not guiGetVisible(L.window) or not guiGetVisible(pane) then
        wheel.pane,wheel.position,wheel.pending=nil,nil,nil
        return
    end
    local position=guiScrollPaneGetVerticalScrollPosition(pane) or 0
    if wheel.pane==pane and wheel.pending and not getKeyState("mouse1") then
        setPosition(pane,wheel.pending)
        position=guiScrollPaneGetVerticalScrollPosition(pane) or 0
    elseif wheel.pane~=pane or wheel.position~=position then
        position=clampPosition(pane,position)
    end
    wheel.pane,wheel.position,wheel.pending=pane,position,nil
end)

addEventHandler("onClientKey",root,function(key,down)
    if not down or popup or L.classic or isMTAWindowActive() or (key~="mouse_wheel_up" and key~="mouse_wheel_down")
        or not guiGetVisible(L.window) or (L.blocked and L.blocked()) then return end
    local mx,my=cursor()
    if not mx then return end
    local up=key=="mouse_wheel_up"
    local pane=formScrollPanes[selected]
    -- An expanded combo may cover another control or the edge of a list.
    if pane and guiGetVisible(pane) and guiComboBoxIsOpen then
        for _,child in ipairs(getElementChildren(pane)) do
            if getElementType(child)=="gui-combobox" and guiComboBoxIsOpen(child) then return end
        end
    end
    local paper=paperAt(mx,my)
    if paper then
        cancelEvent()
        if not wheelStep(paper,up) then return end
        local limit=paperScroll(paper)
        paper.offset=math.max(0,math.min(limit,paper.offset+(up and -1 or 1)))
        return
    end
    if not pane or not guiGetVisible(pane) or not guiGetEnabled(pane) then return end
    local x,y=0,0
    local element=pane
    while element and element~=root do
        local px,py=guiGetPosition(element,false)
        if not px then break end
        x,y=x+px,y+py
        if element==L.window then break end
        element=getElementParent(element)
    end
    local width,height=guiGetSize(pane,false)
    local cx,cy=getCursorPosition()
    if cx and cx*sw>=x and cx*sw<x+width and cy*sh>=y and cy*sh<y+height then
        cancelEvent()
        local position=wheel.pane==pane and (wheel.pending or wheel.position)
            or guiScrollPaneGetVerticalScrollPosition(pane) or 0
        wheel.pane=pane
        if wheelStep(pane,up) then
            local range,limit=formRange(pane)
            position=L.scrollStep(position,range,limit,up)
        end
        wheel.pending=position
    end
end)

addEventHandler("onClientRender",root,function()
    if L.classic or not guiGetVisible(L.window) then
        dragging,windowDrag = nil,nil
        L.closeRowMenu()
        return
    end
    local mx,my
    if not (L.blocked and L.blocked()) then mx,my = cursor() end
    if windowDrag and mx and getKeyState("mouse1") then
        left = math.max(-frame.x*scale,math.min(sw-(frame.x+frame.w)*scale,left+mx*scale-windowDrag.x))
        top = math.max(-frame.y*scale,math.min(sh-(frame.y+frame.h)*scale,top+my*scale-windowDrag.y))
        guiSetPosition(L.window,left+frame.x*scale,top+frame.y*scale,false)
        mx,my = cursor()
    else windowDrag = nil end
    if dragging and dragging.input then
        if mx and selected==L.player and getKeyState("mouse1") then movePlayerSlider(dragging,mx)
        else dragging.commit(); dragging=nil end
    elseif dragging and my and selected==dragging.page and getKeyState("mouse1") then
        local paper=dragging.paper
        local limit,_,_,travel=paperScroll(paper)
        if travel>0 then
            local fraction=math.max(0,math.min(1,(my-dragging.offset-paper.box.y-26)/travel))
            paper.offset=math.floor(fraction*limit+0.5)
        end
    else dragging=nil end
    local pageTitle = "Mission"
    for _,tab in ipairs(tabs) do if tab.page == selected then pageTitle = tab.label end end
    local subtitles = {[L.actors]="Mission actors",[L.vehicles]="Mission vehicles",[L.player]="Player preview",
        [L.pickups]="Mission pick-ups",[L.objects]="Placed objects",[L.objectives]="Objective sequence",
        [L.settings]="Mission timer & audio",[L.mission]="Mission statistics"}
    drawFrame(selected==L.settings and "World" or pageTitle,subtitles[selected] or pageTitle)
    if dyomHover then
        if contains(817,101,39,40,mx,my) then dyomHover("editor:close")
        elseif contains(779,101,38,40,mx,my) then dyomHover("editor:hide") end
    end
    stroke(792,121,805,121,colors.ink,1.5)
    stroke(830,115,842,127,colors.ink,1.5)
    stroke(830,127,842,115,colors.ink,1.5)
    if selected==L.objectives then drawObjectiveColours()
    elseif selected==L.player and not (L.blocked and L.blocked()) then drawPlayerPreview() end
    if selected==L.player then
        for _,slider in ipairs(playerSliders) do playerSlider(slider,mx,my) end
    end
    drawInputs(mx,my)
    for _,tab in ipairs(tabs) do paintTab(tab,mx,my) end
    for _, item in ipairs(buttons) do
        if (item.parent==L.window or item.parent==selected) and guiGetVisible(item.element) then
            paintButton(item,mx,my,item.style)
        end
    end
    if selected~=L.player or not L.dressing then
        for _,paper in ipairs(pageLists[selected] or {}) do drawList(paper,mx,my) end
    end
    if selected == L.settings then drawSettings() end
    drawRowMenu()
    if pageBlocked and pageBlocked.page == selected then
        rect(58,151,788,468,tocolor(17,19,28,225),true)
        for i,line in ipairs({pageBlocked.text,"You can work on the other tabs. This one opens when they are done."}) do
            dxDrawText(line,left+68*scale,top+(330+i*30)*scale,left+836*scale,top+(360+i*30)*scale,i==1 and white or colors.muted,
                (i==1 and 1.5 or 1.1)*scale*(DyomTextScale or 1),headingFont,"center","center",true,false,true)
        end
    end
end)


