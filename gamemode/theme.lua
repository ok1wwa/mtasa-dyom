-- Shared drawing and hit testing in logical menu units.
local sw,sh=guiGetScreenSize()
local scale=math.min(sw/800,sh/740,1.9)*0.70
local ui={
    scale=scale, width=410, screenWidth=sw/scale, screenHeight=sh/scale,
    white=tocolor(230,234,245), gold=tocolor(117,151,255), soft=tocolor(164,177,207),
    ink=tocolor(255,255,255), star=tocolor(245,184,46), danger=tocolor(255,138,155),
    green=tocolor(78,215,164), border=tocolor(40,48,68)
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
    window={"0f131d","262e42",10,0.96}, header={"121623","242c40",7},
    panel={"181d2b","283044",8}, inset={"0c1018","262e42",6},
    focus={"0c1018","5b82ff",6}, row={"21283a","323c54",6},
    hover={"2a334a","506491",6}, selected={"1d2c54","5b82ff",6},
    main={"436cf0","5a81ff",6,1,"3358d4"}, hot={"527af7","7294ff",6,1,"3f66e6"},
    danger={"4a1f28","8f3445",6}, warning={"672633","c64c64",6},
    badge={"3b63e6","5b82ff",4}, tag={"151c2e","2c3a5e",5}, online={"34d399","34d399",4},
}
local function color(hex,opacity)
    return tocolor(tonumber(hex:sub(1,2),16),tonumber(hex:sub(3,4),16),tonumber(hex:sub(5,6),16),math.floor((opacity or 1)*255))
end
for _,v in pairs(palette) do v.fill,v.edge=color(v[1],v[4]),color(v[2]) end

function ui.open()
    if materials.font then return end
    materials.logo=dxCreateTexture("client/ui/dyom-logo.png","argb",true,"clamp")
    local size=math.max(7,math.floor(10*scale+0.5))
    materials.font=dxCreateFont("client/ui/Poppins-Bold.ttf",size,false,"antialiased") or "default-bold"
    materials.regular=dxCreateFont("client/ui/Poppins-Regular.ttf",size,false,"antialiased") or "default"
end

function ui.close()
    focused=nil
    for key,item in pairs(materials) do
        if isElement(item) then destroyElement(item) end
        materials[key]=nil
    end
end

function ui.begin(targets)
    buttons=targets
    local x,y=getCursorPosition()
    -- the help window lies over the menu: what is under it does not react to the cursor
    if DyomHelp and DyomHelp.isOpen() then x,y=nil,nil end
    mx,my=x and x*sw/scale,y and y*sh/scale
end

function ui.over(x,y,w,h)
    return mx and mx>=x and mx<x+w and my>=y and my<y+h
end

local function surface(mat,x,y,w,h,tint)
    if mat then dxDrawImage(x*scale,y*scale,w*scale,h*scale,mat,0,0,0,tint)
    else dxDrawRectangle(x*scale,y*scale,w*scale,h*scale,tint) end
end

function ui.box(style,x,y,w,h)
    if ui.classic() then
        if style=="window" then surface(nil,x,y,w,h,classicColors.box) end
        return
    end
    local v=palette[style]
    local a,b=math.ceil(w*scale),math.ceil(h*scale)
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
    if materials[key] then return surface(materials[key],x,y,w,h,ui.ink) end
    surface(nil,x,y,w,h,v.edge)
    surface(nil,x+1,y+1,w-2,h-2,v.fill)
end

function ui.rule(x,y,w)
    if ui.classic() then return end
    dxDrawRectangle(x*scale,math.floor(y*scale),w*scale,math.max(1,math.floor(scale)),ui.border)
end

local function fontSize(size,font)
    if not ui.classic() and materials.font then
        local face=font=="default" and materials.regular or materials.font
        if type(face)~="string" then return size,face end
    end
    return size*scale,font or "default-bold"
end

function ui.measure(text,size,font)
    return dxGetTextWidth(text,fontSize(size,font))/scale
end

function ui.label(text,x,y,w,h,col,size,align,font)
    local left,top,right,bottom=x*scale,y*scale,(x+w)*scale,(y+h)*scale
    font,align=font or "default-bold",align or "left"
    local factor
    factor,font=fontSize(size,font)
    local natural=dxGetTextWidth(text,factor,font)
    if natural>w*scale then
        local ratio=w*scale/natural
        factor=factor*math.max(0.74,ratio)
        if ratio<0.74 then
            local low,high=0,utf8.len(text)
            while low<high do
                local mid=math.ceil((low+high)/2)
                if dxGetTextWidth(utf8.sub(text,1,mid).."...",factor,font)<=w*scale then low=mid
                else high=mid-1 end
            end
            text=utf8.sub(text,1,low).."..."
        end
    end
    if ui.classic() then
        -- DYOM's text: bold, outlined in black on every side
        col=ui.color(col)
        for _,o in ipairs({{-1,0},{1,0},{0,-1},{0,1}}) do
            dxDrawText(text,left+o[1],top+o[2],right+o[1],bottom+o[2],shadow,factor,font,align,"center",true)
        end
    end
    dxDrawText(text,left,top,right,bottom,col,factor,font,align,"center",true)
