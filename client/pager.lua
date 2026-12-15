-- Screen coordinates are relative to the 320-unit wide face of each pager.
local skins = {
    ["Beeper 220"] = {image="classic",height=148,left=33,top=29,width=252,size=32},
    Blue = {image="blue",height=251,left=25,top=85,width=270,size=42},
    ["Sumo Wordman"] = {image="red",height=182,left=41,top=53,width=238,size=40}
}
local active
local function clear()
    if active and active.screen then destroyElement(active.screen) end
    active = nil
end

for _,event in ipairs({"dyom:objective","dyom:started","dyom:ended","dyom:banner"}) do
    addEventHandler(event,resourceRoot,clear)
end

addEvent("dyom:pager",true)
addEventHandler("dyom:pager",resourceRoot,function(data,elapsed)
    clear()
    if elapsed >= data.duration then return end
    local skin = skins[data.skin] or skins["Beeper 220"]
    local text = DyomText.strip(DyomMissionAssets.translate(data.text,data.translations)):gsub("[\r\n]+"," ")
    local fontScale = skin.size * 1.5 / dxGetFontHeight(1,"default-bold")
    active = {
        skin=skin, image="client/ui/pager/"..skin.image..".png",
        start=getTickCount()-elapsed, duration=data.duration, fade=math.min(400,data.duration*0.2),
        text=text, fontScale=fontScale, width=dxGetTextWidth(text,fontScale,"default-bold"),
        screen=dxCreateRenderTarget(skin.width*2,skin.size*2,true)
    }
end)

addEventHandler("onClientRender",root,function()
    local p = active
    if not p then return end
    local age = getTickCount()-p.start
    if age >= p.duration then return clear() end
    local t = math.min(1,age/p.fade,(p.duration-age)/p.fade)
    local visibility = t*t*(3-2*t)
    local alpha = math.floor(255*visibility)
    local sw,sh = guiGetScreenSize()
    local scale = math.min(sw/1100,sh/800)
    local skin = p.skin
    local x,y = -320*scale*(1-visibility)+sw*0.025*visibility,sh*0.19
    local tint = tocolor(255,255,255,alpha)
    dxDrawImage(x,y,320*scale,skin.height*scale,p.image,0,0,0,tint)
    if age <= p.fade or age >= p.duration-p.fade then return end

    -- Clip to the LCD before compositing. One full pass, including translated messages.
    local progress = (age-p.fade)/(p.duration-2*p.fade)
    local w,h = skin.width*2,skin.size*2
    local offset = w-(w+p.width)*progress
    local left,top = x+skin.left*scale,y+skin.top*scale
    if p.screen and dxSetRenderTarget(p.screen,true) then
        dxSetBlendMode("modulate_add")
        dxDrawText(p.text,offset,0,w+p.width,h,tocolor(255,255,255),p.fontScale,"default-bold","left","center",false,false,false,false,true)
        dxSetBlendMode("blend")
        dxSetRenderTarget()
        dxDrawImage(left,top,skin.width*scale,skin.size*scale,p.screen,0,0,0,tocolor(9,19,24))
    else
        -- Low video memory: draw only whole characters inside the LCD.
        for i=1,utf8.len(p.text) do
            local char = utf8.sub(p.text,i,i)
            local width = dxGetTextWidth(char,p.fontScale,"default-bold")
            if offset+width > w then break end
            if offset >= 0 then
                dxDrawText(char,left+offset*scale/2,top,left+skin.width*scale,top+skin.size*scale,
                    tocolor(9,19,24),p.fontScale*scale/2,"default-bold","left","center",true)
            end
            offset = offset+width
        end
    end
end)
