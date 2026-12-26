-- Lua 5.1, from the resource root. Native controls and catalogue stage are mocked.
dofile("modules/options.lua")
dofile("client/animations.lua")
dofile("client/editor_skin_names.lua")
local function noop() end
addEvent=noop
local function element(kind,text)
    return {kind=kind,text=text,enabled=true,events={},items={}}
end
root,resourceRoot=element(),element()
function addEventHandler(name,target,fn)
    local previous=target.events[name]
    target.events[name]=previous and function(...) previous(...); fn(...) end or fn
end
local function fire(e,name,...) return e.events[name](...) end
function guiGetScreenSize() return 960,600 end
function guiGetText(e) return e.text end
function guiSetText(e,v)
    e.text=v
    if e.events.onClientGUIChanged then fire(e,"onClientGUIChanged") end
end
function guiGetEnabled(e) return e.enabled end
function guiSetEnabled(e,v) e.enabled=v end
function guiGetVisible(e) return e.visible end
function guiSetVisible(e,v) e.visible=v end
function guiSetAlpha(e,v) e.alpha=v end
function getElementType(e) return e.kind end
function guiComboBoxAddItem(e,s) table.insert(e.items,s); return #e.items-1 end
function guiComboBoxClear(e) e.items={} end
function guiComboBoxGetItemCount(e) return #e.items end
function guiComboBoxSetSelected(e,i) e.selected=i end
function guiComboBoxGetSelected(e) return e.selected end
function guiComboBoxSetOpen(e,v) e.open=v end
guiSetFont,guiLabelSetColor,guiBringToFront,guiLabelSetHorizontalAlign=noop,noop,noop,noop
function getClothesTypeName(slot) return "Slot "..slot end
function getClothesByTypeIndex(slot,i) if i==0 then return "tex"..slot,"model" end end
local sliders,buttons,menus,edits={},{},{},{}
DyomLayout={
    window={visible=true},player={},setButtonActive=noop,
    registerPlayerSlider=function(e,y,change,commit)
        sliders[#sliders+1]={edit=e,change=change,commit=commit}
    end,
    playerPreviewButtonPosition=function() return 480,253,223 end,
    selectedPage=function() return DyomLayout.player end,
}
local stage,releases=nil,0
local ped,camera,clock,mx,my,cancelled=nil,nil,0,0,0,0
function cancelEvent() cancelled=cancelled+1 end
function setCameraMatrix(x,y,z,tx,ty,tz,roll,fov)
    assert(x==tx and (stage.level and z==tz or not stage.level and z>tz) and y<ty)
    camera={x=x,y=y,z=z,zoom=math.tan(math.rad(25))/math.tan(math.rad(fov/2))}
end
setCameraInterior,setElementRotation,dxDrawRectangle=noop,noop,noop
function setPedAnimation(e,block,clip,time,loop,move)
    if clip then
        local found=false
        for _,id in ipairs(DyomAnimations[block]) do if id==clip then found=true end end
        assert(found and time==1000 and loop and not move,clip)
    end
    e.clip=clip
    return true
end
local worldTarget={}
local restored,backgrounds,phase=0,0,nil
function getCameraMatrix() return camera.x,camera.y,camera.z end
function getCameraTarget() return nil end -- simulate the previous camera persisting until the next render
function setCameraTarget(target) assert(target==worldTarget); restored=restored+1 end
function getElementPosition(e)
    if e and e==ped then return e.x or 0,e.y or 0,e.z or 1000 end
    return 0,0,10
end
function setElementPosition(e,x,y,z,warp)
    assert(e==ped and warp==false)
    e.x,e.y,e.z=x,y,z
end
function dxDrawImage(_,_,_,_,source)
    assert(source.hasRadar and phase=="render")
    backgrounds=backgrounds+1
end
destroyElement=noop
dofile("client/editor_asset_preview.lua")
local catalogue=DyomAssetPreview
DyomAssetPreview={
    prepareStage=function(c,viewport,yaw)
        c.stage={yaw=yaw,zoom=1,distance=4,x=0,y=0,z=1000,centerZ=0}
        c.target,c.camera,c.interior=worldTarget,{},0
        stage=c.stage
    end,
    model=function(c) c.element={}; ped=c.element; return c.element end,
    worldReady=catalogue.worldReady,drawStage=catalogue.drawStage,isOpen=catalogue.isOpen,
    releaseStage=function(c) releases=releases+1; catalogue.releaseStage(c) end,
}
local function yes() return true end
isCursorShowing,isElementStreamedIn,getKeyState=yes,yes,yes
isMTAWindowActive,dyomCameraBusy,dxDrawText,dxDrawImageSection,tocolor=noop,noop,noop,noop,noop
function isElement(e) return type(e)=="table" end
function dxCreateScreenSource(w,h) return {w=w,h=h} end
function dxUpdateScreenSource(source,now)
    assert(now)
    source.hasRadar=phase=="render"
    if source.hasRadar then assert(source.w==960 and source.h==600 and catalogue.worldReady()) end
    return true
end
function getTickCount() return clock end
function getCursorPosition() return mx,my end
function getPedStat(e,id) return e[id] or 0 end
function setPedStat(e,id,v) e[id]=v end
function getPedClothes(e,id) return e[id] end
function addPedClothes(e,texture,model,id) e[id]=texture end
function removePedClothes(e,id) e[id]=nil end
local bones={[8]=140,[5]=155,[4]=180,[3]=200,[2]=250,[1]=292,[41]=300,[42]=370,[43]=440,[44]=460}
function getPedBonePosition(e,id)
    if id==1 and e.clip then return e.sway or 0,e.travel or 0,1000 end
    if bones[id] then return 0,0,999.95+(300-bones[id])/180 end
    if id==34 then return 0.3,0,1000 end
end
function getScreenFromWorldPosition(x,y,z)
    return 480+(x-camera.x)*180*camera.zoom,300-(z-camera.z)*180*camera.zoom,4
end

dofile("client/inspector.lua")
dofile("client/editor_player_preview.lua")
dofile("client/editor_player_panel.lua")
local V=DyomPlayerPreview
local p={skin=0,health=137,clothes="16,moto,moto",drive=252}
local function preview() V.set(p.skin,p.clothes,0,p.fat,p.muscle) end
local labels,fieldLabels={},{}
function DyomLayout.createFieldLabel(page,text,x,y)
    assert(page==DyomLayout.player)
    labels[text]=y
    local e=element("gui-label",text)
    e.x,e.y=x,y
    fieldLabels[text]=e
    return e
end
local panel=dyomBuildPlayerPanel({
    player=function() return p end,preview=preview,switch=preview,refresh=preview,record=noop,
    button=function(_,text,x,y,w,fn)
        local e=element("gui-button",text)
        e.click,e.y=fn,y
        buttons[text]=e
        return e
    end,
    label=function(_,text,x,y) labels[text]=y; return element("gui-label",text) end,
    edit=function(_,text,x,y)
        local e=element("gui-edit",tostring(text))
        e.x,e.y=x,y
        table.insert(edits,e)
        return e
    end,
    weapon=function(x,y)
        local e=element("gui-combobox")
        e.x,e.y=x,y
        return e
    end,
    combo=function(x,y)
        local e=element("gui-combobox")
        e.x,e.y=x,y
        table.insert(menus,e)
        return e
    end,
})
local walk,category,item=menus[2],menus[3],menus[4]
assert(not labels.Vitals and labels.Armour==labels["Health (1 - 200)"] and labels.Ammo==labels["Main weapon"])
local gap=labels.Armour-buttons["Starting point"].y-26
for title,input in pairs({["Health (1 - 200)"]=edits[1],Armour=panel.armour,["Main weapon"]=panel.weapon,Ammo=panel.ammo}) do
    local caption=fieldLabels[title]
    assert(caption.visible and caption.x==input.x+1 and input.y-caption.y==23)
end
assert(labels.Equipment-panel.armour.y-24==gap and labels.Ammo-labels.Equipment-20==gap)
assert(buttons["Select equipment"].y-panel.ammo.y-24==gap)
assert(panel.equipped.visible and not item.visible and edits[1].text=="137")
guiSetText(edits[1],"250")
fire(edits[1],"onClientGUIAccepted")
assert(edits[1].text=="200" and p.health==200 and edits[1].visible and panel.tab=="General")
fire(edits[1],"onClientGUIBlur")
assert(edits[1].text=="200" and p.health==200)
buttons.Appearance.click()
for _,caption in pairs(fieldLabels) do assert(not caption.visible) end
assert(not panel.equipped.visible and item.visible and item.enabled)
local function frame(ms)
    clock=clock+(ms or 16)
    fire(root,"onClientPreRender",ms or 16)
    phase="hud"
    fire(root,"onClientHUDRender")
    phase="render"
    fire(root,"onClientRender")
    V.draw(100,50,378,false,350)
end
for i=1,5 do frame() end
assert(stage.level and stage.yaw==180)
local function click(y)
    fire(root,"onClientClick","left","down",275,y)
    fire(root,"onClientClick","left","up",275,y)
end
for _,pair in ipairs({{89,1},{165,0},{285,2},{390,3}}) do
    click(pair[1])
    assert(category.selected==pair[2] and item.open)
end
local function close(a,b) return math.abs(a-b)<0.0001 end
frame(175)
assert(close(camera.zoom,2.25) and camera.z<999.95)
frame(175)
assert(close(camera.zoom,3.5) and camera.z<999.4)
buttons["Next  >"].click()
frame()
assert(close(camera.zoom,3.5) and camera.z<999.4)
assert(p.clothes=="3,tex3,model;16,moto,moto")
buttons["<  Previous"].click()
assert(p.clothes=="16,moto,moto")
fire(root,"onClientClick","left","down",275,165)
fire(root,"onClientCursorMove",0,0,350,165)
fire(root,"onClientClick","left","up",350,165)
frame()
assert(stage.yaw~=180 and category.selected==3)
buttons["Reset view"].click()
frame(350)
assert(stage.yaw==180 and close(camera.zoom,3.5))
fire(root,"onClientKey","mouse_wheel_up",true)
assert(cancelled==0)
mx,my=275/960,165/600
fire(root,"onClientKey","mouse_wheel_up",true)
frame(120)
assert(cancelled==1 and close(camera.zoom,3.75))
fire(root,"onClientClick","right","down",275,165)
frame(350)
assert(close(camera.zoom,1) and close(camera.z,999.95))
click(89)
frame(350)
assert(close(camera.zoom,4) and camera.z>1000.7)
for _,pair in ipairs({{4,90},{6,270},{8,0},{9,180},{14,90},{17,180}}) do
    category.selected=pair[1]
    fire(category,"onClientGUIComboBoxAccepted")
    frame(350)
    if pair[1]==17 then assert(close(camera.zoom,1))
    else assert(stage.yaw==pair[2] and camera.zoom>=3) end
    if pair[1]==14 then assert(close(camera.x,0.3)) end
end
buttons["Full body"].click()
frame(350)
assert(close(camera.x,0) and close(camera.zoom,1))
local function showWalk(index)
    walk.selected=index
    fire(walk,"onClientGUIComboBoxAccepted")
    frame()
    assert(ped.clip)
end
for i=0,#walk.items-1 do showWalk(i) end
showWalk(4)
assert(ped.clip=="WALK_rocket")
local startY=camera.y
ped.sway,ped.travel=-0.5,0.04
frame(400)
assert(stage.yaw==90 and close(camera.x,-0.5) and close(camera.y,startY))
buttons["Reset view"].click()
ped.y,ped.sway,ped.travel=-0.2,0.04,-0.6
frame(350)
assert(ped.y==0 and close(camera.y,startY-0.6) and close(camera.x,0))
ped.sway,ped.travel=nil,nil
showWalk(3)
frame(999)
assert(ped.clip=="MuscleWalk")
frame(1)
assert(not ped.clip and close(camera.y,startY))
sliders[2].change(1000)
showWalk(3)
local old=ped
buttons["Reset appearance"].click()
for i=1,5 do frame() end
assert(ped~=old and not ped.clip and p.walk==0 and walk.selected==0 and p.fat==0 and p.muscle==0 and p.clothes==DyomOptions.defaultCJ)
p.clothes="16,moto,moto"
panel.load()
preview()
sliders[1].change(444)
sliders[1].commit()
assert(p.fat==444)
-- Switch immediately from a running portrait to the skin catalogue.
local priorRestores=restored
V.interrupt()
local function releaseCamera(state)
    state.stage.cameraX,state.stage.cameraY,state.stage.cameraZ=getCameraMatrix()
    catalogue.releaseStage(state)
end
local picker={workshopLeft=750}
catalogue.prepareStage(picker,nil,35,true)
assert(picker.target==worldTarget)
releaseCamera(picker)
assert(restored==priorRestores+2 and not catalogue.worldReady())
p.skin=23
panel.load()
preview()
assert(not item.enabled and item.alpha<1 and not sliders[1].edit.enabled and not sliders[2].edit.enabled)
assert(not buttons["Next  >"].enabled and not buttons["Reset appearance"].enabled)
local before=ped
frame()
frame()
assert(catalogue.worldReady() and ped==before)
for i=1,5 do frame() end
assert(ped~=before)
local count=releases
frame(300)
assert(releases==count+1)
local still=backgrounds
-- The release frame still shows the stage. Cover both the delayed camera
-- switch and the following frame with missing world markers.
frame()
assert(backgrounds==still+1 and not catalogue.worldReady())
frame()
assert(backgrounds==still+2 and catalogue.worldReady())
still=backgrounds
for i=1,10 do frame() end
assert(backgrounds==still and releases==count+1)
item.open=false
click(165)
assert(not item.open)
p.skin=0
panel.load()
preview()
assert(item.enabled and item.alpha==1 and p.clothes=="16,moto,moto" and sliders[1].edit.text=="444")
-- Reopening the picker and choosing CJ again must also return to a live background.
for i=1,25 do frame() end
V.interrupt()
releaseCamera({stage={},target=worldTarget,camera={},interior=0})
before=ped
panel.load()
preview()
frame()
frame()
assert(ped==before)
for i=1,25 do frame() end
assert(ped~=before)
still=backgrounds
frame()
assert(still==backgrounds)
-- Cached portraits keep their hit regions even when the game camera has moved.
camera=nil
click(89)
assert(item.open and category.selected==1)
for i=1,25 do frame() end
assert(close(camera.zoom,4))
-- A new focus request during restoration must wait for a clean world frame.
frame(250)
assert(not catalogue.worldReady())
before=ped
V.focus(3)
frame()
frame()
assert(ped==before and catalogue.worldReady())
frame()
frame(350)
assert(ped~=before and close(camera.zoom,3.5))
buttons.Skills.click()
assert(releases>=2 and not item.visible and sliders[4].edit.visible)
local mode=menus[5]
for index,amount in ipairs({0,500,1000,252}) do
    mode.selected=index%4
    fire(mode,"onClientGUIComboBoxAccepted")
    assert(sliders[4].edit.text==tostring(amount) and sliders[4].edit.enabled==(index==4))
end
buttons["Reset skills"].click()
assert(p.drive==500 and p.drivePreset=="manual")
p={skin=0,health=83,muscle=880,drivePreset="expert"}
panel.load()
assert(edits[1].text=="83" and sliders[2].edit.text=="880" and not sliders[4].edit.enabled)
buttons.General.click()
assert(panel.equipped.visible and not sliders[4].edit.visible)
print("Player layout, camera handoff, cached picking, zoom, walk previews, resets and CJ restrictions passed.")

-- Alt-tab while the animation browser is open. The old preview ped is
-- destroyed. The new ped must start the same clip without another click.
function setPedAnimation(e,block,clip,time)
    assert(block=="DANCING" and clip=="dance_loop" and time==-1)
    e.clip=clip
    return true
end
V.animation(23,"DANCING","dance_loop")
for i=1,8 do frame() end
assert(ped.clip=="dance_loop")
local first=ped
fire(root,"onClientRestore",true)
for i=1,8 do frame() end
assert(ped~=first and ped.clip=="dance_loop","Rebuilt animation preview must resume the selected clip")
V.stopAnimation()
print("Actor animation survives camera restoration.")