end

function ui.title(text,x,y,w,reserved)
    if ui.classic() then
        return ui.label(text,x,y,w,38,classicColors.header,1.3,"center","default-bold")
    end
    ui.box("header",x-14,y-4,w+28,44)
    ui.box("badge",x,y+5,26,26)
    ui.label("M",x,y+5,26,26,ui.ink,1.03,"center")
    ui.label(text,x+37,y,w-40-(reserved or 0),36,ui.ink,1.12)
end

-- Keep native editing, masking, IME, clipboard and Tab focus. Draw the
-- field in menu colours; the password never goes through DX unmasked.
function ui.styleEdit(e)
    if not guiSetAlpha or not guiEditGetCaretIndex then return end
    guiSetAlpha(e,0)
    addEventHandler("onClientGUIFocus",e,function() focused=e end,false)
    addEventHandler("onClientGUIBlur",e,function() if focused==e then focused=nil end end,false)
end

function ui.edit(e,x,y,w,h,placeholder,mask)
    if not guiSetAlpha or not guiEditGetCaretIndex then return end
    local active=focused==e
    if ui.classic() then surface(nil,x,y,w,h,classicColors.box)
    else ui.box(active and "focus" or "inset",x,y,w,h) end
    local text=guiGetText(e)
    local n=utf8.len(text)
    local caret=active and guiEditGetCaretIndex(e) or n
    if mask then text=string.rep("*",n) end
    local start=1
    while start<=caret and ui.measure(utf8.sub(text,start,caret),1,"default")>w-24 do start=start+1 end
    local visible=utf8.sub(text,start)
    local size,font=fontSize(1,"default")
    dxDrawText(n==0 and placeholder or visible,(x+11)*scale,y*scale,(x+w-10)*scale,(y+h)*scale,
        n==0 and ui.soft or ui.white,size,font,"left","center",true)
    if active and getTickCount()%1100<600 then
        local offset=caret>=start and ui.measure(utf8.sub(text,start,caret),1,"default") or 0
        surface(nil,x+11+offset,y+8,1.5,h-16,ui.white)
    end
end

