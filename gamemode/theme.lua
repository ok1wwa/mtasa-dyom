-- Shared drawing and hit testing in logical menu units.
local sw,sh=guiGetScreenSize()
local scale=math.min(sw/800,sh/740,1.9)*0.70
local ui={
    scale=scale, width=410, screenWidth=sw/scale, screenHeight=sh/scale,
    white=tocolor(255,239,210), gold=tocolor(255,199,46), soft=tocolor(226,224,219),
    ink=tocolor(10,8,5)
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
-- the colour a modern colour stands for in classic (no gold bars: dark "ink" text on one would be unreadable)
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
local buttons,mx,my
local display,displayScale

function ui.open()
    if display then return end
    for key,path in pairs({logo="dyom-logo",panel="menu-charcoal",bar="menu-gold"}) do
        materials[key]=dxCreateTexture("client/ui/"..path..".png","argb",true,"clamp")
    end
    materials.font=dxCreateFont("client/ui/Bungee-Regular.ttf",math.ceil(24*scale),false,"antialiased")
    display=materials.font or "default-bold"
    -- Match the reference line width even when MTA falls back to a system font.
    displayScale=193*scale/math.max(1,dxGetTextWidth("PLAY MISSIONS",1,display))
end

function ui.close()
    for key,item in pairs(materials) do
        if isElement(item) then destroyElement(item) end
        materials[key]=nil
    end
    display=nil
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

function ui.rule(x,y,w)
    if ui.classic() then return end
    dxDrawRectangle(x*scale,math.floor(y*scale),w*scale,math.max(1,math.floor(scale)),tocolor(225,219,207,118))
end

function ui.label(text,x,y,w,h,col,size,align,font)
    local left,top,right,bottom=x*scale,y*scale,(x+w)*scale,(y+h)*scale
    font,align=font or "default-bold",align or "left"
    local factor=size*scale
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
    elseif col~=ui.ink then
        dxDrawText(text,left+1,top+1,right+1,bottom+1,shadow,factor,font,align,"center",true)
    end
    dxDrawText(text,left,top,right,bottom,col,factor,font,align,"center",true)
end

local function headline(text,x,y,w,h,col,size)
    if ui.classic() then return ui.label(text,x,y,w,h,col,1.2*size,"center","default-bold") end
    ui.label(materials.font and text or utf8.upper(text),x,y,w,h,col,
        size*displayScale/scale,"center",display)
end

function ui.title(text,x,y,w)
    if ui.classic() then
        -- DYOM's box header: plain white bold text
        return ui.label(text,x,y,w,38,classicColors.header,1.3,"center","default-bold")
    end
    headline(text,x,y,w,38,ui.white,1.05)
    ui.rule(x+8,y+40,w-16)
end

local sliderTrack=tocolor(255,245,219,75)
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
    local active=over or style=="selected"
    local nav=style=="nav" or style=="selectedNav"
    if nav then active=style=="selectedNav" end
    if style=="selected" and mx and not over then
        -- Keep a selected row distinct from the item under the cursor.
        surface(nil,x,y,w,h,tocolor(255,199,46,42))
        surface(nil,x,y,4,h,ui.gold)
        active=false
    elseif active then
        surface(materials.bar,x,y,w,h,materials.bar and tocolor(255,255,255) or ui.gold)
    elseif style=="row" or style=="value" then
        surface(nil,x,y,w,h,tocolor(255,245,219,15))
    end
    buttons[#buttons+1]={id,x*scale,y*scale,w*scale,h*scale}
    local color=active and ui.ink or style=="main" and ui.gold or ui.white
    if text~="" then
        if nav and active then
            local tw=math.min(w-60,dxGetTextWidth(text,displayScale,display)/scale)
            local a,b=(x+(w-tw)/2-27)*scale,(y+h/2)*scale
            dxDrawPrimitive("trianglelist",false,{a,b-9*scale,ui.ink},{a+13*scale,b,ui.ink},{a,b+9*scale,ui.ink})
        end
        if style=="value" then ui.label(text,x+6,y,w-12,h,color,1.15,"center")
        elseif nav and dxGetTextWidth(text,displayScale,display)>(w-60)*scale then
            headline(text,x+30,y,w-60,h,color,1)
        else headline(text,x,y,w,h,color,nav and 1 or style=="link" and 0.75 or 0.84) end
    end
    return active
end

function ui.checkbox(id,text,x,y,w,h,checked,enabled)
    if ui.classic() then
        local active=enabled and ui.button(id,"",x,y,w,h,"row")
        local color=active and classicColors.selected or enabled and classicColors.item or classicColors.disabled
        return ui.label((checked and "[x]  " or "[  ]  ")..text,x+6,y,w-12,h,color,1.15,"left","default-bold")
    end
    local active=enabled and ui.button(id,"",x,y,w,h,"row")
    local color=active and ui.ink or enabled and ui.white or ui.soft
    local top=y+(h-18)/2
    surface(nil,x+10,top,18,18,checked and (active and ui.ink or ui.gold) or color)
    if checked then
        local tick=active and ui.gold or ui.ink
        dxDrawLine((x+13)*scale,(top+9)*scale,(x+18)*scale,(top+14)*scale,tick,2*scale)
        dxDrawLine((x+18)*scale,(top+14)*scale,(x+25)*scale,(top+4)*scale,tick,2*scale)
    else
        surface(nil,x+12,top+2,14,14,ui.ink)
    end
    ui.label(text,x+36,y,w-42,h,color,1.15)
end

-- Animated activity indicator, deliberately without a click target or fake percentage.
function ui.loading(x,y,w,h)
    if ui.classic() then
        local dots=math.floor(getTickCount()/400)%4
        return ui.label(ui.tr("Loading","Ładowanie")..string.rep(".",dots),x,y,w,h,classicColors.selected,1.18,"center","default-bold")
    end
    surface(materials.bar,x,y,w,h,materials.bar and tocolor(255,255,255) or ui.gold)
    headline(ui.tr("Loading...","Ładowanie..."),x,y,w,h,ui.ink,0.84)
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
    surface(materials.panel,left-16,top-6,width+32,height+12,
        materials.panel and tocolor(255,255,255,244) or tocolor(12,12,12,244))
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
        headline("MTA DYOM",left,y,width,logoHeight,ui.white,1.5)
    end
    return left,top
end
