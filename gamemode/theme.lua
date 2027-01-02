-- Shared drawing and hit testing in logical menu units.
local sw,sh=guiGetScreenSize()
-- Modern: 820 units fit the height and the widest page (1056) the width, so body text is 16 px at 1080p.
-- Classic keeps the size it always had.
local modernScale,classicScale=math.min(sw/1090,sh/820,2.8),math.min(sw/800,sh/740,1.9)*0.70
local scale=modernScale
local ui={
    scale=scale, width=410, screenWidth=sw/scale, screenHeight=sh/scale,
    white=tocolor(236,240,250), gold=tocolor(125,158,255), soft=tocolor(166,178,210),
    ink=tocolor(255,255,255), star=tocolor(251,184,46), danger=tocolor(255,150,164),
    green=tocolor(52,211,153), border=tocolor(41,49,74), dim=tocolor(70,80,108)
}
DyomMenuUI=ui
local logoGap=15

-- Classic DYOM look (the "Menu style" setting, also switched by the corner button of the main menu): the box,
-- gothic title, blue items and outlined bold text of the original DYOM menus (client/classic_menu.lua draws the
-- editor's). The same calls draw both looks, so every page of the main menu and the developer tools follows the
-- setting. In classic the panels sit at the left of the screen, as DYOM's did.
local classicColors={
    box=tocolor(0,0,0,165), hint=tocolor(236,236,236), item=tocolor(96,118,170), selected=tocolor(196,216,255),
    disabled=tocolor(78,84,100), header=tocolor(240,240,240), section=tocolor(150,150,150), notice=tocolor(255,214,120)
}
ui.classicColors=classicColors
function ui.classic()
    return DyomEditorApi~=nil and DyomEditorApi.style and DyomEditorApi.style()=="classic"
end
-- Every page asks for the scale again while it draws, so a change of style needs nothing else.
function ui.fit()
    local want=ui.classic() and classicScale or modernScale
    if want==scale then return end
    scale=want
    ui.scale,ui.screenWidth,ui.screenHeight=want,sw/want,sh/want
end
-- the text colour of a list item (classic: DYOM's blue)
function ui.itemColor()
    return ui.classic() and classicColors.item or ui.white
end
function ui.color(col)
    if not ui.classic() then return col end
    if col==ui.ink then return classicColors.selected
    elseif col==ui.gold then return classicColors.notice
    elseif col==ui.white then return classicColors.hint
    elseif col==ui.soft then return classicColors.section end
    return col
end
local shadow=tocolor(0,0,0,220)
local materials={}
local buttons,mx,my,focused
-- Reuse rasterised shapes for equal controls. The DX rectangle fallback
-- keeps the menu usable if SVG or font creation runs out of video memory.
local palette={
    window={"10131d","2b3350",10,0.98}, menu={"10131d","3a4670",7}, panel={"171c2a","29314a",7},
    inset={"0c0f17","2a3350",6}, focus={"0c0f17","5b82ff",6}, head={"1c2233","29314a",6},
    row={"1f2536","353f5a",6}, hover={"2a334a","4a5a85",6},
    main={"4470f5","5f86ff",6,1,"3459d9"}, hot={"5a82ff","85a3ff",6,1,"4169ea"},
    danger={"3a1f2a","6b3141",6}, warning={"6b2638","c04c63",6},
    selected={"1a2654","1a2654",0}, over={"161c2c","161c2c",0}, stripe={"111520","111520",0},
    badge={"3b63e6","5b82ff",5}, chip={"171f38","31416f",4}, tag={"171c2a","353f5a",4},
    amber={"3a2b10","8f6a22",4}, count={"0c0f17","0c0f17",4}, online={"34d399","34d399",4},
    accent={"5b82ff","5b82ff",0}, bar={"4f74e8","4f74e8",4},
}
local function color(hex,opacity)
    return tocolor(tonumber(hex:sub(1,2),16),tonumber(hex:sub(3,4),16),tonumber(hex:sub(5,6),16),math.floor((opacity or 1)*255))
end
for _,v in pairs(palette) do v.fill,v.edge=color(v[1],v[4]),color(v[2]) end

function ui.open()
    ui.fit()
    if materials.opened then return end
    materials.opened=true
    materials.logo=dxCreateTexture("client/ui/dyom-logo.png","argb",true,"clamp")
end

-- One font per size. A single font stretched to every size turns blurry, so text is always drawn at factor 1.
-- The two files (Inter, cut down) carry their own family names: MTA asks Windows for the normal weight of a
-- family, so a regular and a bold file under one name would both come out regular.
local function face(size,font)
    local name=font=="default" and "regular" or "bold"
    size=math.max(9,math.floor(size*12.3*scale+0.5))
    local key=name..size
    if materials[key]==nil then
        materials[key]=dxCreateFont("client/ui/dyom-"..name..".ttf",size,false,"antialiased") or false
    end
    return materials[key]
end

function ui.close()
    focused=nil
    for key,item in pairs(materials) do
        if isElement(item) then destroyElement(item) end
        materials[key]=nil
    end
end

function ui.begin(targets)
    ui.fit()
    buttons=targets
    local x,y=getCursorPosition()
    -- the help window lies over the menu: what is under it does not react to the cursor
    if DyomHelp and DyomHelp.isOpen() then x,y=nil,nil end
    mx,my=x and x*sw/scale,y and y*sh/scale
    ui.clip(nil)
    ui.modal(false)
end

-- While a scrolled area is drawn, clip={top,bottom} (pixels) cuts everything at its edges.
local clip,modal
function ui.clip(top,bottom) clip=top and {math.floor(top*scale+0.5),math.floor(bottom*scale+0.5)} or nil end
local function put(mat,l,t,w,h,tint,tw,th)
    local first,last=t,t+h
    if clip then first,last=math.max(t,clip[1]),math.min(t+h,clip[2]) end
    if last<=first then return end
    if not mat then return dxDrawRectangle(l,first,w,last-first,tint) end
    if first==t and last==t+h then return dxDrawImage(l,t,w,h,mat,0,0,0,tint) end
    dxDrawImageSection(l,first,w,last-first,0,(first-t)/h*th,tw,(last-first)/h*th,mat,0,0,0,tint)
end
local function surface(mat,x,y,w,h,tint) put(mat,x*scale,y*scale,w*scale,h*scale,tint) end

function ui.box(style,x,y,w,h)
    if ui.classic() then
        if style=="window" then surface(nil,x,y,w,h,classicColors.box) end
        return
    end
    local v=palette[style]
    -- Whole pixels: a box drawn between two pixels gets soft edges. The size must not depend on the place, or a
    -- scrolled box would need a new picture (and show nothing until MTA has drawn it).
    local left,top=math.floor(x*scale+0.5),math.floor(y*scale+0.5)
    local a,b=math.floor(w*scale+0.5),math.floor(h*scale+0.5)
    if v[3]==0 then return put(nil,left,top,a,b,v.fill) end
    local key=style..a.."x"..b
    if svgCreate and materials[key]==nil then
        local fill,gradient="#"..v[1],""
        if v[5] then
            gradient=('<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="100%%"><stop stop-color="#%s"/><stop offset="1" stop-color="#%s"/></linearGradient></defs>'):format(v[1],v[5])
            fill="url(#g)"
        end
        local xml=('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d">%s<rect x=".5" y=".5" width="%d" height="%d" rx="%.1f" fill="%s" fill-opacity="%s" stroke="#%s"/></svg>'):format(a,b,gradient,a-1,b-1,v[3]*scale,fill,v[4] or 1,v[2])
        materials[key]=svgCreate(a,b,xml) or false
    end
    if materials[key] then return put(materials[key],left,top,a,b,ui.ink,a,b) end
    put(nil,left,top,a,b,v.edge)
    put(nil,left+1,top+1,a-2,b-2,v.fill)
end

function ui.over(x,y,w,h)
    if modal or not mx or clip and (my*scale<clip[1] or my*scale>=clip[2]) then return false end
    return mx>=x and mx<x+w and my>=y and my<y+h
end
function ui.mouse() return mx,my end

-- Clickable areas follow the clipping too. With a list open over the page (ui.modal) the page takes no clicks.
function ui.modal(on) modal=on end
function ui.hit(id,x,y,w,h,slider)
    if modal then return end
    local t,b=y*scale,(y+h)*scale
    if clip then t,b=math.max(t,clip[1]),math.min(b,clip[2]) end
    if b>t then buttons[#buttons+1]={id,x*scale,t,w*scale,b-t,slider=slider} end
end

function ui.rule(x,y,w)
    if ui.classic() then return end
    put(nil,x*scale,math.floor(y*scale),w*scale,math.max(1,math.floor(scale)),ui.border)
end

local function fontSize(size,font)
    if not ui.classic() and materials.opened then
        local item=face(size,font)
        if item then return 1,item end
    end
    return size*scale,font or "default-bold"
end

function ui.measure(text,size,font)
    local factor,item=fontSize(size,font)
    return dxGetTextWidth(text,factor,item)/scale
end

function ui.label(text,x,y,w,h,col,size,align,font)
    local left,top,right,bottom=x*scale,y*scale,(x+w)*scale,(y+h)*scale
    if clip and (bottom<=clip[1] or top>=clip[2]) then return end
    font,align=font or "default-bold",align or "left"
    local factor,item=fontSize(size,font)
    local natural=dxGetTextWidth(text,factor,item)
    if natural>w*scale then
        -- A little smaller if that is enough, otherwise cut: tiny text helps nobody.
        local least=ui.classic() and 0.74 or 0.86
        local ratio=math.max(least,w*scale/natural)
        factor,item=fontSize(size*ratio,font)
        if dxGetTextWidth(text,factor,item)>w*scale then
            local low,high=0,utf8.len(text)
            while low<high do
                local mid=math.ceil((low+high)/2)
                if dxGetTextWidth(utf8.sub(text,1,mid).."...",factor,item)<=w*scale then low=mid
                else high=mid-1 end
            end
            text=utf8.sub(text,1,low).."..."
        end
    end
    local align2="center"
    if clip then
        local h=dxGetFontHeight(factor,item)
        local t=(top+bottom-h)/2
        local b=t+h
        if b<=clip[1] or t>=clip[2] then return end
        if t<clip[1] then align2,top,bottom="bottom",clip[1],math.min(b,clip[2])
        elseif b>clip[2] then align2,top,bottom="top",t,clip[2] end
    end
    if ui.classic() then
        -- DYOM's text: bold, outlined in black on every side
        col=ui.color(col)
        for _,o in ipairs({{-1,0},{1,0},{0,-1},{0,1}}) do
            dxDrawText(text,left+o[1],top+o[2],right+o[1],bottom+o[2],shadow,factor,item,align,align2,true)
        end
    end
    dxDrawText(text,left,top,right,bottom,col,factor,item,align,align2,true)
end

-- The strip at the top of every window: badge, name and, after a thin line, who or what it belongs to.
function ui.title(text,x,y,w,reserved,subtitle)
    if ui.classic() then
        return ui.label(text,x,y,w,38,classicColors.header,1.3,"center","default-bold")
    end
    reserved=reserved or 0
    ui.box("badge",x,y+4,26,26)
    ui.label("M",x,y+4,26,26,ui.ink,1.05,"center")
    ui.label(text,x+37,y,w-40-reserved,34,ui.ink,1.2)
    local left=x+37+ui.measure(text,1.2)+12
    if subtitle and left<x+w-reserved-60 then
        dxDrawRectangle(math.floor(left*scale),(y+8)*scale,1,18*scale,ui.border)
        ui.label(subtitle,left+12,y,x+w-reserved-left-12,34,ui.soft,1,"left","default")
    end
    ui.rule(x-15,y+41,w+30)
end

-- A small framed word: a genre, a count, a state. Returns its width; align "right" puts its right edge at x.
function ui.chip(text,x,y,style,col,align)
    local w=ui.measure(text,0.86)+14
    if align=="right" then x=x-w end
    ui.box(style,x,y-10,w,20)
    ui.label(text,x+2,y-10,w-4,20,col,0.86,"center")
    return w
end

-- Genres are stored in small letters.
function ui.capital(text) return text and utf8.upper(utf8.sub(text,1,1))..utf8.sub(text,2) end

-- Five stars, filled up to the rating.
function ui.stars(rating,x,y,size,gap)
    gap=gap or 2
    for i=0,4 do
        local part=math.max(0,math.min(1,(rating or 0)-i))
        ui.icon("filled",x+i*(size+gap),y,size,part>=0.5 and ui.star or ui.dim)
    end
end

-- Keep native editing, masking, IME, clipboard and Tab focus. Draw the
-- field in menu colours; the password never goes through DX unmasked.
-- The native field waits outside the screen: MTA draws its black cursor even when the field is transparent, and that
-- line moved through the text. A click on the drawn field focuses it here.
local boxes=setmetatable({},{__mode="k"})
local clicked
function ui.styleEdit(e)
    if not guiSetAlpha or not guiEditGetCaretIndex then return end
    guiSetAlpha(e,0)
    guiSetPosition(e,-4000,-4000,false)
    addEventHandler("onClientGUIFocus",e,function() focused=e end,false)
    addEventHandler("onClientGUIBlur",e,function() if focused==e then focused=nil end end,false)
end

-- where a field is drawn now, and its text there, for a click on it
local function place(e,x,y,w,h,text,lines)
    if modal then boxes[e]=nil; return end
    boxes[e]={x*scale,y*scale,(x+w)*scale,(y+h)*scale,at=getTickCount(),x=x+11,y=y,text=text,lines=lines}
end

addEventHandler("onClientClick",root,function(mouse,state,cx,cy)
    if mouse~="left" or state~="down" or isMTAWindowActive() or DyomHelp and DyomHelp.isOpen() then return end
    for e,box in pairs(boxes) do
        if getTickCount()-box.at<300 and isElement(e) and guiGetVisible(e) and cx>=box[1] and cx<box[3] and cy>=box[2] and cy<box[4] then
            local line=box.lines[math.max(1,math.min(#box.lines,math.floor((cy/scale-box.y-6)/20)+1))]
            local index=line[1]-1
            -- the gap between two characters that is closest to the click
            for i=line[1],line[2] do
                local before=ui.measure(utf8.sub(box.text,line[1],i-1),1,"default")
                local after=ui.measure(utf8.sub(box.text,line[1],i),1,"default")
                if cx/scale-box.x>=(before+after)/2 then index=i end
            end
            clicked={e,index}
            return
        end
    end
end)
-- on the next frame: MTA handles the same click after this one and would take the focus away again
addEventHandler("onClientRender",root,function()
    if not clicked then return end
    local e,index=clicked[1],clicked[2]
    clicked=nil
    if not isElement(e) or not guiGetVisible(e) then return end
    guiFocus(e)
    guiEditSetCaretIndex(e,index)
end)

-- bare: the caller drew the box (a search field with its icon)
function ui.edit(e,x,y,w,h,placeholder,mask,bare)
    if not guiSetAlpha or not guiEditGetCaretIndex then return end
    local active=focused==e
    if ui.classic() then surface(nil,x,y,w,h,classicColors.box)
    elseif not bare then ui.box(active and "focus" or "inset",x,y,w,h) end
    local text=guiGetText(e)
    local n=utf8.len(text)
    local caret=active and guiEditGetCaretIndex(e) or n
    if mask then text=string.rep("*",n) end
    local start=1
    while start<=caret and ui.measure(utf8.sub(text,start,caret),1,"default")>w-24 do start=start+1 end
    local visible=utf8.sub(text,start)
    place(e,x,y,w,h,text,{{start,n}})
    local size,font=fontSize(1,"default")
    dxDrawText(n==0 and placeholder or visible,(x+11)*scale,y*scale,(x+w-10)*scale,(y+h)*scale,
        n==0 and ui.soft or ui.white,size,font,"left","center",true)
    if active and getTickCount()%1100<600 then
        local offset=caret>=start and ui.measure(utf8.sub(text,start,caret),1,"default") or 0
        surface(nil,x+11+offset,y+8,1.5,h-16,ui.white)
    end
end

-- Where a text breaks inside a width: {first,last} characters of every line.
function ui.breaks(text,w)
    local lines,from,space={},1,nil
    for i=1,utf8.len(text) do
        local c=utf8.sub(text,i,i)
        if c~=" " and ui.measure(utf8.sub(text,from,i),1,"default")>w then
            local last=space or i-1
            if last>=from then lines[#lines+1]={from,last}; from=last+1 end
            space=nil
        end
        if c==" " then space=i end
    end
    lines[#lines+1]={from,utf8.len(text)}
    return lines
end

-- A native one-line field shown as a small text area (the caret's lines stay in view).
local area={}
function ui.area(e,x,y,w,h,placeholder)
    local active=focused==e
    if ui.classic() then surface(nil,x,y,w,h,classicColors.box)
    else ui.box(active and "focus" or "inset",x,y,w,h) end
    local text=guiGetText(e)
    if area.text~=text or area.w~=w then area={text=text,w=w,lines=ui.breaks(text,w-22)} end
    if text=="" then ui.label(placeholder,x+11,y+6,w-22,20,ui.soft,1,"left","default") end
    local caret=active and guiEditGetCaretIndex(e) or utf8.len(text)
    local at=#area.lines
    for i,line in ipairs(area.lines) do if caret<line[2] then at=i; break end end
    local rows=math.max(1,math.floor((h-10)/20))
    local first=math.max(1,at-rows+1)
    local shown={}
    for i=first,math.min(#area.lines,first+rows-1) do shown[#shown+1]=area.lines[i] end
    place(e,x,y,w,h,text,shown)
    for i=first,math.min(#area.lines,first+rows-1) do
        local line,top=area.lines[i],y+6+(i-first)*20
        ui.label(utf8.sub(text,line[1],line[2]),x+11,top,w-16,20,ui.white,1,"left","default")
        if i==at and active and getTickCount()%1100<600 then
            surface(nil,x+11+ui.measure(utf8.sub(text,line[1],caret),1,"default"),top+2,1.5,16,ui.white)
        end
    end
end

-- A closed list: its value and an arrow. The page draws the open list itself, last (ui.options).
function ui.select(id,text,x,y,w,h)
    if ui.classic() then return ui.button(id,text,x,y,w,h,"value") end
    local over=ui.over(x,y,w,h)
    if over then dyomHover("menu:"..x..":"..y) end
    ui.box(over and "focus" or "inset",x,y,w,h)
    ui.hit(id,x,y,w,h)
    ui.label(text,x+12,y,w-38,h,ui.white,1)
    ui.icon("down",x+w-26,y+(h-14)/2,14,ui.soft)
end

-- rows: {{id,text,chosen}}; a click outside closes the list ("close")
function ui.options(rows,x,y,w)
    ui.modal(false)
    -- several times in classic, where a box is half transparent
    for i=1,ui.classic() and 3 or 1 do ui.box(ui.classic() and "window" or "menu",x,y,w,#rows*30+8) end
    for i,row in ipairs(rows) do
        local top=y+4+(i-1)*30
        ui.button(row[1],"",x+4,top,w-8,30,row[3] and "pick" or "line")
        ui.label(row[2],x+13,top,w-26,30,row[3] and ui.gold or ui.itemColor(),1,"left",row[3] and "default-bold" or "default")
    end
    ui.hit("close",0,0,ui.screenWidth,ui.screenHeight)
end

local sliderTrack=tocolor(72,86,122)
function ui.slider(id,x,y,w,fraction,caption,enabled)
    local color=enabled and ui.gold or ui.soft
    if ui.classic() then color=enabled and classicColors.selected or classicColors.disabled end
    ui.hit(id,x-5,y,w+10,37,true)
    dxDrawRectangle(x*scale,(y+17)*scale,w*scale,3*scale,ui.classic() and classicColors.item or sliderTrack)
    dxDrawRectangle(x*scale,(y+17)*scale,w*fraction*scale,3*scale,color)
    dxDrawRectangle((x+w*fraction-4)*scale,(y+10)*scale,8*scale,17*scale,color)
    ui.label(caption,x+w+4,y,52,37,enabled and ui.white or ui.soft,1,"right")
end

function ui.fovLabel()
    return ui.tr("Field of view","Pole widzenia").." (FOV)"
end

-- Classic: no bars or boxes, only the text: DYOM's blue for an item, light blue under the cursor or selected,
-- white for a value. The hit box is the same as in the modern look.
local function classicButton(id,text,x,y,w,h,style,over)
    local active=over or style=="selected" or style=="selectedNav" or style=="pick"
    ui.hit(id,x,y,w,h)
    if text~="" then
        local color=active and classicColors.selected or (style=="value" and classicColors.hint)
            or (style=="link" and classicColors.section) or classicColors.item
        local size=(style=="link" and 0.95) or (style=="nav" or style=="selectedNav") and 1.3 or 1.18
        ui.label(text,x+4,y,w-8,h,color,size,"center","default-bold")
    end
    return active
end

local symbols={["<"]="left",[">"]="chevron",["×"]="close"}
function ui.button(id,text,x,y,w,h,style)
    local over=ui.over(x,y,w,h)
    if over then dyomHover("menu:"..x..":"..y) end
    if ui.classic() then return classicButton(id,text,x,y,w,h,style,over) end
    local active=over or style=="selected" or style=="selectedNav"
    ui.hit(id,x,y,w,h)
    if style=="line" or style=="pick" then
        -- a row of a list: no frame, a blue bar when chosen
        if style=="pick" then ui.box("selected",x,y,w,h); ui.box("accent",x,y,3,h)
        elseif over then ui.box("over",x,y,w,h) end
        return style=="pick"
    end
    local danger=style=="danger" or id=="delete" or id=="logout"
    local primary=style=="main" or style=="selectedNav" or style=="selected"
    local face=danger and (over and "warning" or "danger") or primary and (over and "hot" or "main")
        or over and "hover" or "row"
    if style~="link" or over then ui.box(face,x,y,w,h) end
    local col=danger and ui.danger or style=="link" and ui.gold or active and ui.ink or ui.white
    local icon=symbols[text]
    if icon and ui.icon(icon,x+(w-14)/2,y+(h-14)/2,14,style=="link" and not over and ui.soft or col) then return active end
    if text~="" then ui.label(text,x+6,y,w-12,h,col,1,"center") end
    return active
end

function ui.checkbox(id,text,x,y,w,h,checked,enabled)
    if ui.classic() then
        local active=enabled and ui.button(id,"",x,y,w,h,"row")
        local color=active and classicColors.selected or enabled and classicColors.item or classicColors.disabled
        return ui.label((checked and "[x]  " or "[  ]  ")..text,x+6,y,w-12,h,color,1.15,"left","default-bold")
    end
    if enabled then
        ui.hit(id,x,y,w,h)
        if ui.over(x,y,w,h) then dyomHover("menu:"..x..":"..y) end
    end
    local top=y+(h-17)/2
    ui.box(checked and "badge" or "inset",x+5,top,17,17)
    if checked then
        dxDrawLine((x+9)*scale,(top+9)*scale,(x+12)*scale,(top+12)*scale,ui.ink,2*scale)
        dxDrawLine((x+12)*scale,(top+12)*scale,(x+18)*scale,(top+5)*scale,ui.ink,2*scale)
    end
    ui.label(text,x+30,y,w-32,h,enabled and ui.white or ui.soft,1,"left","default")
end

-- Animated activity indicator, deliberately without a click target or fake percentage.
function ui.loading(x,y,w,h)
    if ui.classic() then
        local dots=math.floor(getTickCount()/400)%4
        return ui.label(ui.tr("Loading","Ładowanie")..string.rep(".",dots),x,y,w,h,classicColors.selected,1.18,"center","default-bold")
    end
    ui.box("main",x,y,w,h)
    ui.label(ui.tr("Loading...","Ładowanie..."),x,y,w,h,ui.ink,1,"center")
    local phase=(getTickCount()%1600)/1600
    local offset=(w-42)*(1-math.cos(phase*math.pi*2))/2
    surface(nil,x+offset,y+h-3,42,3,ui.ink)
end

local lastCenter
function ui.back(bottom,id,text)
    local center=lastCenter or ui.screenWidth/2
    ui.button(id or "back",text or ui.tr("Back","Wróć"),center-80,bottom-46,160,36,"back")
end

function ui.top(height,logoHeight)
    local top=(ui.screenHeight-height+logoHeight+logoGap)/2
    return math.max(8,math.min(top,ui.screenHeight-height-14))
end

function ui.background(left,top,width,height)
    if ui.classic() then return surface(nil,left-16,top-6,width+32,height+12,classicColors.box) end
    ui.box("window",left-16,top-6,width+32,height+12)
end

-- where a panel of this width starts: centred, or (classic) at the left like DYOM's menus
function ui.panelLeft(width)
    if ui.classic() then return math.min(math.floor(ui.screenWidth*0.035)+16,ui.screenWidth-width-16) end
    return (ui.screenWidth-width)/2
end

-- DYOM's help box, top left (classic only)
function ui.classicHelp(lines)
    if not ui.classic() then return end
    local x,y,w,lh=math.floor(ui.screenWidth*0.035),math.floor(ui.screenHeight*0.045),300,24
    surface(nil,x,y,w,#lines*lh+16,classicColors.box)
    for i,line in ipairs(lines) do
        ui.label(line,x+10,y+8+(i-1)*lh,w-20,lh,classicColors.hint,1.05,"left","default-bold")
    end
end

function ui.panel(width,height,logoHeight)
    logoHeight=logoHeight or 162
    local left,top=ui.panelLeft(width),ui.top(height,logoHeight)
    lastCenter=left+width/2
    ui.background(left,top,width,height)
    if logoHeight==0 then return left,top end
    local y=top-logoGap-logoHeight
    if ui.classic() then
        -- the gothic "Dyom" over the box
        local text="Dyom"
        local size=math.min(logoHeight*0.5,70)
        local factor=size*scale/math.max(1,dxGetFontHeight(1,"diploma"))
        local x1,y1,x2,y2=(left-16)*scale,(top-logoGap-size*1.3)*scale,(left+width)*scale,(top-logoGap+4)*scale
        for _,o in ipairs({{-2,0},{2,0},{0,-2},{0,2}}) do
            dxDrawText(text,x1+o[1],y1+o[2],x2+o[1],y2+o[2],shadow,factor,"diploma","left","bottom",false,false)
        end
        dxDrawText(text,x1,y1,x2,y2,tocolor(245,245,245),factor,"diploma","left","bottom",false,false)
        return left,top
    end
    if materials.logo then
        local iw,ih=dxGetMaterialSize(materials.logo)
        local lw=logoHeight*iw/ih
        local x=(ui.screenWidth-lw)/2
        for offset=3,1,-1 do
            surface(materials.logo,x,y+offset,lw,logoHeight,tocolor(0,0,0,100-20*offset))
        end
        surface(materials.logo,x,y,lw,logoHeight,tocolor(255,255,255))
    else
        ui.label("MTA DYOM",left,y,width,logoHeight,ui.white,1.5,"center")
    end
    return left,top
end

-- Secondary pages share the compact title bar from the play screen.
function ui.subpanel(title,width,height,subtitle)
    local x,y=ui.panel(width,height,ui.classic() and 162 or 0)
    ui.title(title,x,y,width,40,subtitle)
    if not ui.classic() then ui.button("back","×",x+width-28,y+3,28,28,"link") end
    return x,y
end

-- Outline icons from the menu prototype.
local icons={
    movement="M12 2v20M2 12h20M8 6l4-4 4 4M8 18l4 4 4-4M6 8l-4 4 4 4M18 8l4 4-4 4",
    world="M3 12a9 9 0 1 1 18 0 9 9 0 1 1 -18 0M3 12h18M12 3q-8 9 0 18q8-9 0-18",
    player="M8 7a4 4 0 1 1 8 0 4 4 0 1 1 -8 0M4 21q0-7 8-7t8 7z",
    debug="M3 12h5l3-9 3 18 3-9h4",
    design="M6 8a3 3 0 1 1 6 0 3 3 0 1 1 -6 0M2 20q0-6 7-6t7 6M18 6v6M15 9h6",
    star="M12 2 L15 8.6 L22 9.5 L17 14.5 L18.2 22 L12 18.5 L5.8 22 L7 14.5 L2 9.5 L9 8.6 Z",
    mission="M11 5H6a2 2 0 0 0 -2 2v11a2 2 0 0 0 2 2h11a2 2 0 0 0 2-2v-5m-1.414-9.414a2 2 0 1 1 2.828 2.828L11.828 15H9v-2.828l8.586-8.586z",
    chevron="M9 5l7 7-7 7",
    left="M15 5l-7 7 7 7",
    down="M5 9l7 7 7-7",
    search="M4 10.5a6.5 6.5 0 1 1 13 0 6.5 6.5 0 1 1 -13 0M15.500 15.500L21 21",
    filled="M12 2 L15 8.6 L22 9.5 L17 14.5 L18.2 22 L12 18.5 L5.8 22 L7 14.5 L2 9.5 L9 8.6 Z",
    close="M6 6l12 12M18 6L6 18",
    missions="M14.752 11.168l-3.197-2.132A1 1 0 0 0 10 9.87v4.263a1 1 0 0 0 1.555.832l3.197-2.132a1 1 0 0 0 0-1.664z M21 12a9 9 0 1 1 -18 0 9 9 0 0 1 18 0z",
    legacy="M12 8v4l3 3m6-3a9 9 0 1 1 -18 0 9 9 0 0 1 18 0z",
    replay="M15 10l4.553-2.276A1 1 0 0 1 21 8.618v6.764a1 1 0 0 1 -1.447.894L15 14M5 18h8a2 2 0 0 0 2-2V8a2 2 0 0 0 -2-2H5a2 2 0 0 0 -2 2v8a2 2 0 0 0 2 2z",
    settings="M10.325 4.317c.426-1.756 2.924-1.756 3.35 0a1.724 1.724 0 0 0 2.573 1.066c1.543-.94 3.31.826 2.37 2.37a1.724 1.724 0 0 0 1.065 2.572c1.756.426 1.756 2.924 0 3.35a1.724 1.724 0 0 0 -1.066 2.573c.94 1.543-.826 3.31-2.37 2.37a1.724 1.724 0 0 0 -2.572 1.065c-.426 1.756-2.924 1.756-3.35 0a1.724 1.724 0 0 0 -2.573-1.066c-1.543.94-3.31-.826-2.37-2.37a1.724 1.724 0 0 0 -1.065-2.572c-1.756-.426-1.756-2.924 0-3.35a1.724 1.724 0 0 0 1.066-2.573c-.94-1.543.826-3.31 2.37-2.37.996.608 2.296.07 2.572-1.065z M15 12a3 3 0 1 1 -6 0 3 3 0 0 1 6 0z",
    logout="M17 16l4-4m0 0l-4-4m4 4H7m6 4v1a3 3 0 0 1 -3 3H6a3 3 0 0 1 -3-3V7a3 3 0 0 1 3-3h4a3 3 0 0 1 3 3v1",
}
function ui.icon(name,x,y,size,color)
    if not svgCreate or ui.classic() then return end
    if materials[name]==nil then
        local xml='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="'..(name=="filled" and "#fff" or "none")..'" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="'..icons[name]..'"/></svg>'
        materials[name]=svgCreate(48,48,xml) or false
    end
    if materials[name] then put(materials[name],x*scale,y*scale,size*scale,size*scale,color,48,48); return true end
end
