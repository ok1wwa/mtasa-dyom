-- Lua 5.1, from the resource root. Native controls and catalogue stage are mocked.
dofile("options.lua")
dofile("client/editor_skin_names.lua")
local function noop() end
local function element(kind,text)
    return {kind=kind,text=text,enabled=true,events={},items={}}
end
root,resourceRoot=element(),element()
function addEventHandler(name,target,fn) target.events[name]=fn end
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
guiSetFont,guiLabelSetColor,guiBringToFront=noop,noop,noop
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
DyomAssetPreview={
    prepareStage=function(c,viewport,yaw) c.stage={yaw=yaw,distance=4}; stage=c.stage end,
    model=function(c) c.element={}; return c.element end,
    drawStage=noop,releaseStage=function() releases=releases+1 end,
}
local function yes() return true end
isCursorShowing,isElementStreamedIn,dxUpdateScreenSource,getKeyState=yes,yes,yes,yes
isMTAWindowActive,dyomCameraBusy,dxDrawText,dxDrawImageSection,tocolor=noop,noop,noop,noop,noop
function isElement(e) return type(e)=="table" end
function dxCreateScreenSource() return {} end
function getTickCount() return 1 end
function getCursorPosition() return 0,0 end
function getPedStat(e,id) return e[id] or 0 end
function setPedStat(e,id,v) e[id]=v end
function getPedClothes(e,id) return e[id] end
function addPedClothes(e,texture,model,id) e[id]=texture end
function removePedClothes(e,id) e[id]=nil end
local bones={[8]=140,[5]=155,[4]=180,[3]=200,[2]=250,[1]=292,[41]=300,[42]=370,[43]=440,[44]=460}
function getPedBonePosition(e,id) if bones[id] then return 480,bones[id],4 end end
function getScreenFromWorldPosition(x,y,z) return x,y,z end

dofile("client/inspector.lua")
dofile("client/editor_player_preview.lua")
dofile("client/editor_player_panel.lua")
local V=DyomPlayerPreview
local p={skin=0,health=137,clothes="16,moto,moto",drive=252}
local function preview() V.set(p.skin,p.clothes,0,p.fat,p.muscle) end
local panel=dyomBuildPlayerPanel({
    player=function() return p end,preview=preview,switch=preview,record=noop,
    button=function(_,text,x,y,w,fn)
        local e=element("gui-button",text)
        e.click=fn
        buttons[text]=e
        return e
    end,
    label=function(_,text) return element("gui-label",text) end,
    edit=function(_,text)
        local e=element("gui-edit",tostring(text))
        table.insert(edits,e)
        return e
    end,
    weapon=function() return element("gui-combobox") end,
    combo=function()
        local e=element("gui-combobox")
        table.insert(menus,e)
        return e
    end,
})
local category,item=menus[3],menus[4]
assert(panel.equipped.visible and not item.visible and edits[1].text=="137")
guiSetText(edits[1],"250")
fire(edits[1],"onClientGUIBlur")
assert(edits[1].text=="200" and p.health==200)
buttons.Appearance.click()
assert(not panel.equipped.visible and item.visible and item.enabled)
local function frame()
    fire(root,"onClientPreRender",16)
    fire(root,"onClientHUDRender")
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
buttons["Next  >"].click()
assert(p.clothes=="3,tex3,model;16,moto,moto")
buttons["<  Previous"].click()
assert(p.clothes=="16,moto,moto")
fire(root,"onClientClick","left","down",275,165)
fire(root,"onClientCursorMove",0,0,350,165)
fire(root,"onClientClick","left","up",350,165)
frame()
assert(stage.yaw~=180 and category.selected==3)
buttons["Front view"].click()
frame()
assert(stage.yaw==180)
sliders[1].change(444)
sliders[1].commit()
assert(p.fat==444)
p.skin=7
panel.load()
preview()
assert(not item.enabled and item.alpha<1 and not sliders[1].edit.enabled and not sliders[2].edit.enabled)
assert(not buttons["Next  >"].enabled and not buttons["Reset CJ body and clothing"].enabled)
for i=1,5 do frame() end
item.open=false
click(165)
assert(not item.open)
p.skin=0
panel.load()
preview()
assert(item.enabled and item.alpha==1 and p.clothes=="16,moto,moto" and sliders[1].edit.text=="444")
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
print("Player tabs, presets, portrait picking, rotation, outfit persistence and CJ restrictions passed.")
