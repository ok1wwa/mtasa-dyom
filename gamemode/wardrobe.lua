-- Local preview, saved on the authenticated account only on Apply.
DyomWardrobe={}
local W,ui,P,D=DyomWardrobe,DyomMenuUI,DyomAssetPreview,DyomOptions
local saved={clothes=D.defaultCJ,fat=0,muscle=0}
local state
local sw,sh=guiGetScreenSize()
local feedWidth=math.min(1280,sw)
local feedHeight=math.floor(sh*feedWidth/sw)

local function load(look)
    local s=state
    s.fat,s.muscle,s.pieces=look.fat,look.muscle,{}
    for _,piece in ipairs(D.clothing(look.clothes)) do s.pieces[piece[1]]=piece end
    s.dirty,s.message=true,nil
end

local function clothes()
    local items={}
    for i=0,17 do
        local piece=state.pieces[i]
        if piece then items[#items+1]=table.concat(piece,",") end
    end
    return table.concat(items,";")
end

addEvent("dyom:cj",true)
addEventHandler("dyom:cj",resourceRoot,function(look,confirmed)
    if look then saved=look end
    if state and state.saving then
        state.saving=nil
        if look and (state.fat~=look.fat or state.muscle~=look.muscle or clothes()~=look.clothes) then return end
        state.message=confirmed and ui.tr("Saved","Zapisano") or ui.tr("Could not save","Nie udało się zapisać")
    end
end)

function W.active() return state~=nil end
function W.open()
    state={slot=0,feed=dxCreateScreenSource(feedWidth,feedHeight)}
    load(saved)
    local size=sh*0.68
    P.prepareStage(state,{w=size,h=size+82},180,false)
    state.stage.level=true
    P.model(state,"ped",0)
end

function W.close()
    if not state then return end
    P.releaseStage(state)
    if isElement(state.feed) then destroyElement(state.feed) end
    state=nil
end

addEventHandler("onClientPreRender",root,function(ms)
    local s=state
    if not s then return end
    P.drawStage(s,ms)
    if s.dirty and isElement(s.element) and isElementStreamedIn(s.element) then
        DyomPlayerPreview.style(s.element,clothes(),s.fat,s.muscle)
        s.dirty=false
    end
end)

addEventHandler("onClientHUDRender",root,function()
    if state and state.feed then state.ready=dxUpdateScreenSource(state.feed,true) end
end)

function W.draw()
    local s,tr=state,ui.tr
    local x,y=ui.subpanel(tr("CJ appearance","Wygląd CJ-a"),764,532)
    ui.box("panel",x,y+58,388,396)
    ui.box("inset",x+404,y+58,360,360)
    if s.ready and isElement(s.element) then
        local size=feedHeight*0.68
        dxDrawImageSection((x+410)*ui.scale,(y+64)*ui.scale,348*ui.scale,348*ui.scale,
            (feedWidth-size)/2,(feedHeight-size)/2,size,size,s.feed)
    elseif not s.feed or not isElement(s.element) then
        ui.label(tr("Preview unavailable","Podgląd niedostępny"),x+404,y+215,360,40,ui.soft,1,"center")
    end
    local function step(i,id,title,text)
        local top=y+71+(i-1)*76
        ui.label(title,x+15,top,350,28,ui.soft,1,"left","default")
        ui.box("inset",x+63,top+29,262,38)
        ui.button(id.."-","<",x+15,top+29,42,38,"row")
        ui.label(text,x+68,top+29,252,38,ui.white,1,"center")
        ui.button(id.."+",">",x+331,top+29,42,38,"row")
    end
    local piece=s.pieces[s.slot]
    step(1,"slot",tr("Category","Kategoria"),getClothesTypeName(s.slot) or tostring(s.slot))
    step(2,"item",tr("Clothing","Ubranie"),piece and piece[2] or tr("Default","Domyślne"))
    step(3,"fat",tr("Fat","Tkanka tłuszczowa"),("%d%%"):format(s.fat/10))
    step(4,"muscle",tr("Muscle","Mięśnie"),("%d%%"):format(s.muscle/10))
    ui.button("reset",tr("Restore defaults","Przywróć domyślne"),x+15,y+393,358,42,"row")
    ui.button("rotate-","<",x+404,y+426,42,32,"row")
    ui.label(tr("Rotate","Obróć"),x+454,y+426,260,32,ui.soft,1,"center","default")
    ui.button("rotate+",">",x+722,y+426,42,32,"row")
    ui.button("back",tr("Back","Wróć"),x,y+475,160,40,"row")
    ui.label(s.message or "",x+168,y+475,400,40,ui.gold,1,"center")
    ui.button("save",tr("Apply","Zastosuj"),x+574,y+475,190,40,"main")
end

function W.choose(id)
    local s=state
    local step=id:sub(-1)=="+" and 1 or -1
    local key=id:sub(1,-2)
    if id=="save" then
        s.message=nil
        s.saving=triggerServerEvent("dyom:cj",resourceRoot,clothes(),s.fat,s.muscle)
        return
    end
    if id=="reset" then return load({clothes=D.defaultCJ,fat=0,muscle=0}) end
    if key=="rotate" then s.stage.yaw=(s.stage.yaw+step*30)%360; return end
    if key=="slot" then s.slot=(s.slot+step)%18; return end
    if key=="item" then
        local items,idx,old={},0,s.pieces[s.slot]
        while true do
            local texture,model=getClothesByTypeIndex(s.slot,#items)
            if not texture or not model then break end
            items[#items+1]={s.slot,texture,model}
            if old and texture==old[2] and model==old[3] then idx=#items end
        end
        s.pieces[s.slot]=items[(idx+step)%(#items+1)]
    elseif key=="fat" or key=="muscle" then s[key]=math.max(0,math.min(1000,s[key]+step*50)) end
    s.dirty,s.message=true,nil
end
