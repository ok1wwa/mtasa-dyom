-- CEGUI form used by the existing editor's "Edit selected" and player buttons.
local D = DyomOptions
local C = DyomCarrec
local active
local cancelActive
local pendingRoute

-- The classic DYOM menu shows these forms as menu pages (client/classic_menu.lua).
local function classicForms()
 return DyomClassicMenu and DyomClassicMenu.wantsForms()
end

function dyomCloseInspector()
 pendingRoute = nil
 if DyomClassicMenu then DyomClassicMenu.closeForms() end
 if not active then return end
 if DyomAnimationBrowser then DyomAnimationBrowser.close() end
 if DyomPlayerPreview then DyomPlayerPreview.stopAnimation() end
 local frame,onCancel = active,cancelActive
 active,cancelActive = nil,nil
 destroyElement(frame)
 if onCancel then onCancel() end
end

-- opts (the player's and the vehicles' sequence): title = window title, kinds = the step kinds that can be added;
-- adds = other kinds {kind,label,weight}, describe(i,step) -> label,end condition, place / placeKind = the route button
function dyomOpenActorActions(actorId,queue,editStep,placeStep,changed,onBack,selection,opts)
 dyomCloseInspector()
 opts = opts or {}
 if classicForms() then
  return DyomClassicMenu.openActions(actorId,queue,editStep,placeStep,changed,onBack,selection,opts)
 end
 local sw,sh = guiGetScreenSize()
 local w,h = math.min(570,sw-12),math.min(362,sh-12)
 local frame = guiCreateWindow((sw-w)/2,(sh-h)/2,w,h,opts.title or ("Actor ID %d – Action queue"):format(actorId),false)
 active = frame
 DyomLayout.styleWindow(frame)
 local grid = guiCreateGridList(12,34,w-24,h-126,false,frame)
 guiGridListSetSortingEnabled(grid,false)
 guiGridListAddColumn(grid,"Step",0.12)
 guiGridListAddColumn(grid,"Action",0.51)
 guiGridListAddColumn(grid,"End condition",0.29)
 local function fill(index)
 guiGridListClear(grid)
 for i,step in ipairs(queue) do
 local row = guiGridListAddRow(grid)
 local pointCount = #(D.waypoints(step.path or "") or {})
 local label,finish
 if opts.describe then
 label,finish = opts.describe(i,step)
 elseif step.kind=="animation" then
 label,finish = step.anim,("%g s"):format(step.seconds)
 elseif step.kind=="jump" then
 label,finish = step.forward and "Jump forward" or "Jump up","Landing"
 elseif step.kind=="exitVehicle" then
 label,finish = "Exit vehicle",(step.seconds or 0)>0 and ("%g s"):format(step.seconds) or "At once"
 elseif step.kind=="group" then
 label = "Becomes "..(D.groupLabels[step.group] or tostring(step.group))
 local parts = {}
 if (step.objective or 0)>0 then parts[#parts+1]=("objective %d"):format(step.objective) end
 if (step.seconds or 0)>0 then parts[#parts+1]=("%g s"):format(step.seconds) end
 finish = #parts>0 and table.concat(parts," + ") or "At once"
 else
 label = ("%s · %d waypoints"):format(step.speed:gsub("^%l",string.upper),pointCount)
 finish = step.timeout>0 and ("Arrival or %d s"):format(step.timeout) or "Arrival"
 end
 if not opts.describe and step.kind~="group" and (step.objective or 0)>0 then label = ("Obj. %d: %s"):format(step.objective,label) end
 guiGridListSetItemText(grid,row,1,tostring(i),false,true)
 guiGridListSetItemText(grid,row,2,label,false,false)
 guiGridListSetItemText(grid,row,3,finish,false,false)
 end
 if index and queue[index] then guiGridListSetSelectedItem(grid,index-1,1) end
 end
 local status = guiCreateLabel(12,h-88,w-24,20,"",false,frame)
 local function row(y,weights)
 local total,x=0,12
 for _,weight in ipairs(weights) do total=total+weight end
 local width=(w-24-6*(#weights-1))/total
 return function(text,fn)
 local size=width*table.remove(weights,1)
 local control = guiCreateButton(x,y,size,24,text,false,frame)
 x=x+size+6
 addEventHandler("onClientGUIClick",control,fn,false)
 end
 end
 local adds = opts.adds and {unpack(opts.adds)} or {{"animation","Add animation",1.15},{"move","Add move",1},{"jump","Add jump",0.9},
 {"group","Add group",1.05},{"exitVehicle","Exit vehicle",1.1}}
 local weights = {}
 for i=#adds,1,-1 do if opts.kinds and not opts.kinds[adds[i][1]] then table.remove(adds,i) end end
 for i,entry in ipairs(adds) do weights[i]=entry[3] end
 weights[#weights+1]=1.3
 local top=row(h-66,weights)
 local bottom=row(h-37,{1,1,1,1,1})
 local function selectStep(fn)
 return function()
 local index = guiGridListGetSelectedItem(grid)+1
 if queue[index] then fn(index) else guiSetText(status,"Select a step first.") end
 end
 end
 local function add(kind)
 if #queue>=D.maxActorActions then return guiSetText(status,"Action queue limit reached.") end
 editStep(nil,kind)
 end
 local function move(index,offset)
 local target = index+offset
 if not queue[target] then return end
 queue[index],queue[target] = queue[target],queue[index]
 changed()
 fill(target)
 end
 for _,entry in ipairs(adds) do top(entry[2],function() add(entry[1]) end) end
 top(opts.place or "Place waypoints",selectStep(function(index)
 if queue[index].kind~=(opts.placeKind or "move") then return guiSetText(status,opts.place and "Select a route step." or "Select a movement step.") end
 placeStep(index)
 end))
 bottom("Up",selectStep(function(i) move(i,-1) end))
 bottom("Down",selectStep(function(i) move(i,1) end))
 bottom("Delete",selectStep(function(i)
 table.remove(queue,i)
 changed()
 fill(math.min(i,#queue))
 end))
 bottom("Edit",selectStep(editStep))
 bottom("Back",onBack)
 fill(selection)
 guiBringToFront(frame)
end

-- a window of another file that takes the inspector's place (client/editor_coop.lua): it closes like a form, with
-- onCancel, unless its own file finishes it
function dyomOpenPanel(title,width,height,onCancel)
 dyomCloseInspector()
 local sw,sh = guiGetScreenSize()
 local w,h = math.min(width,sw-12),math.min(height,sh-12)
 local frame = guiCreateWindow(math.max(5,(sw-w)/2),math.max(5,(sh-h)/2),w,h,title,false)
 active,cancelActive = frame,onCancel
 DyomLayout.styleWindow(frame)
 showCursor(true)
 return frame,w,h
end
function dyomFinishPanel()
 local frame = active
 active,cancelActive = nil,nil
 if isElement(frame) then destroyElement(frame) end
end

function dyomInspectorOpen()
 return isElement(active) or (DyomClassicMenu ~= nil and DyomClassicMenu.formOpen())
end


function dyomOpenEquipment(player,onApply)
 dyomCloseInspector()
 if classicForms() then return DyomClassicMenu.openEquipment(player,onApply) end
 local sw,sh = guiGetScreenSize()
 local w,h = math.min(454,sw-12),math.min(510,sh-12)
 local frame = guiCreateWindow(math.max(5,(sw-w)/2),math.max(5,(sh-h)/2),w,h,"Player equipment",false)
 active = frame
 DyomLayout.styleWindow(frame)
 local entries = D.equipmentWeapons(player.weapons or "") or {}
 local armorValues = {}
 local armor = guiCreateComboBox(115,38,120,164,"",false,frame)
 for value=0,100,5 do armorValues[#armorValues+1]=value end
 local currentArmor = tonumber(player.armour) or 0
 if currentArmor%5 ~= 0 then armorValues[#armorValues+1]=currentArmor; table.sort(armorValues) end
 for _,value in ipairs(armorValues) do
 local index=guiComboBoxAddItem(armor,tostring(value))
 if value==currentArmor then guiComboBoxSetSelected(armor,index) end
 end
 guiCreateLabel(15,42,90,20,"Armour",false,frame)
 guiCreateLabel(15,78,90,20,"Weapon",false,frame)
 local weapons=guiCreateComboBox(115,74,w-135,164,"",false,frame)
 local weaponIds,variants=DyomWeaponVariants.menu(weapons,1,nil,0,1)
 for _,entry in ipairs(entries) do entry[3]=D.equippedVariant(player,entry[1]) end
 guiCreateLabel(15,115,90,20,"Ammo",false,frame)
 local ammo=guiCreateEdit(115,111,120,25,"100",false,frame)
 guiEditSetMaxLength(ammo,5)
 local add=guiCreateButton(245,111,w-265,25,"Add weapon",false,frame)
 guiCreateLabel(15,149,w-30,20,"Current equipment",false,frame)
 local grid=guiCreateGridList(15,172,w-30,h-265,false,frame)
 guiGridListAddColumn(grid,"Item",0.6)
 guiGridListAddColumn(grid,"Ammo",0.25)
 guiGridListSetSortingEnabled(grid,false)
 local status=guiCreateLabel(15,h-82,w-30,20,"",false,frame)
 guiLabelSetColor(status,255,190,110)
 local remove=guiCreateButton(15,h-37,120,25,"Remove selected",false,frame)
 local save=guiCreateButton(w-225,h-37,105,25,"Apply changes",false,frame)
 local cancel=guiCreateButton(w-115,h-37,100,25,"Cancel",false,frame)
 local function fill()
 guiGridListClear(grid)
 local row=guiGridListAddRow(grid)
 local value=armorValues[guiComboBoxGetSelected(armor)+1] or 0
 guiGridListSetItemText(grid,row,1,"Armour: "..value,false,false)
 local primary=tonumber(player.weapon) or 0
 if primary>0 then
 row=guiGridListAddRow(grid)
 guiGridListSetItemText(grid,row,1,(player.customWeapon or getWeaponNameFromID(primary) or tostring(primary)).." (main)",false,false)
 guiGridListSetItemText(grid,row,2,tostring(player.ammo or 0),false,false)
 end
 for _,entry in ipairs(entries) do
 row=guiGridListAddRow(grid)
 guiGridListSetItemText(grid,row,1,entry[3] or getWeaponNameFromID(entry[1]) or tostring(entry[1]),false,false)
 guiGridListSetItemText(grid,row,2,tostring(entry[2]),false,false)
 end
 end
 addEventHandler("onClientGUIComboBoxAccepted",armor,fill,false)
 addEventHandler("onClientGUIClick",add,function()
 local id=weaponIds[guiComboBoxGetSelected(weapons)]
 local count=tonumber(guiGetText(ammo))
 if not id or not count or count%1~=0 or count<1 or count>99999 then
 guiSetText(status,"Choose a weapon and ammo from 1 to 99999.")
 return
 end
 local slot=getSlotFromWeapon(id)
 if (player.weapon or 0)>0 and getSlotFromWeapon(player.weapon)==slot then
 guiSetText(status,"That slot is occupied by the main weapon.")
 return
 end
 for _,entry in ipairs(entries) do
 if getSlotFromWeapon(entry[1])==slot then
 guiSetText(status,"A weapon already occupies that slot.")
 return
 end
 end
 entries[#entries+1]={id,count,variants[guiComboBoxGetSelected(weapons)]}
 guiSetText(status,"")
 fill()
 end,false)
 addEventHandler("onClientGUIClick",remove,function()
 local selected=guiGridListGetSelectedItem(grid)
 local index=selected-((player.weapon or 0)>0 and 1 or 0)
 if index<1 or not entries[index] then
 guiSetText(status,"Select an added weapon to remove.")
 return
 end
 table.remove(entries,index)
 guiSetText(status,"")
 fill()
 end,false)
 addEventHandler("onClientGUIClick",save,function()
 local value=armorValues[guiComboBoxGetSelected(armor)+1]
 if value==nil then return end
 local parts,selected={},{}
 for _,entry in ipairs(entries) do
 parts[#parts+1]=entry[1]..","..entry[2]
 selected[tostring(entry[1])]=entry[3]
 end
 onApply({armour=value,weapons=table.concat(parts,";"),equipmentVariants=next(selected) and selected})
 dyomCloseInspector()
 end,false)
 addEventHandler("onClientGUIClick",cancel,dyomCloseInspector,false)
 fill()
 guiBringToFront(frame)
end

local ORIGINAL_BLOCK = "* Original DYOM animations"

local function bindAnimationMenus(blockMenu,clipMenu,row)
 local catalogue = DyomAnimations or {}
 local originals = DyomOriginalAnimations or {}
 local blocks,clips = {},{}
 for block in pairs(catalogue) do blocks[#blocks+1] = block end
 table.sort(blocks,DyomAnimationOrder)
 -- the original DYOM set sits first, separate from the full catalogue
 if #originals>0 then table.insert(blocks,1,ORIGINAL_BLOCK) end
 local savedBlock = row.block or ""
 local selected = 0
 guiComboBoxAddItem(blockMenu,"None")
 for _,block in ipairs(blocks) do
 local index = guiComboBoxAddItem(blockMenu,block)
 if block:lower()==savedBlock:lower() then selected = index end
 end
 if savedBlock~="" and selected==0 then
 blocks[#blocks+1] = savedBlock
 selected = guiComboBoxAddItem(blockMenu,savedBlock)
 end
 local function fillClips(saved)
 guiComboBoxClear(clipMenu)
 clips = {}
 local block = blocks[guiComboBoxGetSelected(blockMenu)]
 local index
 if block == ORIGINAL_BLOCK then
 for _,entry in ipairs(originals) do
 local id = guiComboBoxAddItem(clipMenu,("%d. %s / %s"):format(entry[1],entry[2],entry[3]))
 clips[id] = {block=entry[2],name=entry[3]}
 end
 elseif block then
 for _,name in ipairs(catalogue[block] or {}) do
 local id = guiComboBoxAddItem(clipMenu,name)
 clips[id] = name
 if saved and name:lower()==saved:lower() then index=id end
 end
 if not index and saved and saved~="" then
 index = guiComboBoxAddItem(clipMenu,saved)
 clips[index] = saved
 end
 else
 guiComboBoxAddItem(clipMenu,"None")
 end
 guiComboBoxSetSelected(clipMenu,index or 0)
 end
 guiComboBoxSetSelected(blockMenu,selected)
 fillClips(row.anim)
 addEventHandler("onClientGUIComboBoxAccepted",blockMenu,function() fillClips() end,false)
 local function read()
 local block = blocks[guiComboBoxGetSelected(blockMenu)] or ""
 local clip = clips[guiComboBoxGetSelected(clipMenu)]
 if block == ORIGINAL_BLOCK then
 if type(clip) == "table" then return clip.block,clip.name end
 return "",""
 end
 return block,clip or ""
 end
 -- data for the searchable browser
 local function browse()
 local names = {}
 for _,block in ipairs(blocks) do names[#names+1] = block end
 local function clipsOf(block)
 local list = {}
 if block == ORIGINAL_BLOCK then
 for _,entry in ipairs(originals) do
 list[#list+1] = {label=("%d. %s / %s"):format(entry[1],entry[2],entry[3]),value=entry[3],block=entry[2]}
 end
 else
 for _,name in ipairs(catalogue[block] or {}) do list[#list+1] = {label=name,value=name,block=block} end
 end
 return list
 end
 local block,clip = blockMenu and blocks[guiComboBoxGetSelected(blockMenu)] or nil,nil
 local current = clips[guiComboBoxGetSelected(clipMenu)]
 if type(current) == "table" then clip = current.name else clip = current end
 return {blocks=names,clipsOf=clipsOf,block=block,clip=clip}
 end
 local function pick(block,clip)
 local index = 0
 for i,name in ipairs(blocks) do if name == block then index = i end end
 guiComboBoxSetSelected(blockMenu,index)
 fillClips(not (block == ORIGINAL_BLOCK) and clip or nil)
 if block == ORIGINAL_BLOCK then
 for id,entry in pairs(clips) do
 if type(entry) == "table" and entry.name == clip then guiComboBoxSetSelected(clipMenu,id) end
 end
 end
 end
 local function describe()
 local block,clip = read()
 if clip == "" or block == "" then return "None - click to choose" end
 return block.." / "..clip
 end
 return read,pick,browse,describe
end

D.walkNames = {[0]="DEFAULT",[54]="PLAYER",[55]="PLAYER_FAT",[56]="PLAYER_MUSCULAR",
 [57]="ROCKET",[58]="ROCKET_FAT",[59]="ROCKET_MUSCULAR",[60]="ARMED",[61]="ARMED_FAT",
 [62]="ARMED_MUSCULAR",[63]="BASEBALLBAT",[64]="BASEBALLBAT_FAT",[65]="BASEBALLBAT_MUSCULAR",
 [66]="CHAINSAW",[67]="CHAINSAW_FAT",[68]="CHAINSAW_MUSCULAR",[69]="SNEAK",[70]="JETPACK",
 [118]="MAN",[119]="SHUFFLE",[120]="OLDMAN",[121]="GANG1",[122]="GANG2",[123]="OLDFATMAN",
 [124]="FATMAN",[125]="JOGGER",[126]="DRUNKMAN",[127]="BLINDMAN",[128]="SWAT",
 [129]="WOMAN",[130]="SHOPPING",[131]="BUSYWOMAN",[132]="SEXYWOMAN",[133]="PRO",
 [134]="OLDWOMAN",[135]="FATWOMAN",[136]="JOGWOMAN",[137]="OLDFATWOMAN",[138]="SKATE"}

-- Keep typed precision when moving the thumb programmatically.
function dyomBindNumberSlider(field,slider,entry,onChange)
 local span = field.max-field.min
 local updating = false
 local function sync(amount,writeText)
  updating = true
  if writeText then guiSetText(entry,tostring(amount)) end
  guiScrollBarSetScrollPosition(slider,(amount-field.min)*100/span)
  updating = false
 end
 addEventHandler("onClientGUIScroll",slider,function()
  if updating then return end
  local amount = math.floor((field.min+span*guiScrollBarGetScrollPosition(slider)/100)*10+0.5)/10
  updating = true
  guiSetText(entry,tostring(amount))
  updating = false
  onChange(amount)
 end,false)
 addEventHandler("onClientGUIChanged",entry,function()
  if updating then return end
  local amount = D.read(field,guiGetText(entry))
  if amount then sync(amount,false) end
  onChange(amount)
 end,false)
 return function(amount) sync(amount,true) end
end

function dyomBindClothingMenus(category,item,current,onChange)
 local outfit,choices = {},{}
 for slot=0,17 do guiComboBoxAddItem(category,getClothesTypeName(slot) or ("Slot "..slot)) end
 local function fillItems()
 local slot = guiComboBoxGetSelected(category)
 guiComboBoxClear(item)
 guiComboBoxAddItem(item,"Default / remove")
 choices = {}
 local saved = outfit[slot]
 local selected = 0
 if slot>=0 then
 local index = 0
 while true do
 local texture,model = getClothesByTypeIndex(slot,index)
 if not texture or not model then break end
 local id = guiComboBoxAddItem(item,texture.." ["..model.."]")
 choices[id] = {slot,texture,model}
 if saved and saved[2]==texture and saved[3]==model then selected=id end
 index = index + 1
 end
 if saved and selected==0 then
 selected = guiComboBoxAddItem(item,saved[2].." ["..saved[3].."]")
 choices[selected] = saved
 end
 end
 guiComboBoxSetSelected(item,selected)
 end
 local function load(value)
 outfit = {}
 for _,piece in ipairs(D.clothing(value) or {}) do outfit[piece[1]] = piece end
 fillItems()
 end
 local function choose(slot)
 guiComboBoxSetSelected(category,slot)
 fillItems()
 end
 guiComboBoxSetSelected(category,0)
 load(current)
 addEventHandler("onClientGUIComboBoxAccepted",category,fillItems,false)
 local function applyItem()
 local slot = guiComboBoxGetSelected(category)
 if slot>=0 then
 outfit[slot] = choices[guiComboBoxGetSelected(item)]
 if onChange then onChange() end
 end
 end
 addEventHandler("onClientGUIComboBoxAccepted",item,applyItem,false)
 return function()
 local entries = {}
 for slot=0,17 do
 if outfit[slot] then entries[#entries+1] = table.concat(outfit[slot],",") end
 end
 return table.concat(entries,";")
 end,load,choose,applyItem
end

-- Recorded vehicle routes and the vehicle workshop, shared by the inspector window and the classic menu.
-- fail(message) reports a problem; on success the form is closed (without its cancel action).
function dyomObjectiveRecordingSpec(car)
  local spec = {
   model=car.model, customModel=car.customModel, x=car.x, y=car.y, z=car.z, rot=car.rot,
   interior=car.interior, paintPrimary=car.paintPrimary,
   paintSecondary=car.paintSecondary, paintjob=car.paintjob, rims=car.rims,
   paintPrimaryHex=car.paintPrimaryHex,paintSecondaryHex=car.paintSecondaryHex,
   headlightHex=car.headlightHex,upgrades=car.upgrades,plateText=car.plateText,
  }
  local prevInfo = C.info(car.routeRec)
  if prevInfo and prevInfo.finish then
   spec.x,spec.y,spec.z,spec.rot = prevInfo.finish[2],prevInfo.finish[3],prevInfo.finish[4],prevInfo.finish[7]
  end
  return spec
end

function dyomInspectorRecordRoute(title,row,result,isRouteObj,onApply,fail)
 if not (C and dyomStartVehicleRecord) then return fail("Route recording is not available.") end
 local spec
 if isRouteObj then
  if result.routeAction == "stop" then return fail("Set Action to Drive before recording a route.") end
  local car = dyomGetTrackedVehicle and dyomGetTrackedVehicle(result.target)
  if not car then return fail("Place Vehicle ID " .. tostring(result.target) .. " first.") end
  spec = dyomObjectiveRecordingSpec(car)
 else
  spec = {
   model=result.model or row.model, x=result.x or row.x, y=result.y or row.y,
   z=result.z or row.z, rot=result.rot or row.rot, interior=row.interior,
   paintPrimary=result.paintPrimary or row.paintPrimary,
   paintSecondary=result.paintSecondary or row.paintSecondary,
   paintjob=result.paintjob ~= nil and result.paintjob or row.paintjob,
   rims=result.rims or row.rims,
   paintPrimaryHex=row.paintPrimaryHex,paintSecondaryHex=row.paintSecondaryHex,
   headlightHex=row.headlightHex,upgrades=row.upgrades,plateText=row.plateText,
  }
  spec.customModel=result.customModel
  if spec.customModel==nil and spec.model==row.model then spec.customModel=row.customModel end
 end
 if not C.canRecordModel(spec.model) then return fail("This vehicle model does not support route recording.") end
 -- Keep the draft and its cancel handler until both recording and validation succeed.
 local frame = active
 local request = {}
 local started = dyomStartVehicleRecord(spec,{label=title,loop=result.routeLoop,scale=result.routeScale,
  owner=isRouteObj and dyomGetTrackedVehicle(result.target) or row},function(encoded)
  if pendingRoute ~= request then return end -- the form closed while the recorder was open
  pendingRoute = nil
  if DyomLayout then DyomLayout.setVisible(true) end
  showCursor(not classicForms() or DyomClassicMenu.wantsCursor())
  local ok,reason,onFinish
  if encoded then
   result.routeRec,result.routePoints,result.drivePath = encoded,"",C.summaryWaypoints(encoded)
   ok,reason,onFinish = onApply(result)
  end
  if not encoded or ok == false then
   if frame then
    guiSetVisible(frame,true)
    guiBringToFront(frame)
   end
   if ok == false then fail(reason or "Check the selected options.") end
   return
  end
  cancelActive = nil
  if DyomClassicMenu then DyomClassicMenu.formDone() end
  dyomCloseInspector()
  if dyomAddCarrecPreview then
   dyomAddCarrecPreview(row,encoded,spec.interior,title,result.routeLoop)
  end
  if onFinish then onFinish() end
 end)
 if not started then
  fail("Finish the current camera or route session first.")
  return false
 end
 pendingRoute = request
 if frame then guiSetVisible(frame,false) end
 if DyomLayout then DyomLayout.setVisible(false) end
 showCursor(false)
 return true
end

local function applyChanges(row,result,onApply)
 local ok,reason,onFinish = onApply(result)
 if ok ~= false and result.routeRec == "" and dyomRemoveCarrecPreview then
  dyomRemoveCarrecPreview(row)
 end
 return ok,reason,onFinish
end

-- onShown(true) after the changes were applied (the form is closed), onShown(false) when the workshop was left
function dyomInspectorWorkshop(row,result,onApply,onShown)
 local draft = {}
 for key,value in pairs(row) do draft[key] = value end
 for key,value in pairs(result) do draft[key] = value end
 if draft.model ~= row.model then draft.upgrades,draft.rims = {},0 end
 local onFinish
 return dyomOpenVehicleWorkshop(draft,nil,function(changes)
  for key,value in pairs(changes) do result[key] = value end
  local ok,reason,callback = applyChanges(row,result,onApply)
  if ok == false then return false,reason end
  onFinish = callback
  return true
 end,function(applied)
  if applied then
   cancelActive = nil
   if DyomClassicMenu then DyomClassicMenu.formDone() end
   dyomCloseInspector()
   if onFinish then onFinish() end
  end
  onShown(applied)
 end)
end

-- Keep mission-specific choices out of the shared validation schema.
function dyomCutsceneFields(row,actors)
 local fields = D.inspector("cutscene")
 for i,field in ipairs(fields) do
  if field.key=="target" then
   local ids = {}
   for id in ipairs(actors) do ids[#ids+1] = id end
   local current = row.target or field.default
   if not actors[current] then ids[#ids+1] = current end
   fields[i] = {key="target",label=field.label,default=current,values=ids,optionLabel=function(id)
    local actor = actors[id]
    if not actor then return #actors==0 and "No actors" or ("%d: Unavailable"):format(id) end
    return ("%d: %s"):format(id,actor.name or "Actor")
   end}
  elseif field.key=="smooth" then
   local moves = {}
   for n=1,D.maxCameraMoves do moves[n]=n end
   local count = 1+#(D.cameraPoints(row.cameraPath) or {})
   table.insert(fields,i,{key="cameraMoves",label="Linear moves",values=moves,
    default=count,optionLabel=tostring})
   if D.framed(row,false) and D.framed(row,true) then
    local points = {0}
    for n=1,count+1 do points[#points+1]=n end
    table.insert(fields,i+1,{key="cameraPoint",label="Edit point",values=points,default=0,
     optionLabel=function(n)
      if n==0 then return "Entire path" end
      if n==1 then return "1 - Start" end
      if n==count+1 then return n.." - End" end
      return "Point "..n
     end})
   end
   break
  end
 end
 return fields
end

local function cutsceneTabs(frame,w,height,fields)
 local panel = guiCreateTabPanel(12,30,w-24,height,false,frame)
 local camera = guiCreateTab("Camera",panel)
 local effects = guiCreateTab("Effects",panel)
 local media = guiCreateTab("Subtitles & Audio",panel)
 local tabs = {
  bars=effects,fade=effects,shake=effects,shakeSeconds=effects,slowMotion=effects,showCameraCone=effects,
  text=media,subtitleKey=media,sound=media,soundVolume=media,soundLoop=media
 }
 local rows,counts = {},{}
 for _,field in ipairs(fields) do
  local tab = tabs[field.key] or camera
  counts[tab] = (counts[tab] or 0)+1
 end
 return panel,function(key)
  local tab = tabs[key] or camera
  local index = rows[tab] or 0
  rows[tab] = index+1
  local step = math.min(44,math.floor((height-34)/counts[tab]))
  local top = math.floor((height-25-(counts[tab]-1)*step-25)/2)
  return tab,top+index*step
 end
end

function dyomOpenInspector(title,fields,row,onApply,onRotation,onCancel,extraAction,onFieldChange,onMoveVehicle,preview)
 dyomCloseInspector()
 if classicForms() then
  return DyomClassicMenu.openForm(title,fields,row,onApply,onRotation,onCancel,extraAction,onFieldChange,onMoveVehicle,preview)
 end
 local hasCarrec,isVehicleRow,isRouteObj,hasTrunk = false,false,false,false
 for _,field in ipairs(fields) do
  if field.key == "routeRec" and row.type ~= "race" then hasCarrec = true end
  if field.key == "model" then isVehicleRow = true end
  if field.key == "routeAction" then isRouteObj = true end
  if field.trunk then hasTrunk = true end
 end
 local hasRecData = hasCarrec and C and type(row.routeRec) == "string" and row.routeRec ~= ""
 local visibleFields = {}
 for _,field in ipairs(fields) do
  if not field.hidden and not (hasRecData and field.key == "drivePath") then
   visibleFields[#visibleFields+1] = field
  end
 end
 fields = visibleFields

 local sw,sh = guiGetScreenSize()
 local cutscene = row.type == "cutscene"
 local cameraPreview = cutscene and extraAction and extraAction.second
 local wideChoice = #fields==1 and fields[1].fullWidth and fields[1].values
 -- extraAction.more: further buttons, two in a row above the usual ones
 local more = extraAction and extraAction.more or {}
 local moreHeight = math.ceil(#more/2)*29
 local w,h = math.min(454,sw-12),math.min((wideChoice and 290 or cutscene and 384 or 510)+moreHeight,sh-12)
 local frame = guiCreateWindow(math.max(5,(sw-w)/2),math.max(5,(sh-h)/2),w,h,title,false)
 active = frame
 cancelActive = onCancel
 DyomLayout.styleWindow(frame)
 local paneHeight = h-((onMoveVehicle or (extraAction and extraAction.second)) and 138 or 105)-moreHeight
 local pane,trunkPane,tabPanel,trunkTab,placeField
 local fieldTabs,modeFields = {},{}
 local function updateMode(mode)
  for item,modes in pairs(modeFields) do
   local enabled = modes[mode] == true
   guiSetEnabled(item,enabled)
   guiSetAlpha(item,enabled and 1 or 0.45)
  end
 end
 if cutscene then
  tabPanel,placeField = cutsceneTabs(frame,w,h-92-moreHeight,fields)
 elseif hasTrunk then
  tabPanel = guiCreateTabPanel(12,30,w-24,paneHeight,false,frame)
  local vehicleTab = guiCreateTab("Vehicle",tabPanel)
  trunkTab = guiCreateTab("Trunk",tabPanel)
  pane = guiCreateScrollPane(0,0,1,1,true,vehicleTab)
  trunkPane = guiCreateScrollPane(0,0,1,1,true,trunkTab)
 else
  pane = guiCreateScrollPane(12,30,w-24,paneHeight,false,frame)
 end
 local controls,weaponRows,manualValues = {},{},{}
 local variants,variantControl
 local animationMenus,animationLabels,readClothes = {},{},nil
 local modelControl,readTarget
 local dependents,lists = {},{}
 local customModel,customBase=row.customModel,row.model
 local playerSkin
 local audioFiles = {}
 local function restorePreview()
  if isElement(frame) then
   guiSetVisible(frame,true)
   guiBringToFront(frame)
  end
 end
 local inputX = math.floor(w*(cutscene and 0.48 or 0.57))
 local sectionHeight = 0
 local mainRows,trunkRows = 0,0
 local trunkChoices={}
 local function trunkSlot(field,value)
  local gap = 9
  local width = math.floor((w-49-2*gap)/3)
  local x = 4+((field.slot-1)%3)*(width+gap)
  local y = 8+DyomTrunk.settingCount*32+math.floor((field.slot-1)/3)*81
  if field.values then
   local label = guiCreateLabel(x,y,width,18,field.label,false,trunkPane)
   guiSetFont(label,"default-bold-small")
   local combo = guiCreateComboBox(x,y+20,width,25,"",false,trunkPane)
   trunkChoices[field]=DyomTrunk.choices(value)
   for _,item in ipairs(trunkChoices[field]) do
    local index = guiComboBoxAddItem(combo,field.optionLabel(item))
    if item == value then guiComboBoxSetSelected(combo,index) end
   end
   DyomPicker.dropdown(combo,nil,field.label)
   return combo
  end
  local label = guiCreateLabel(x,y+51,width-45,24,"Ammo",false,trunkPane)
  guiLabelSetVerticalAlign(label,"center")
  local edit = guiCreateEdit(x+width-45,y+49,45,24,tostring(value),false,trunkPane)
  guiEditSetMaxLength(edit,4)
  return edit
 end
 for i, field in ipairs(fields) do
 local value = row[field.key]
 if value == nil then value = field.default end
 if field.slot then
  controls[i] = trunkSlot(field,value)
 else
 local pane = field.trunk and trunkPane or pane
 local y
 if placeField then
  pane,y = placeField(field.key)
  fieldTabs[i] = pane
 elseif field.trunk then
  y = 8+trunkRows*32
  trunkRows = trunkRows+1
 else
  y = 8+mainRows*32+sectionHeight
  mainRows = mainRows+1
 end
 if field.section then
  local heading = guiCreateLabel(3,y,w-40,24,field.section,false,pane)
  guiSetFont(heading,"default-bold-small")
  sectionHeight = sectionHeight+28
  y = y+28
 end
 local labelX = cutscene and 24 or 3
 local label = guiCreateLabel(labelX,cutscene and y or y+3,(wideChoice or field.multiline) and w-40 or inputX-labelX-3,
  cutscene and 25 or 29,field.label,false,pane)
 if field.key == "block" or field.key == "anim" then animationLabels[field.key] = label end
 guiLabelSetVerticalAlign(label,"center")
 guiLabelSetHorizontalAlign(label,"left",true)
 local control,here
 if field.key=="skin" then
  playerSkin={skin=value,customModel=row.customModel}
  local width=w-inputX-48
  control=guiCreateButton(inputX,y,width-55,25,"Select skin",false,pane)
  local reset=guiCreateButton(inputX+width-51,y,51,25,"Reset",false,pane)
  local function showSkin()
   guiSetText(label,field.label..": "..D.teleportSkinLabel(playerSkin))
   guiSetEnabled(reset,playerSkin.skin~=-1)
  end
  local function selectSkin(item)
   if not isElement(control) then return end
   playerSkin.skin,playerSkin.customModel=item.model,item.customModel
   showSkin()
   if onFieldChange then onFieldChange(field.key,item.model) end
  end
  showSkin()
  addEventHandler("onClientGUIClick",control,function(button)
   if button=="left" and DyomAssetPreview.browsePlayerSkins(playerSkin,selectSkin,restorePreview) then
    guiSetVisible(frame,false)
   end
  end,false)
  addEventHandler("onClientGUIClick",reset,function(button)
   if button=="left" then selectSkin({model=-1}) end
  end,false)
 elseif field.multiple then
  lists[i]=value
  control=guiCreateButton(inputX,y,w-inputX-48,25,value~="" and value or "None",false,pane)
  addEventHandler("onClientGUIClick",control,function(button)
   if button~="left" then return end
   DyomPicker.pickIds(field,lists[i],function(ids)
    if not isElement(control) then return end
    lists[i]=ids
    guiSetText(control,ids~="" and ids or "None")
    if onFieldChange then onFieldChange(field.key,ids) end
   end)
  end,false)
 elseif field.filePicker then
 audioFiles[i] = value
 control = guiCreateButton(inputX,y,w-inputX-48,25,"Choose",false,pane)
 addEventHandler("onClientGUIClick",control,function(button)
  if button ~= "left" then return end
  if DyomMissionPackageEditor.open(nil,function(source)
   audioFiles[i] = source
   if onFieldChange then onFieldChange(field.key,source) end
  end,restorePreview,audioFiles[i]) then guiSetVisible(frame,false) end
 end,false)
 elseif field.multiline then
 control = guiCreateMemo(3,y+35,w-34,h-152,value,false,pane)
 if onFieldChange then
  addEventHandler("onClientGUIChanged",control,function()
   onFieldChange(field.key,(guiGetText(control):gsub("[\r\n]+$","")))
  end,false)
 end
 elseif field.key == "block" or field.key == "anim" then
 control = guiCreateComboBox(inputX,y,w-inputX-48,146,"",false,pane)
 animationMenus[field.key] = control
 elseif field.key == "clothes" then
 control = guiCreateComboBox(inputX,y,w-inputX-48,146,"",false,pane)
 local item = guiCreateComboBox(inputX,y+32,w-inputX-48,146,"",false,pane)
 guiCreateLabel(3,y+37,inputX-6,29,"Clothing item",false,pane)
 readClothes = dyomBindClothingMenus(control,item,value,function()
  if onFieldChange then onFieldChange(field.key,readClothes()) end
 end)
 elseif field.slider or (field.key == "rot" and onRotation) then
 local width = w-inputX-48
 control = guiCreateScrollBar(inputX,y,width-62,24,true,false,pane)
 local amount = tonumber(value) or field.default
 local entry = guiCreateEdit(inputX+width-57,y,57,24,tostring(amount),false,pane)
 guiEditSetMaxLength(entry,12)
 manualValues[i] = entry
 local load = dyomBindNumberSlider(field,control,entry,function(number)
  if number and field.key == "rot" and onRotation then onRotation(number) end
  if onFieldChange then onFieldChange(field.key,number) end
 end)
 load(amount)
 elseif field.key == "walk" then
 control = guiCreateComboBox(inputX,y,w-inputX-48,144,"",false,pane)
 weaponRows[i] = {}
 local names = D.walkNames
 for id=0,138 do
 if D.walks[id] then
 local index = guiComboBoxAddItem(control,("MOVE_%s (%d)"):format(names[id],id))
 weaponRows[i][index] = id
 if id == value then guiComboBoxSetSelected(control,index) end
 end
 end
 elseif field.key == "seat" then
 control = guiCreateComboBox(inputX,y,w-inputX-48,144,"",false,pane)
 for id=0,8 do
 local label = id == 0 and "Driver" or ("Passenger " .. id)
 local index = guiComboBoxAddItem(control,label)
 if id == value then guiComboBoxSetSelected(control,index) end
 end
 elseif field.key == "weapon" then
 control = guiCreateComboBox(inputX,y,w-inputX-48,124,"",false,pane)
 if preview and (preview.pickup or preview.catalogue and preview.catalogue.kind=="ped") then
 variantControl=control
 weaponRows[i],variants=DyomWeaponVariants.menu(control,value,row.customWeapon,0,field.min)
 else
 weaponRows[i] = {}
 for _,id in ipairs(D.weaponIds(field.min)) do
 local name = id == 0 and "Unarmed" or getWeaponNameFromID(id)
 local index = guiComboBoxAddItem(control,name)
 weaponRows[i][index] = id
 if id == value then guiComboBoxSetSelected(control,index) end
 end
 end
 elseif field.values then
 local visibleCount = math.min(5,#field.values)
 local left = wideChoice and labelX or inputX
 control = guiCreateComboBox(left,wideChoice and y+32 or y,w-left-48,24+visibleCount*20,"",false,pane)
 for _, item in ipairs(field.values) do
 local label = tostring(item)
 if field.optionLabel then
 label = field.optionLabel(item)
 elseif field.key == "entrySpeed" then
 label = item == "instant" and "Teleport to vehicle" or item:gsub("^%l",string.upper)
 elseif field.key == "drivePreset" or field.key == "shootPreset" then
 label = ({manual="Manual",rookie="Poor",trained="Gangster",expert="Hitman"})[item] or item
 elseif field.key == "group" or field.key == "enemyGroup" then
 label = D.groupLabels[item] or label
 elseif field.key == "behaviour" then
 label = D.behaviourLabels[item] or label
 elseif field.key == "weather" then
 label = D.weatherNames[item+1] or "Unchanged"
 elseif type(item) == "string" then
 label = item:gsub("^%l",string.upper)
 end
 local index = guiComboBoxAddItem(control,label)
 if item == value then guiComboBoxSetSelected(control,index) end
 end
 elseif type(field.default) == "boolean" then
 control = guiCreateCheckBox(inputX,y,95,24,"Enabled",value,false,pane)
 if onFieldChange then
 addEventHandler("onClientGUIClick",control,function(button,state)
 if button == "left" and (not state or state == "up") then
 onFieldChange(field.key,guiCheckBoxGetSelected(control))
 end
 end,false)
 end
 else
 control = guiCreateEdit(inputX,y,w-inputX-48-(field.checkpoint and 65 or 0),25,tostring(value),false,pane)
 if field.checkpoint then
  here=guiCreateButton(w-108,y,60,25,"Here",false,pane)
  addEventHandler("onClientGUIClick",here,function(button)
   if button~="left" then return end
   local x,y,z=getElementPosition(localPlayer)
   for offset,v in ipairs({x,y,z,getElementInterior(localPlayer)}) do
    guiSetText(controls[i+offset-1],tostring(v))
   end
  end,false)
 end
 guiEditSetMaxLength(control,field.length or 16)
 if onFieldChange then
 addEventHandler("onClientGUIChanged",control,function()
 local text = guiGetText(control)
 if field.key == "target" then text = tonumber(text) end
 onFieldChange(field.key,text)
 end,false)
 end
 end
 local visibleControl = control
 if control and getElementType(control) == "gui-combobox" and not animationMenus[field.key] and field.key ~= "clothes" then
 local function selectionChanged()
  local index = guiComboBoxGetSelected(control)
  if field.values then
   local chosen = field.values[index+1]
   if cutscene and field.key=="mode" then updateMode(chosen) end
   if chosen and dependents[field.key] then dependents[field.key](chosen) end
   if chosen ~= nil and onFieldChange then onFieldChange(field.key,chosen) end
  elseif onFieldChange and index >= 0 then
   onFieldChange(field.key,weaponRows[i] and weaponRows[i][index] or index)
  end
 end
 if onFieldChange or (field.values and cutscene) then
  addEventHandler("onClientGUIComboBoxAccepted",control,selectionChanged,false)
 end
 local sync
 if field.key ~= "pagerSkin" then
  visibleControl,sync = DyomPicker.dropdown(control,selectionChanged,field.label)
 end
 if field.dependsOn then
  dependents[field.dependsOn]=function(task)
   local id=field.values[guiComboBoxGetSelected(control)+1] or field.default
   field.updateChoices(task,id)
   guiComboBoxClear(control)
   for _,item in ipairs(field.values) do
    local index=guiComboBoxAddItem(control,field.optionLabel(item))
    if item==id then guiComboBoxSetSelected(control,index) end
   end
   sync()
  end
 end
 end
 if field.enabledBy then
  local function updateEnabled(mode)
   local enabled=mode==field.enabledValue
   if here then guiSetEnabled(here,enabled) end
   local entry=manualValues[i]
   if entry then
    guiSetEnabled(entry,enabled)
    guiSetAlpha(entry,enabled and 1 or 0.45)
    if not enabled and not D.read(field,guiGetText(entry)) then
     guiSetText(entry,tostring(row[field.key] or field.default))
    end
   end
   guiSetEnabled(visibleControl,enabled)
   guiSetAlpha(visibleControl,enabled and 1 or 0.45)
   guiSetAlpha(label,enabled and 1 or 0.45)
  end
  -- A mode may enable more than one field (key, sequence and HUD hint).
  local previous=dependents[field.enabledBy]
  dependents[field.enabledBy]=function(mode)
   if previous then previous(mode) end
   updateEnabled(mode)
  end
  updateEnabled(field.initialMode or row[field.enabledBy])
 end
 local modes = cutscene and D.cameraFieldModes[field.key]
 if modes then
  modeFields[label] = modes
  modeFields[visibleControl] = modes
 end
 controls[i] = control
 if field.key == "model" then
  modelControl = control
  if preview and preview.catalogue then
   local width = w-inputX-48
   guiSetSize(control,width-68,25,false)
   local browse = guiCreateButton(inputX+width-62,y,62,25,"Browse",false,pane)
   addEventHandler("onClientGUIClick",browse,function(button)
    if button ~= "left" then return end
    local catalogue = preview.catalogue
    if DyomAssetPreview.browse(catalogue.title,catalogue.kind,catalogue.rows(),tonumber(guiGetText(control)),function(item)
     if isElement(control) then
      guiSetText(control,tostring(item.model))
      customModel,customBase=item.customModel,item.model
     end
    end,restorePreview,{customModel=customModel,selectOnly=true}) then guiSetVisible(frame,false) end
   end,false)
  end
 end
 if field.key == "sound" or field.key=="image" then
  local width = w-inputX-48
  guiSetSize(control,width-53,25,false)
  local browse = guiCreateButton(inputX+width-49,y,49,25,field.key=="sound" and "Audio" or "Files",false,pane)
  addEventHandler("onClientGUIClick",browse,function(button)
   if button ~= "left" then return end
   if field.key=="image" then
    if DyomMissionPackageEditor.images(function(path)
     if isElement(control) then guiSetText(control,path) end
    end,restorePreview,guiGetText(control)) then guiSetVisible(frame,false) end
    return
   end
   if DyomMissionPackageEditor.open(nil,function(source)
    if isElement(control) then guiSetText(control,source) end
   end,restorePreview,guiGetText(control)) then guiSetVisible(frame,false) end
  end,false)
 end
 if field.key == "target" then
  readTarget=function()
   if field.values then return field.values[guiComboBoxGetSelected(control)+1] end
   return tonumber(guiGetText(control))
  end
 end
 end
 end
 local readAnimation
 if animationMenus.block and animationMenus.anim then
 local pickAnimation,browseAnimation,describeAnimation
 readAnimation,pickAnimation,browseAnimation,describeAnimation = bindAnimationMenus(animationMenus.block,animationMenus.anim,row)
 -- replace the two long drop-downs with one button that opens the searchable browser
 local blockMenu,clipMenu = animationMenus.block,animationMenus.anim
 local bx,by = guiGetPosition(blockMenu,false)
 local cx,cy = guiGetPosition(clipMenu,false)
 local bwidth = guiGetSize(blockMenu,false)
 guiSetVisible(blockMenu,false)
 guiSetVisible(clipMenu,false)
 guiSetText(animationLabels.block,"Animation")
 guiSetText(animationLabels.anim,"")
 local chooseButton = guiCreateButton(bx,by,bwidth,26,describeAnimation(),false,pane)
 local clearButton = guiCreateButton(cx,cy,bwidth,26,"Clear animation",false,pane)
 local function previewModel()
  local model = modelControl and tonumber(guiGetText(modelControl))
  local target = readTarget and readTarget()
  return model or (preview and preview.skin and preview.skin(target)) or 0
 end
 local function previewCurrent()
  local block,clip = readAnimation()
  if block ~= "" and clip ~= "" then DyomPlayerPreview.animation(previewModel(),block,clip)
  else DyomPlayerPreview.stopAnimation() end
 end
 addEventHandler("onClientGUIClick",chooseButton,function(button)
  if button ~= "left" then return end
  local data = browseAnimation()
  data.onSelect = function(block,clip) DyomPlayerPreview.animation(previewModel(),block,clip) end
  data.onPick = function(block,value)
   pickAnimation(block,value)
   if onFieldChange then
    local selectedBlock,clip = readAnimation()
    onFieldChange("block",selectedBlock)
    onFieldChange("anim",clip)
   end
   guiSetText(chooseButton,describeAnimation())
  end
  data.onClose = function() DyomPlayerPreview.stopAnimation() end
  DyomAnimationBrowser.open(data)
  previewCurrent()
 end,false)
 addEventHandler("onClientGUIClick",clearButton,function(button)
  if button ~= "left" then return end
  pickAnimation("",nil)
  if onFieldChange then onFieldChange("block",""); onFieldChange("anim","") end
  guiSetText(chooseButton,describeAnimation())
  DyomPlayerPreview.stopAnimation()
 end,false)
 end
 if cutscene then updateMode(row.mode or "static") end
 local status = guiCreateLabel(15,cutscene and h-59 or h-70,w-30,cutscene and 20 or 26,"",false,frame)
 guiLabelSetColor(status,255,190,110)
 guiLabelSetHorizontalAlign(status,"left",true)
 if hasCarrec and C then
  local info = C.info(row.routeRec)
  if info then
   guiLabelSetColor(status,110,240,180)
   local shots = info.shots > 0 and (" | Shots: %d"):format(info.shots) or ""
   guiSetText(status,("Recorded route: %.1fs (%d frames, %.0fm)%s"):format(info.duration,info.frames,info.distance,shots))
  else
   guiSetText(status,(isRouteObj or extraAction) and "Use Carrec Path to record a drive or draw a route." or "No recorded route. Click Record route to drive & capture a path.")
  end
 end
 local save = guiCreateButton(13,h-37,cameraPreview and 108 or 125,25,"Apply changes",false,frame)
 local cancelWidth = cameraPreview and 70 or 104
 local cancel = guiCreateButton(w-14-cancelWidth,h-37,cancelWidth,25,"Cancel",false,frame)
 local function leftClick(button,state)
  return button=="left" and (not state or state=="up")
 end
 addEventHandler("onClientGUIClick",cancel,function(button,state)
  if leftClick(button,state) then dyomCloseInspector() end
 end,false)
 local clearRoute
 local function readValues(ignorePosition)
 local result = {}
 local block,clip
 if readAnimation then block,clip = readAnimation() end
 for i, field in ipairs(fields) do
 if not (ignorePosition and (field.key=="x" or field.key=="y" or field.key=="z" or field.key=="interior")) then
 local element = controls[i]
 local raw
 if field.key=="skin" then
  raw=playerSkin.skin
  result.customModel=playerSkin.customModel or false
 elseif field.multiple then raw=lists[i]
 elseif field.filePicker then raw = audioFiles[i]
 elseif field.key=="block" and readAnimation then raw=block
 elseif field.key=="anim" and readAnimation then raw=clip
 elseif field.key=="clothes" and readClothes then raw=readClothes()
 elseif cutscene and field.key=="endFov" and result.mode~="linear" then raw = row.endFov or 0
 elseif manualValues[i] then
 raw = guiGetText(manualValues[i])
 elseif field.key == "seat" then
 local selected = guiComboBoxGetSelected(element)
 if selected >= 0 then raw = selected end
 elseif weaponRows[i] then
 raw = weaponRows[i][guiComboBoxGetSelected(element)]
 elseif field.values then
 raw = (trunkChoices[field] or field.values)[guiComboBoxGetSelected(element)+1]
 elseif type(field.default) == "boolean" then raw = guiCheckBoxGetSelected(element)
 elseif field.multiline then raw = guiGetText(element):gsub("[\r\n]+$","")
 else raw = guiGetText(element) end
 if field.key=="inputLetters" and result.inputMode=="Press key" and not D.read(field,raw) then
  raw=field.default
 end
 local value = D.read(field,raw)
 if value == nil then
 if fieldTabs[i] then guiSetSelectedTab(tabPanel,fieldTabs[i]) end
 if field.trunk then guiSetSelectedTab(tabPanel,trunkTab) end
 guiLabelSetColor(status,255,190,110)
 guiSetText(status,field.multiline and ("Use plain text, up to %d characters."):format(field.length)
 or ("Check " .. field.label .. "."))
 return
 end
 result[field.key] = value
 end
 end
 if preview and preview.catalogue then
  result.customModel=result.model==customBase and customModel or false
 end
 if variants then result.customWeapon=variants[guiComboBoxGetSelected(variantControl)] or false end
 if clearRoute then result.routeRec,result.routePoints,result.drivePath = "","","" end
 return result
 end
 addEventHandler("onClientGUIClick",save,function(button,state)
 if not leftClick(button,state) then return end
 local result = readValues()
 if not result then return end
 local ok, err, onClose = applyChanges(row,result,onApply)
 if ok == false then
  guiLabelSetColor(status,255,190,110)
  guiSetText(status,err or "Check the selected options.")
  return
 end
 cancelActive = nil
 dyomCloseInspector()
 if onClose then onClose() end
 end,false)
 if onMoveVehicle then
 local move = guiCreateButton(13,h-105,w-26,26,"Move vehicle",false,frame)
 addEventHandler("onClientGUIClick",move,function(button,state)
  if not leftClick(button,state) then return end
  local result = readValues(true)
  if not result then return end
  local draft = {}
  for key,value in pairs(row) do draft[key] = value end
  for key,value in pairs(result) do draft[key] = value end
  local ok,reason = onMoveVehicle(draft,function(position)
   if not isElement(frame) then return end
   if position then
    for key,value in pairs(position) do result[key] = value end
    local saved,err,onClose = applyChanges(row,result,onApply)
    if saved ~= false then
     cancelActive = nil
     dyomCloseInspector()
     if onClose then onClose() end
     return
    end
    guiSetText(status,err or "Could not move the vehicle.")
   end
   guiSetVisible(frame,true)
   guiBringToFront(frame)
  end)
  if ok then guiSetVisible(frame,false)
  else guiSetText(status,reason or "Could not move the vehicle.") end
 end,false)
 end
 if extraAction then
  local function actionButton(action,x,y,width)
   local button = guiCreateButton(x,y,width,25,action.label,false,frame)
   addEventHandler("onClientGUIClick",button,function(mouse,state)
    if not leftClick(mouse,state) then return end
    local result = readValues()
    if not result then return end
    local ok,err,onClose = action.run(result)
    if ok==false then
     guiLabelSetColor(status,255,190,110)
     guiSetText(status,err)
    elseif onClose then
     cancelActive = nil
     dyomCloseInspector()
     onClose()
    end
   end,false)
  end
  local moreTop = (cutscene and h-61 or extraAction.second and h-105 or h-73)-moreHeight
  for i,entry in ipairs(more) do
   local single = i==#more and i%2==1
   local half = (w-30)/2
   actionButton(entry,i%2==1 and 13 or 17+half,moreTop+math.floor((i-1)/2)*29,single and w-26 or half)
  end
  if cameraPreview then
   actionButton(extraAction,127,h-37,w-301)
   actionButton(cameraPreview,w-168,h-37,78)
  else
   actionButton(extraAction,144,h-37,w-270)
   if extraAction.second then actionButton(extraAction.second,13,h-105,w-26) end
  end
 elseif hasCarrec and C and dyomStartVehicleRecord then
 guiSetSize(status,w-160,26,false)
 local ghost = guiCreateButton(w-140,h-68,126,25,dyomGhostIsOn() and "Stop Ghost Preview" or "Ghost Preview",false,frame)
 addEventHandler("onClientGUIClick",ghost,function(button,state)
  if leftClick(button,state) then
   guiSetText(ghost,dyomGhostToggle() and "Stop Ghost Preview" or "Ghost Preview")
  end
 end,false)
 local midW = w-270
 local recW,clrW,colBtn
 if isVehicleRow and dyomOpenVehicleWorkshop then
  local colW = math.floor(midW*0.32)
  recW = math.floor(midW*0.44)
  clrW = midW-recW-colW-8
  colBtn = guiCreateButton(144+recW+clrW+8,h-37,colW,25,"Workshop",false,frame)
 else
  recW = math.floor(midW*0.64)
  clrW = midW-recW-4
 end
 local recBtn = guiCreateButton(144,h-37,recW,25,"Record route",false,frame)
 local clrBtn = guiCreateButton(144+recW+4,h-37,clrW,25,"Clear",false,frame)
 if colBtn then
  addEventHandler("onClientGUIClick",colBtn,function(button,state)
   if not leftClick(button,state) then return end
   local result = readValues()
   if not result then return end
   if dyomInspectorWorkshop(row,result,onApply,function(applied)
    if not applied and isElement(frame) then
     guiSetVisible(frame,true)
     guiBringToFront(frame)
    end
   end) then guiSetVisible(frame,false) end
  end,false)
 end
 addEventHandler("onClientGUIClick",recBtn,function(button,state)
  if not leftClick(button,state) then return end
  local result = readValues()
  if not result then return end
  dyomInspectorRecordRoute(title,row,result,isRouteObj,onApply,function(message)
   guiLabelSetColor(status,255,190,110)
   guiSetText(status,message)
  end)
 end,false)
 addEventHandler("onClientGUIClick",clrBtn,function(button,state)
  if not leftClick(button,state) then return end
  clearRoute = true
  guiLabelSetColor(status,255,210,110)
  guiSetText(status,"Apply changes to clear the route.")
 end,false)
 end
 guiBringToFront(frame)
end