local sliderTrack=tocolor(65,78,111)
function ui.slider(id,x,y,w,fraction,caption,enabled)
    local color=enabled and ui.gold or ui.soft
    if ui.classic() then color=enabled and classicColors.selected or classicColors.disabled end
    buttons[#buttons+1]={id,(x-5)*scale,y*scale,(w+10)*scale,37*scale,slider=true}
    dxDrawRectangle(x*scale,(y+17)*scale,w*scale,3*scale,ui.classic() and classicColors.item or sliderTrack)
    dxDrawRectangle(x*scale,(y+17)*scale,w*fraction*scale,3*scale,color)
    dxDrawRectangle((x+w*fraction-4)*scale,(y+10)*scale,8*scale,17*scale,color)
    ui.label(caption,x+w+4,y,52,37,enabled and ui.white or ui.soft,1.14,"center")
end

function ui.fovLabel()
    return ui.tr("Field of view","Pole widzenia").." (FOV)"
end

-- Classic: no bars or boxes, only the text: DYOM's blue for an item, light blue under the cursor or selected,
-- white for a value. The hit box is the same as in the modern look.
local function classicButton(id,text,x,y,w,h,style,over)
    local active=over or style=="selected" or style=="selectedNav"
    buttons[#buttons+1]={id,x*scale,y*scale,w*scale,h*scale}
    if text~="" then
        local color=active and classicColors.selected or (style=="value" and classicColors.hint)
            or (style=="link" and classicColors.section) or classicColors.item
        local size=(style=="link" and 0.95) or (style=="nav" or style=="selectedNav") and 1.3 or 1.18
        ui.label(text,x+4,y,w-8,h,color,size,"center","default-bold")
    end
    return active
end

function ui.button(id,text,x,y,w,h,style)
    local over=ui.over(x,y,w,h)
    if over then dyomHover("menu:"..x..":"..y) end
    if ui.classic() then return classicButton(id,text,x,y,w,h,style,over) end
    local active=over or style=="selected" or style=="selectedNav"
    local danger=style=="danger" or id=="delete" or id=="logout"
    local primary=style=="main" or style=="selectedNav"
    local face=danger and (over and "warning" or "danger") or primary and (over and "hot" or "main")
        or style=="selected" and "selected" or over and "hover" or "row"
    if style~="link" or over then ui.box(face,x,y,w,h) end
    buttons[#buttons+1]={id,x*scale,y*scale,w*scale,h*scale}
    local col=danger and ui.danger or style=="link" and ui.gold or active and ui.ink or ui.white
    if text~="" then ui.label(text,x+5,y,w-10,h,col,style=="link" and 0.92 or 1.02,"center") end
    return active
end

function ui.checkbox(id,text,x,y,w,h,checked,enabled)
    if ui.classic() then
        local active=enabled and ui.button(id,"",x,y,w,h,"row")
        local color=active and classicColors.selected or enabled and classicColors.item or classicColors.disabled
        return ui.label((checked and "[x]  " or "[  ]  ")..text,x+6,y,w-12,h,color,1.15,"left","default-bold")
    end
    if enabled then
        buttons[#buttons+1]={id,x*scale,y*scale,w*scale,h*scale}
        if ui.over(x,y,w,h) then dyomHover("menu:"..x..":"..y) end
    end
    local top=y+(h-17)/2
    ui.box(checked and "badge" or "inset",x+5,top,17,17)
    if checked then
        dxDrawLine((x+9)*scale,(top+9)*scale,(x+12)*scale,(top+12)*scale,ui.ink,2*scale)
        dxDrawLine((x+12)*scale,(top+12)*scale,(x+18)*scale,(top+5)*scale,ui.ink,2*scale)
    end
    ui.label(text,x+29,y,w-32,h,enabled and ui.white or ui.soft,0.98,"left","default")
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
function ui.back(bottom,id)
    local center=lastCenter or ui.screenWidth/2
    ui.rule(center-144,bottom-51,288)
    ui.button(id or "back",ui.tr("Back","Wróć"),center-68,bottom-43,136,32,"back")
end

function ui.top(height,logoHeight)
    return (ui.screenHeight-height+logoHeight+logoGap)/2
end

function ui.background(left,top,width,height)
    if ui.classic() then return surface(nil,left-16,top-6,width+32,height+12,classicColors.box) end
    ui.box("window",left-16,top-6,width+32,height+12)
end

-- where a panel of this width starts: centred, or (classic) at the left like DYOM's menus
function ui.panelLeft(width)
    if ui.classic() then return math.floor(ui.screenWidth*0.035)+16 end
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
function ui.subpanel(title,width,height)
    local x,y=ui.panel(width,height,ui.classic() and 162 or 0)
    ui.title(title,x,y,width,40)
    if not ui.classic() then ui.button("back","×",x+width-30,y+3,30,30,"row") end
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
    missions="M14.752 11.168l-3.197-2.132A1 1 0 0 0 10 9.87v4.263a1 1 0 0 0 1.555.832l3.197-2.132a1 1 0 0 0 0-1.664z M21 12a9 9 0 1 1 -18 0 9 9 0 0 1 18 0z",
    legacy="M12 8v4l3 3m6-3a9 9 0 1 1 -18 0 9 9 0 0 1 18 0z",
    replay="M15 10l4.553-2.276A1 1 0 0 1 21 8.618v6.764a1 1 0 0 1 -1.447.894L15 14M5 18h8a2 2 0 0 0 2-2V8a2 2 0 0 0 -2-2H5a2 2 0 0 0 -2 2v8a2 2 0 0 0 2 2z",
    settings="M10.325 4.317c.426-1.756 2.924-1.756 3.35 0a1.724 1.724 0 0 0 2.573 1.066c1.543-.94 3.31.826 2.37 2.37a1.724 1.724 0 0 0 1.065 2.572c1.756.426 1.756 2.924 0 3.35a1.724 1.724 0 0 0 -1.066 2.573c.94 1.543-.826 3.31-2.37 2.37a1.724 1.724 0 0 0 -2.572 1.065c-.426 1.756-2.924 1.756-3.35 0a1.724 1.724 0 0 0 -2.573-1.066c-1.543.94-3.31-.826-2.37-2.37a1.724 1.724 0 0 0 -1.065-2.572c-1.756-.426-1.756-2.924 0-3.35a1.724 1.724 0 0 0 1.066-2.573c-.94-1.543.826-3.31 2.37-2.37.996.608 2.296.07 2.572-1.065z M15 12a3 3 0 1 1 -6 0 3 3 0 0 1 6 0z",
    logout="M17 16l4-4m0 0l-4-4m4 4H7m6 4v1a3 3 0 0 1 -3 3H6a3 3 0 0 1 -3-3V7a3 3 0 0 1 3-3h4a3 3 0 0 1 3 3v1",
}
function ui.icon(name,x,y,size,color)
    if not svgCreate or ui.classic() then return end
    if materials[name]==nil then
        local xml='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="none" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="'..icons[name]..'"/></svg>'
        materials[name]=svgCreate(48,48,xml) or false
    end
    if materials[name] then surface(materials[name],x,y,size,size,color); return true end
end
