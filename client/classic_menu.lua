-- Classic DYOM menu: the keyboard menu of the original DYOM mod, as an optional editor style
-- (Main menu > Settings > Menu style). UP / DOWN select, SPACE chooses, LEFT / RIGHT change a value, F goes back
-- (F on the main menu closes it). 1 switches the mouse on: hover selects, left click chooses,
-- right click goes back, the wheel scrolls.
--
-- Everything the menu does goes through DyomEditorApi (end of client/editor.lua). The editor's forms
-- (dyomOpenInspector, the equipment window and the actor action queue) are shown as menu pages while
-- this style is on (client/inspector.lua). Catalogue browsers, the animation browser, mission files and
-- the vehicle workshop open their own windows, with the mouse.
local D = DyomOptions
local L = DyomLayout
local P = DyomAssetPreview
local sw,sh = guiGetScreenSize()

DyomClassicMenu = {}
local Menu = DyomClassicMenu

local pages = {}
local stack = {}
local typing, pendingEnter
local notice,noticeUntil = nil,0
local mouse = false
local cursorForced = false
local hovered, hoverArea, lastMouseX, lastMouseY
local files = {}
local putAfterSelected = true
local confirmKey, confirmUntil = nil,0

local function api() return DyomEditorApi end
local function mission() return api().mission() end
local function toast(text) notice,noticeUntil = tostring(text),getTickCount()+4000 end
local function clamp(value,low,high)
    if low and value < low then value = low end
    if high and value > high then value = high end
    return value
end
local function round(value,digits)
    local factor = 10^(digits or 2)
    return math.floor(value*factor+0.5)/factor
end
local function number(value)
    value = round(tonumber(value) or 0)
    if value%1 == 0 then return ("%d"):format(value) end
    return ("%g"):format(value)
end
local function multiplier() return (getKeyState("lctrl") or getKeyState("rctrl")) and 10 or 1 end
local function short(text,limit)
    text = tostring(text or ""):gsub("[\r\n]+"," ")
    limit = limit or 28
    if utf8.len(text) and utf8.len(text) > limit then return utf8.sub(text,1,limit-2).."..." end
    return text
end
-- a second SPACE within a few seconds confirms (New Mission, Delete Mission)
local function cancelConfirmation()
    if confirmKey then notice,confirmKey = nil,nil end
end

local function confirmed(key,question)
    if confirmKey == key and getTickCount() < confirmUntil then
        cancelConfirmation()
        return true
    end
    confirmKey,confirmUntil = key,getTickCount()+4000
    toast(question)
    return false
end

-------------------------------------------------------------------------------
-- State
-------------------------------------------------------------------------------
local function windowOpen()
    local a = api()
    return (DyomHome and DyomHome.legacyOpen and DyomHome.legacyOpen()) or P.isOpen() or (DyomAnimationBrowser and DyomAnimationBrowser.isOpen())
        or (DyomMissionPackageEditor and DyomMissionPackageEditor.isOpen())
        or (DyomPicker and DyomPicker.isOpen()) or (dyomVehicleWorkshopOpen and dyomVehicleWorkshopOpen())
        or (a and a.listOpen()) or false
end

local function helpOpen() return DyomHelp and DyomHelp.isOpen() end

function Menu.isOpen()
    local a = api()
    if not a or not L.classic or not isElement(L.window) or not guiGetVisible(L.window) then return false end
    if not a.active() or a.testing() or a.promptOpen() or a.placing() then return false end
    if windowOpen() or dyomCameraBusy() or dyomCutsceneActive then return false end
    if DyomReplay and DyomReplay.playing then return false end
    return true
end

function Menu.wantsForms() return L.classic end
-- the mouse is over the menu (a click beside it goes to the world)
function Menu.underMouse() return hoverArea or hovered ~= nil end
function Menu.wantsCursor() return mouse or windowOpen() end

function Menu.toggleMouse()
    mouse = not mouse
    showCursor(mouse)
    toast(mouse and "Mouse on: point and click, right click goes back. Press 1 to turn the mouse off."
        or "Mouse off. Press 1 to turn it back on.")
end

function Menu.show()
    if not L.classic or not isElement(L.window) then return end
    if not guiGetVisible(L.window) then L.setVisible(true) end
end

local function stopTyping()
    if typing then guiSetInputMode(typing.inputMode) end
    typing = nil
end

function Menu.reset()
    pendingEnter,hovered,hoverArea = nil,nil,nil
    cancelConfirmation()
    stopTyping()
    for i = #stack,2,-1 do stack[i] = nil end
    if stack[1] then stack[1].index,stack[1].offset,stack[1].page = 1,0,nil end
end

-------------------------------------------------------------------------------
-- Stack
-------------------------------------------------------------------------------
-- pages are rebuilt a few times a second and after every action (item texts update every frame)
local function invalidate()
    hovered = nil
    for _,entry in ipairs(stack) do entry.page = nil end
end

local function push(build,extra)
    cancelConfirmation()
    hovered = nil
    local entry = {build=build,index=1,offset=0}
    for key,value in pairs(extra or {}) do entry[key] = value end
    -- pages opened from a form belong to it and close with it
    local top = stack[#stack]
    if top and top.form and entry.form == nil then entry.form = true end
    stack[#stack+1] = entry
    return entry
end

local function remove(entry,cancel)
    for i = #stack,2,-1 do
        if stack[i] == entry then
            -- take the pages off first: a cancel action may open a new form (the action queue does)
            local removed = {}
            while #stack >= i do removed[#removed+1] = table.remove(stack) end
            invalidate()
            if cancel then
                for _,page in ipairs(removed) do
                    local fn = page.cancel
                    page.cancel = nil
                    if fn then fn() end
                end
            end
            return true
        end
    end
end

-- dyomCloseInspector(): every form page (and what was opened from it) closes, with its cancel action
function Menu.closeForms()
    stopTyping()
    for i = 2,#stack do
        if stack[i] and stack[i].form then return remove(stack[i],true) end
    end
end

function Menu.formOpen()
    for i = 2,#stack do if stack[i].form then return true end end
    return false
end

-- the category of the page that is open, and of the forms opened from it (client/design.lua)
local sections = {}
function Menu.section()
    for i = #stack,1,-1 do
        if sections[stack[i].build] then return sections[stack[i].build] end
    end
end

-- the action that closes the form applied its changes: closing it is not a cancel
function Menu.formDone()
    for i = 2,#stack do stack[i].cancel = nil end
end

local function back()
    cancelConfirmation()
    if typing then stopTyping(); return end
    local top = stack[#stack]
    if #stack <= 1 then
        L.setVisible(false)
        if mouse then showCursor(false) end
        return
    end
    table.remove(stack)
    invalidate()
    if top.keep then top.cancel = nil end       -- going back from this page keeps what was chosen
    if top.cancel then
        local fn = top.cancel
        top.cancel = nil
        fn()
    end
    if top.onBack then top.onBack() end
end

local function pop() back() end

-------------------------------------------------------------------------------
-- Typing
-------------------------------------------------------------------------------
local function beginTyping(label,initial,numeric,commit,maxLength)
    typing = {label=label,text=tostring(initial or ""),numeric=numeric,commit=commit,max=maxLength or 40,fresh=true}
    typing.inputMode = guiGetInputMode()
    guiSetInputMode("no_binds")
end

local function finishTyping()
    local state = typing
    -- The displayed number may be rounded. Accepting it unchanged must
    -- keep the full stored value. A rejected edit stays open for correction.
    if not state or state.fresh then return stopTyping() end
    local ok,reason = state.commit(state.text)
    if ok == false then return toast(reason or "That value is not allowed.") end
    if typing == state then stopTyping() end
    invalidate()
end

-------------------------------------------------------------------------------
-- Items
-------------------------------------------------------------------------------
local function link(text,run,disabled) return {text=text,run=run,disabled=disabled} end
local function separator(text) return {text=text,separator=true} end

local function numberItem(label,get,set,low,high,step,show,typed)
    local function value() return tonumber(get()) or low or 0 end
    return {
        text=function() return label..": "..(show and show(value()) or number(value())) end,
        left=function() set(clamp(round(value()-(step or 1)*multiplier()),low,high)) end,
        right=function() set(clamp(round(value()+(step or 1)*multiplier()),low,high)) end,
        run=typed or function()
            beginTyping(label,number(value()),true,function(text)
                local number = tonumber(text)
                if not number or number ~= number then return false,"Enter a number." end
                return set(clamp(number,low,high))
            end,12)
        end,
    }
end

local function cycleItem(label,values,get,set,name,run)
    local function index()
        local current = get()
        for i,value in ipairs(values) do if value == current then return i end end
        return 0
    end
    local function change(direction)
        if #values == 0 then return end
        local i = index()
        if i == 0 then i = direction > 0 and 0 or 1 end
        set(values[(i-1+direction)%#values+1])
    end
    return {
        text=function()
            local value = get()
            return label..": "..tostring(name and name(value) or value)
        end,
        left=function() change(-1) end,right=function() change(1) end,
        run=run or function() change(1) end,
    }
end

local function toggleItem(label,get,set,on,off)
    local function flip() set(not get()) end
    return {text=function() return label..": "..(get() and (on or "On") or (off or "Off")) end,
        run=flip,left=flip,right=flip}
end

local function textItem(label,get,set,length,numeric)
    return {
        text=function() return label..": "..short(get(),24) end,
        run=function() beginTyping(label,tostring(get() or ""),numeric,set,length or 40) end,
    }
end

-- one line per row of a mission list, chosen with LEFT / RIGHT; SPACE lists them all
local function rowName(group,index)
    local row = api().rows(group)[index]
    if not row then return "-" end
    if group == "objectives" then return api().describe(row) end
    if group == "peds" then return ("%s (skin %s)"):format(row.name or "Actor",tostring(row.model)) end
    if group == "vehicles" then
        return ("%s (%s)"):format(row.name or "Vehicle",getVehicleNameFromModel(row.model or 0) or tostring(row.model))
    end
    if group == "pickups" then
        if row.kind == "weapon" then return getWeaponNameFromID(row.weapon or 0) or "Weapon" end
        return (row.name and row.name ~= "Pick-up" and row.name) or ((row.kind or "object"):gsub("^%l",string.upper))
    end
    if group == "objects" then return ("%s [%s]"):format(row.name or "Object",tostring(row.model)) end
    return "-"
end

local function listPage(title,group,onChoose)
    return function()
        local rows = api().rows(group)
        local items = {}
        for i in ipairs(rows) do
            items[#items+1] = link(("%d. %s"):format(i,short(rowName(group,i),34)),function()
                pop()
                onChoose(i)
            end)
        end
        if #items == 0 then items[1] = link("Nothing placed yet",nil,true) end
        local selected = api().selected(group)
        return {title=title,header=title,items=items,initial=selected}
    end
end

local function selectorItem(label,group,singular)
    local function change(direction)
        local count = #api().rows(group)
        if count == 0 then return toast("Nothing placed yet.") end
        local current = api().selected(group) or (direction > 0 and 0 or 1)
        api().select(group,(current-1+direction)%count+1)
    end
    return {
        text=function()
            local count = #api().rows(group)
            local index = api().selected(group)
            if count == 0 then return label..": none placed" end
            if not index then return label..": none" end
            return ("%s: %d / %d"):format(label,index,count)
        end,
        left=function() change(-1) end,right=function() change(1) end,
        run=function()
            push(listPage("Select "..singular,group,function(i) api().select(group,i) end))
        end,
    }
end

-- Loading a mission, a draft or Undo leaves nothing selected. An action on "the selected one" then asks which one
-- (or takes the only one there is) instead of being greyed out.
local nouns = {peds="actor",vehicles="car",pickups="pickup",objects="object",objectives="objective"}
local function withRow(group,run)
    local index = api().selected(group)
    if index then return run(index) end
    local count = #api().rows(group)
    if count == 0 then return end
    local function choose(i)
        api().select(group,i)
        run(i)
    end
    if count == 1 then return choose(1) end
    push(listPage("Select "..nouns[group]:gsub("^%l",string.upper),group,choose))
end

local function missing(group)
    return #api().rows(group) == 0 and ("There is no %s in this mission yet."):format(nouns[group])
end

local function rowAction(label,group,run)
    return link(label,function() withRow(group,run) end,missing(group))
end

-- the same settings for several rows at once: tick them, then fill in the form
local function editSeveral(group,title)
    local items = {}
    for i,row in ipairs(api().rows(group)) do items[i] = {value=i,label=("%d: %s"):format(i,row.name or "")} end
    DyomPicker.open{title="Select "..title.." to edit",items=items,multiple=true,current={},onPick=function(ids)
        if #ids > 0 then api().editSelected(group,ids) end
    end}
end

local function stageItem(label,group,key)
    local function index() return api().selected(group) end
    -- LEFT / RIGHT with nothing selected: choose one first
    local function change(value)
        if not index() and #api().rows(group) > 1 then return withRow(group,function() end) end
        withRow(group,value)
    end
    local function current()
        local row = index() and api().rows(group)[index()]
        return row and (row[key] or 0) or 0
    end
    local function set(value)
        if not index() then return toast("Select one first.") end
        local ok,reason = api().setStage(group,index(),key,value)
        if ok == false then toast(reason) end
    end
    local count = function() return #mission().objectives end
    return {
        text=function()
            if not index() then return label end
            local value = current()
            if key == "spawn" then return label..": "..(value == 0 and "at start" or ("objective "..value)) end
            return label..": "..(value == 0 and "never" or ("after objective "..value))
        end,
        disabled=missing(group),
        left=function() change(function() set(clamp(current()-1,0,count())) end) end,
        right=function() change(function() set(clamp(current()+1,0,count())) end) end,
        -- SPACE: with the selected objective, like the original DYOM
        run=function()
            local objective = api().selected("objectives")
            if not objective then return toast("Select an objective first (Objectives > Select Objective).") end
            withRow(group,function() set(objective) end)
        end,
    }
end

-------------------------------------------------------------------------------
-- Field items for forms (same fields as the editor's inspector)
-------------------------------------------------------------------------------
local presetNames = {manual="Manual",rookie="Poor",trained="Gangster",expert="Hitman"}
local walkNames = {[0]="DEFAULT",[54]="PLAYER",[55]="PLAYER_FAT",[56]="PLAYER_MUSCULAR",
    [57]="ROCKET",[58]="ROCKET_FAT",[59]="ROCKET_MUSCULAR",[60]="ARMED",[61]="ARMED_FAT",
    [62]="ARMED_MUSCULAR",[63]="BASEBALLBAT",[64]="BASEBALLBAT_FAT",[65]="BASEBALLBAT_MUSCULAR",
    [66]="CHAINSAW",[67]="CHAINSAW_FAT",[68]="CHAINSAW_MUSCULAR",[69]="SNEAK",[70]="JETPACK",
    [118]="MAN",[119]="SHUFFLE",[120]="OLDMAN",[121]="GANG1",[122]="GANG2",[123]="OLDFATMAN",
    [124]="FATMAN",[125]="JOGGER",[126]="DRUNKMAN",[127]="BLINDMAN",[128]="SWAT",
    [129]="WOMAN",[130]="SHOPPING",[131]="BUSYWOMAN",[132]="SEXYWOMAN",[133]="PRO",
    [134]="OLDWOMAN",[135]="FATWOMAN",[136]="JOGWOMAN",[137]="OLDFATWOMAN",[138]="SKATE"}
local walkIds = {}
for id = 0,138 do if D.walks[id] then walkIds[#walkIds+1] = id end end
local skipKeys = {patrolPath=true,drivePath=true,path=true,routeRec=true,routePoints=true}

local function weaponLabel(id)
    id = tonumber(id) or 0
    if id == 0 then return "Unarmed" end
    return getWeaponNameFromID(id) or tostring(id)
end

local weaponIds = D.weaponIds

local function characterWeapon(label,character,change,min,occupied)
    local list=weaponIds(min or 0)
    local names={}
    for _,row in ipairs(DyomMissionModels.rows("weapons")) do
        if not row.error then
            list[#list+1]=row.id
            names[row.id]=weaponLabel(row.weapon).." / "..row.name
        end
    end
    -- The primary weapon cannot occupy an equipment slot. Keep both
    -- arrows and the full catalogue on the same set of choices.
    if occupied then
        for i=#list,1,-1 do
            local _,base=D.weaponVariant(list[i])
            local weapon=base or list[i]
            if weapon~=0 and occupied[getSlotFromWeapon(weapon)] then table.remove(list,i) end
        end
    end
    local function get() return character.customWeapon or character.weapon or 0 end
    local function set(value)
        local id,base=D.weaponVariant(value)
        change(base or value,id)
    end
    local function name(value)
        if type(value)=="string" then return names[value] or value end
        return weaponLabel(value)
    end
    return cycleItem(label,list,get,set,name,function()
        push(function()
            local items,initial={},1
            for i,value in ipairs(list) do
                if value==get() then initial=i end
                items[i]=link(name(value),function() set(value); pop() end)
            end
            return {title="Weapons",header=label,items=items,initial=initial}
        end)
    end)
end

local function optionLabel(field,item)
    if field.optionLabel then return field.optionLabel(item) end
    local key = field.key
    if key == "entrySpeed" then return item == "instant" and "Teleport to vehicle" or tostring(item):gsub("^%l",string.upper) end
    if key == "drivePreset" or key == "shootPreset" then return presetNames[item] or tostring(item) end
    if key == "group" or key == "enemyGroup" then return D.groupLabels[item] or tostring(item) end
    if key == "behaviour" then return D.behaviourLabels[item] or tostring(item) end
    if key == "weather" then return D.weatherNames[(tonumber(item) or -1)+1] or "Unchanged" end
    if type(item) == "string" then return (item:gsub("^%l",string.upper)) end
    return tostring(item)
end

local function idName(field,value)
    local label = tostring(field.label or "")
    local id = tonumber(value)
    if not id or id <= 0 then return nil end
    local group = (label:find("Actor ID") or label:find("^Actor")) and "peds"
        or (label:find("Vehicle") or field.key == "vehicle" or field.key == "glue" or field.key == "car") and "vehicles"
        or label:find("Object ID") and "objects" or nil
    if not group then return nil end
    local row = api().rows(group)[id]
    return row and short(rowName(group,id),18) or "missing"
end

local function showNumber(field,value)
    value = tonumber(value) or 0
    if value == 0 and field.zero then return field.zero end
    if field.key == "seat" then return value == 0 and "Driver" or ("Passenger "..value) end
    if field.key == "walk" then return ("%s (%d)"):format(walkNames[value] or "?",value) end
    local text = number(value)
    local name = idName(field,value)
    return name and (text.." - "..name) or text
end

-- items for `field` editing draft[field.key]; setValue(field,value) stores and previews the change
local function fieldItem(field,draft,setValue,catalogue,pickup)
    local key = field.key
    local label = tostring(field.label or key)
    local function get() return draft[key] end
    local function set(value) setValue(field,value) end
    if key=="skin" then
        local function choose(item)
            draft.customModel=item.customModel
            set(item.model)
        end
        local function browse() P.browsePlayerSkins(draft,choose) end
        return {
            text=function() return label..": "..short(D.teleportSkinLabel(draft),24) end,
            run=browse,right=browse,
            left=function() choose({model=-1}) end,
        }
    end
    if field.multiple then
        return link(function() return label..": "..(get()=="" and "None" or short(get(),20)) end,
            function() DyomPicker.pickIds(field,get(),set) end)
    end
    if field.values then
        local values=field.trunk and DyomTrunk.choices(get()) or field.values
        return cycleItem(label,values,get,set,function(value) return optionLabel(field,value) end)
    end
    if type(field.default) == "boolean" then return toggleItem(label,function() return draft[key] == true end,set) end
    if field.filePicker or key == "sound" then
        return {
            text=function() local value = get(); return label..": "..(value and value ~= "" and short(value,20) or "none") end,
            run=function()
                if not DyomMissionPackageEditor.open(nil,function(source) set(source) end,nil,get()) then
                    toast("Save the mission in a folder first.")
                end
            end,
            left=function() set("") end,
        }
    end
    if key=="weapon" and (pickup or catalogue and catalogue.kind=="ped") then
        return characterWeapon(label,draft,function(base,id)
            draft.customWeapon=id
            set(base)
        end,field.min)
    end
    if field.min and (key == "weapon" or (field.max == 46 and tostring(label):find("[Ww]eapon"))) then
        local list = weaponIds(field.min)
        return cycleItem(label,list,get,set,weaponLabel,function()
            push(function()
                local items = {}
                for _,id in ipairs(list) do
                    items[#items+1] = link(weaponLabel(id),function() set(id); pop() end)
                end
                return {title="Weapons",header=label,items=items,initial=(function()
                    for i,id in ipairs(list) do if id == get() then return i end end
                end)()}
            end)
        end)
    end
    if key == "walk" then return cycleItem(label,walkIds,get,set,function(value) return showNumber(field,value) end) end
    if key == "model" and catalogue then
        local rows = catalogue.rows()
        local models,names = {},{}
        for _,row in ipairs(rows) do models[#models+1] = row.model; names[row.model] = row.name end
        return cycleItem(label,models,get,function(value) draft.customModel=nil; set(value) end,function(value)
            if draft.customModel then return draft.customModel end
            return ("%s (%s)"):format(names[value] or "?",tostring(value))
        end,function()
            P.browse(catalogue.title,catalogue.kind,catalogue.rows(),tonumber(get()),function(item)
                draft.customModel=item.customModel
                set(item.model)
            end,nil,{customModel=draft.customModel,selectOnly=true})
        end)
    end
    if field.min then
        local step = 1
        if key == "rot" or (field.max-field.min) >= 360 and field.float then step = 5 end
        if key == "x" or key == "y" or key == "z" then step = 0.5 end
        if field.float and (field.max-field.min) <= 20 then step = 0.1 end
        if field.float and (field.max-field.min) > 20 and (field.max-field.min) < 360 then step = 1 end
        return numberItem(label,get,set,field.min,field.max,step,function(value) return showNumber(field,value) end,function()
            beginTyping(label,number(tonumber(get()) or field.default or 0),true,function(text)
                local number = tonumber(text)
                if not number or number ~= number then return false,"Enter a number." end
                local value = D.read(field,field.allowZero and number==0 and 0 or clamp(number,field.min,field.max))
                if value == nil then return false,("%s: %s to %s%s."):format(label,field.min,field.max,
                    field.float and "" or ", whole numbers") end
                set(value)
            end,12)
        end)
    end
    return textItem(label,get,function(text)
        if D.read(field,text) == nil then
            return false,field.multiline and ("Use plain text, up to %d characters."):format(field.length or 0)
                or ("Check "..label..".")
        end
        set(text)
    end,field.length or 64)
end

-- classic pages for the animation fields (block + anim) and clothes
local ORIGINAL = "Original DYOM animations"
-- (an item with `clip` is previewed while it is under the cursor: client/classic_animation.lua)
local function animationItem(draft,setValue,fieldsByKey,source)
    local originals = DyomOriginalAnimations or {}
    local function preview(item,block,clip)
        item.clip = type(block) == "function" and block or function() return block,clip end
        item.source = source
        return item
    end
    local function current() return draft.block or "",draft.anim or "" end
    local function pick(block,clip)
        setValue(fieldsByKey.block,block)
        setValue(fieldsByKey.anim,clip)
    end
    local function originalIndex()
        local block,clip = current()
        for i,entry in ipairs(originals) do
            if entry[2]:lower() == block:lower() and entry[3]:lower() == clip:lower() then return i end
        end
    end
    local function step(direction)
        if #originals == 0 then return end
        local i = originalIndex() or (direction > 0 and 0 or 1)
        local entry = originals[(i-1+direction)%#originals+1]
        pick(entry[2],entry[3])
    end
    local function clipsPage(block)
        return function()
            local items,initial = {},nil
            if block == ORIGINAL then
                for _,entry in ipairs(originals) do
                    items[#items+1] = preview(link(("%d. %s / %s"):format(entry[1],entry[2],entry[3]),function()
                        pick(entry[2],entry[3]); pop(); pop()
                    end),entry[2],entry[3])
                end
                initial = originalIndex()
            else
                local chosenBlock,chosen = current()
                for _,clip in ipairs((DyomAnimations or {})[block] or {}) do
                    items[#items+1] = preview(link(clip,function() pick(block,clip); pop(); pop() end),block,clip)
                    if chosenBlock:lower() == block:lower() and chosen:lower() == clip:lower() then initial = #items end
                end
            end
            return {title="Animations",header=block,items=items,initial=initial}
        end
    end
    local function blocksPage()
        local items = {}
        if #originals > 0 then items[#items+1] = link(ORIGINAL,function() push(clipsPage(ORIGINAL)) end) end
        local blocks = {}
        for block in pairs(DyomAnimations or {}) do blocks[#blocks+1] = block end
        table.sort(blocks,DyomAnimationOrder)
        for _,block in ipairs(blocks) do items[#items+1] = link(block,function() push(clipsPage(block)) end) end
        items[#items+1] = preview(link("No Animation",function() pick("",""); pop() end),"","")
        return {title="Animations",header="Animation blocks",items=items}
    end
    return preview({
        text=function()
            local block,clip = current()
            return "Animation: "..((block == "" or clip == "") and "none" or short(block.." / "..clip,26))
        end,
        left=function() step(-1) end,right=function() step(1) end,
        run=function() push(blocksPage) end,
    },current)
end

local function clothesItem(field,draft,setValue)
    local function outfit()
        local slots = {}
        for _,piece in ipairs(D.clothing(draft[field.key] or "") or {}) do slots[piece[1]] = piece end
        return slots
    end
    local function store(slots)
        local entries = {}
        for slot = 0,17 do if slots[slot] then entries[#entries+1] = table.concat(slots[slot],",") end end
        setValue(field,table.concat(entries,";"))
    end
    local function choices(slot)
        local list = {}
        local index = 0
        while true do
            local texture,model = getClothesByTypeIndex(slot,index)
            if not texture or not model then break end
            list[#list+1] = {slot,texture,model}
            index = index+1
        end
        return list
    end
    local function slotItem(slot)
        local list = choices(slot)
        local function position()
            local piece = outfit()[slot]
            if not piece then return 0 end
            for i,choice in ipairs(list) do if choice[2] == piece[2] and choice[3] == piece[3] then return i end end
            return 0
        end
        local function change(direction)
            local slots = outfit()
            local i = (position()+direction)%(#list+1)
            slots[slot] = i > 0 and list[i] or nil
            store(slots)
        end
        return {
            text=function()
                local piece = outfit()[slot]
                return (getClothesTypeName(slot) or ("Slot "..slot))..": "..(piece and (piece[2].." ["..piece[3].."]") or "default")
            end,
            left=function() change(-1) end,right=function() change(1) end,run=function() change(1) end,
        }
    end
    return {
        text=function()
            local count = 0
            for _ in pairs(outfit()) do count = count+1 end
            return "Clothes: "..(count == 0 and "default" or (count.." pieces"))
        end,
        run=function()
            push(function()
                local items = {}
                for slot = 0,17 do items[#items+1] = slotItem(slot) end
                return {title="Clothes",header="CJ clothes",items=items}
            end)
        end,
    }
end

-------------------------------------------------------------------------------
-- Forms: dyomOpenInspector while the classic style is on
-------------------------------------------------------------------------------
function Menu.openForm(title,fields,row,onApply,onRotation,onCancel,extra,onChange,onMove,preview)
    stopTyping()
    Menu.show()
    local hasCarrec,isVehicleRow,isRouteObj = false,false,false
    for _,field in ipairs(fields) do
        if field.key == "routeRec" and row.type ~= "race" then hasCarrec = true end
        if field.key == "model" then isVehicleRow = true end
        if field.key == "routeAction" then isRouteObj = true end
    end
    local shown,fieldsByKey = {},{}
    for _,field in ipairs(fields) do
        if not field.hidden and not skipKeys[field.key] then
            shown[#shown+1] = field
            fieldsByKey[field.key] = field
        end
    end
    local draft = {}
    for _,field in ipairs(shown) do
        local value = row[field.key]
        if value == nil then value = field.default end
        draft[field.key] = value
    end
    local catalogue = preview and preview.catalogue
    local pickup=preview and preview.pickup
    if catalogue or pickup or fieldsByKey.skin then draft.customModel=row.customModel end
    if catalogue or pickup then draft.customWeapon=row.customWeapon end
    local entry,clearRoute
    local clipSource = {skin=function()
        if draft.model then return DyomMissionModels.id("actors",draft.model,draft.customModel) end
        return preview and preview.skin and preview.skin(draft.target)
    end}
    for key,value in pairs(preview and preview.animation or {}) do clipSource[key] = value end
    local function setValue(field,value)
        draft[field.key] = value
        for _,other in ipairs(shown) do
            if other.dependsOn==field.key then other.updateChoices(value,draft[other.key]) end
        end
        if field.key == "rot" and onRotation and type(value) == "number" then onRotation(value) end
        if onChange then onChange(field.key,value) end
    end
    local function collect(ignorePosition)
        local result = {}
        if clearRoute then result.routeRec,result.routePoints,result.drivePath = "","","" end
        if catalogue or fieldsByKey.skin then result.customModel=draft.customModel or false end
        if pickup or catalogue and catalogue.kind=="ped" then result.customWeapon=draft.customWeapon or false end
        for index,field in ipairs(shown) do
            local key = field.key
            if not (ignorePosition and (key == "x" or key == "y" or key == "z" or key == "interior")) then
                local value = D.read(field,draft[key])
                if value == nil and field.enabledBy and draft[field.enabledBy] ~= field.enabledValue then
                    value = field.default
                end
                if value == nil then
                    toast("Check "..tostring(field.label)..".")
                    entry.show(key)
                    return nil
                end
                result[key] = value
            end
        end
        return result
    end
    local function finish(onClose)
        if clearRoute and dyomRemoveCarrecPreview then dyomRemoveCarrecPreview(row) end
        entry.cancel = nil
        remove(entry,false)
        if onClose then onClose() end
    end
    local function action(label,run)
        return link(label,function()
            local values = collect()
            if not values then return end
            local ok,reason,onClose = run(values)
            if ok == false then toast(reason or "Check the options.") end
            if onClose then finish(onClose) end
        end)
    end
    -- The form's own page lists its groups (client/classic_groups.lua); each opens a page with its options. A
    -- part is one such page: its items, and which of them edits which field.
    local root,groups = DyomClassicGroups.arrange(shown)
    local function makePart(keyList,group)
        local part = {items={},keys={},checkpoints={},group=group}
        local items = part.items
        for _,key in ipairs(keyList) do
            local original = fieldsByKey[key]
            local field = DyomClassicGroups.field(original,group ~= nil)
            if field.checkpoint then
                part.checkpoints[key]=#items+1
                items[#items+1]=link("Set checkpoint "..field.checkpoint.." here",function()
                    local x,y,z=getElementPosition(localPlayer)
                    for axis,value in pairs({x=x,y=y,z=z,interior=getElementInterior(localPlayer)}) do
                        setValue(fieldsByKey[axis..field.checkpoint],value)
                    end
                end)
            end
            if key=="image" then
                items[#items+1]=link("Mission images",function()
                    DyomMissionPackageEditor.images(function(value) setValue(original,value) end,nil,draft.image)
                end)
            end
            local heading = group and group.headings and group.headings[key] or not group and field.section
            if heading and #items > 0 then items[#items+1] = separator(heading) end
            local item
            if key == "block" and fieldsByKey.anim then item = animationItem(draft,setValue,fieldsByKey,clipSource)
            elseif key == "anim" and fieldsByKey.block then item = nil
            elseif key == "clothes" then item = clothesItem(original,draft,setValue)
            else item = fieldItem(field,draft,setValue,catalogue,pickup) end
            if item then
                items[#items+1] = item
                part.keys[#items] = key
            end
        end
        return part
    end
    local function refreshPart(part)
        for index,key in pairs(part.keys) do
            local field,item=fieldsByKey[key],part.items[index]
            local group=part.group
            if key=="clothes" and fieldsByKey.model then
                item.disabled=draft.model~=0 or not not draft.customModel
            end
            if field.enabledBy then
                item.disabled=draft[field.enabledBy]~=field.enabledValue
                if part.checkpoints[key] then part.items[part.checkpoints[key]].disabled=item.disabled end
            elseif group and group.unavailable then item.disabled=group.unavailable(key,draft)
            elseif key=="trailerAttach" and D.trailerTows then item.disabled=not D.trailerTows[draft.model] end
            local modes = row.type=="cutscene" and D.cameraFieldModes[key]
            if modes then item.disabled = not modes[draft.mode] end
        end
    end
    local main = makePart(root)
    local items = main.items
    local routePart
    local function openPart(part,index)
        local page = push(function()
            refreshPart(part)
            return {title="Edit",header=title..": "..part.group.name,items=part.items,info=part.group.info,wide=true}
        end)
        if index then page.index = index end
    end
    if #groups > 0 and #items > 0 then items[#items+1] = separator("More options") end
    local parts = {main}
    for _,group in ipairs(groups) do
        local part = makePart(group.keys,group)
        parts[#parts+1] = part
        if group.route then routePart = part end
        part.link = link(group.name.." >",function() openPart(part) end)
        items[#items+1] = part.link
    end
    items[#items+1] = separator("")
    if extra then
        local actions = {action(extra.label,extra.run)}
        if extra.second then actions[#actions+1] = action(extra.second.label,extra.second.run) end
        for _,more in ipairs(extra.more or {}) do actions[#actions+1] = action(more.label,more.run) end
        if #actions > 3 then
            local name = extra.menu or "More actions"
            actions[#actions+1] = separator("")
            actions[#actions+1] = link("Back",function() pop() end)
            items[#items+1] = link(name.." >",function()
                push(function() return {title="Edit",header=title..": "..name,items=actions,wide=true} end)
            end)
        else
            for _,item in ipairs(actions) do items[#items+1] = item end
        end
    end
    if onMove then
        items[#items+1] = link("Move Vehicle",function()
            local values = collect(true)
            if not values then return end
            local working = {}
            for key,value in pairs(row) do working[key] = value end
            for key,value in pairs(values) do working[key] = value end
            local ok,reason = onMove(working,function(position)
                if not position then return end
                for key,value in pairs(position) do values[key] = value end
                local saved,err,onClose = onApply(values)
                if saved == false then return toast(err or "Could not move the vehicle.") end
                finish(onClose)
            end)
            if not ok then toast(reason or "Could not move the vehicle.") end
        end)
    end
    if hasCarrec and DyomCarrec and dyomStartVehicleRecord and not extra then
        -- with the route's own options, when they have a page
        local list = routePart and routePart.items or items
        if routePart then list[#list+1] = separator("Recording") end
        list[#list+1] = link("Record Route",function()
            local values = collect()
            if values then dyomInspectorRecordRoute(title,row,values,isRouteObj,onApply,toast) end
        end)
        list[#list+1] = link("Ghost Preview",function() dyomGhostToggle() end)
        list[#list+1] = link("Clear Recorded Route",function()
            clearRoute = true
            toast("Apply changes to clear the route.")
        end)
        if isVehicleRow and dyomOpenVehicleWorkshop then
            items[#items+1] = link("Workshop",function()
                local values = collect()
                if values and not dyomInspectorWorkshop(row,values,onApply,function() end) then
                    toast("Close the camera first.")
                end
            end)
        end
    end
    items[#items+1] = link("Apply Changes",function()
        local values = collect()
        if not values then return end
        local ok,reason,onClose = onApply(values)
        if ok == false then return toast(reason or "Check the selected options.") end
        finish(onClose)
    end)
    items[#items+1] = link("Cancel",function() remove(entry,true) end)
    for _,part in ipairs(parts) do
        if part.group then
            part.items[#part.items+1] = separator("")
            part.items[#part.items+1] = link("Back",function() pop() end)
        end
    end
    local info
    if fieldsByKey.skin then info={"SPACE on Player skin opens the catalogue. LEFT resets it to Unchanged."} end
    if hasCarrec and DyomCarrec and type(row.routeRec) == "string" and row.routeRec ~= "" then
        local recorded = DyomCarrec.info(row.routeRec)
        if recorded then
            local shots = recorded.shots > 0 and (" | Shots: %d"):format(recorded.shots) or ""
            info = {("Recorded route: %.1fs, %.0fm%s"):format(recorded.duration,recorded.distance,shots)}
        end
    end
    entry = push(function()
        refreshPart(main)
        for _,part in ipairs(parts) do
            if part.group and part.group.disabled then part.link.disabled = part.group.disabled(draft) and true or false end
        end
        return {title="Edit",header=title,items=items,info=not clearRoute and info or nil,wide=true}
    end,{form=true,cancel=onCancel})
    -- goes to a field that needs correcting, on whichever page it is
    function entry.show(wanted)
        while #stack > 1 and stack[#stack] ~= entry do table.remove(stack) end
        invalidate()
        for _,part in ipairs(parts) do
            for index,key in pairs(part.keys) do
                if key == wanted then
                    if part.group then openPart(part,index) else entry.index = index end
                    return
                end
            end
        end
    end
end

-- "Co-op players" (client/editor_coop.lua): places and skins of players 2 to 4
function Menu.openTeam(team)
    stopTyping()
    Menu.show()
    local spec = team.spec
    local entry
    local items = {}
    for id = DyomCoopPlayers.FIRST,DyomCoopPlayers.LAST do
        items[#items+1] = separator(("Player %d"):format(id))
        items[#items+1] = {
            text=function() return "Position: "..team.placeText(id) end,
            left=function() if team.placed(id) then team.clearPlace(id) end end,
            run=function() team.place(id,function() remove(entry,false) end) end,
        }
        items[#items+1] = {
            text=function() return "Skin: "..short(team.skinText(id),24) end,
            left=function() if team.dressed(id) then team.setSkin(id) end end,
            run=function() team.browse(id,invalidate) end,
        }
    end
    items[#items+1] = separator("")
    items[#items+1] = link("Done",function() pop() end)
    local info = {"SPACE sets it, LEFT resets it."}
    for sentence in spec.note:gmatch("[^%.]+%.") do info[#info+1] = (sentence:gsub("^%s+","")) end
    entry = push(function()
        return {title="Player",header=spec.title,items=items,wide=true,info=info}
    end,{form=true,keep=true,cancel=spec.cancel,onBack=spec.done})
end

-- dyomOpenEquipment: armour and one weapon for each weapon slot
local slotNames = {[0]="Hand",[1]="Melee",[2]="Pistol",[3]="Shotgun",[4]="SMG",[5]="Rifle",[6]="Sniper",
    [7]="Heavy",[8]="Thrown",[9]="Special",[10]="Gift",[11]="Equipment",[12]="Detonator"}
function Menu.openEquipment(player,onApply)
    stopTyping()
    Menu.show()
    local armour = tonumber(player.armour) or 0
    local bySlot = {}
    for _,weapon in ipairs(D.equipmentWeapons(player.weapons or "") or {}) do
        bySlot[getSlotFromWeapon(weapon[1])] = {D.equippedVariant(player,weapon[1]) or weapon[1],weapon[2]}
    end
    local primary = tonumber(player.weapon) or 0
    local primarySlot = primary > 0 and getSlotFromWeapon(primary) or nil
    local slotWeapons = {}
    for _,id in ipairs(weaponIds(1)) do
        local slot = getSlotFromWeapon(id)
        if slot then
            slotWeapons[slot] = slotWeapons[slot] or {}
            table.insert(slotWeapons[slot],id)
        end
    end
    for _,row in ipairs(DyomMissionModels.rows("weapons")) do
        if not row.error then
            local list=slotWeapons[getSlotFromWeapon(row.weapon)]
            if list then list[#list+1]=row.id end
        end
    end
    local entry
    local items = {numberItem("Armour",function() return armour end,function(value) armour = math.floor(value) end,0,100,5)}
    for slot = 0,12 do
        local list = slotWeapons[slot]
        if list then
            if slot == primarySlot then
                items[#items+1] = link(("%s: %s (main weapon)"):format(slotNames[slot],weaponLabel(primary)),nil,true)
            else
                local function change(direction)
                    local current = bySlot[slot] and bySlot[slot][1]
                    local index = 0
                    for i,id in ipairs(list) do if id == current then index = i end end
                    index = (index+direction)%(#list+1)
                    bySlot[slot] = index > 0 and {list[index],bySlot[slot] and bySlot[slot][2] or 100} or nil
                end
                items[#items+1] = {
                    text=function()
                        local weapon = bySlot[slot]
                        return slotNames[slot]..": "..(weapon and ("%s (%d)"):format(type(weapon[1])=="string" and weapon[1] or weaponLabel(weapon[1]),weapon[2]) or "none")
                    end,
                    left=function() change(-1) end,right=function() change(1) end,
                    run=function()
                        if not bySlot[slot] then return change(1) end
                        beginTyping("Ammo",tostring(bySlot[slot][2]),true,function(text)
                            local count = tonumber(text)
                            if not count or count%1 ~= 0 or count < 1 or count > 99999 then return false,"Ammo: 1 to 99999." end
                            bySlot[slot][2] = count
                        end,5)
                    end,
                }
            end
        end
    end
    items[#items+1] = separator("")
    items[#items+1] = link("Apply Changes",function()
        local parts,variants = {},{}
        for slot = 0,12 do
            local weapon = bySlot[slot]
            if weapon and slot ~= primarySlot then
                local variant,base=D.weaponVariant(weapon[1])
                parts[#parts+1]=(base or weapon[1])..","..weapon[2]
                if variant then variants[tostring(base)]=variant end
            end
        end
        remove(entry,false)
        onApply({armour=armour,weapons=table.concat(parts,";"),equipmentVariants=next(variants) and variants})
    end)
    items[#items+1] = link("Cancel",function() remove(entry,true) end)
    entry = push(function()
        return {title="Player",header="Equipment",items=items,
            info={"LEFT / RIGHT choose a weapon, SPACE sets its ammo."}}
    end,{form=true})
end

-- dyomOpenActorActions: the action queue of an actor
function Menu.openActions(actorId,queue,editStep,placeStep,changed,onBack,selection,opts)
    local kinds = opts and opts.kinds
    stopTyping()
    Menu.show()
    local entry
    local function describeStep(step,index)
        if opts and opts.describe then
            local label,finish = opts.describe(index,step)
            return ("%s (%s)"):format(label,finish)
        end
        if step.kind ~= "group" and (step.objective or 0) > 0 then
            local plain = {}
            for k,v in pairs(step) do plain[k] = v end
            plain.objective = 0
            return ("Objective %d: %s"):format(step.objective,describeStep(plain))
        end
        if step.kind == "animation" then return ("%s (%g s)"):format(step.anim or "?",step.seconds or 0) end
        if step.kind == "jump" then return step.forward and "Jump forward" or "Jump up" end
        if step.kind == "exitVehicle" then
            return (step.seconds or 0)>0 and ("Exit vehicle after %g s"):format(step.seconds) or "Exit vehicle"
        end
        if step.kind == "group" then
            local when = (step.objective or 0) > 0 and (" at objective %d"):format(step.objective) or ""
            if (step.seconds or 0) > 0 then when = when..(" after %g s"):format(step.seconds) end
            return "Becomes "..(D.groupLabels[step.group] or tostring(step.group))..when
        end
        local points = #(D.waypoints(step.path or "") or {})
        return ("%s, %d waypoints"):format(tostring(step.speed or "walk"):gsub("^%l",string.upper),points)
    end
    local function stepPage(index)
        return function()
            local step = queue[index]
            if not step then return {title="Action Queue",header="Step",items={link("This step was removed",nil,true)}} end
            local items = {
                link("Edit Step",function() editStep(index) end),
                link(opts and opts.place or "Place Waypoints",function() placeStep(index) end,step.kind ~= (opts and opts.placeKind or "move")),
                link("Move Up",function()
                    if not queue[index-1] then return end
                    queue[index],queue[index-1] = queue[index-1],queue[index]
                    changed(); pop(); entry.index = index-1
                end,index == 1),
                link("Move Down",function()
                    if not queue[index+1] then return end
                    queue[index],queue[index+1] = queue[index+1],queue[index]
                    changed(); pop(); entry.index = index+1
                end,index == #queue),
                link("Delete Step",function()
                    table.remove(queue,index)
                    changed(); pop()
                end),
            }
            return {title="Action Queue",header=("Step %d: %s"):format(index,describeStep(step,index)),items=items}
        end
    end
    local function add(kind)
        if #queue >= D.maxActorActions then return toast("Action queue limit reached.") end
        editStep(nil,kind)
    end
    entry = push(function()
        local items = {}
        for index,step in ipairs(queue) do
            items[#items+1] = link(("Step %d: %s"):format(index,short(describeStep(step,index),opts and opts.describe and 44 or 30)),function()
                push(stepPage(index))
            end)
        end
        if #queue == 0 then items[#items+1] = link("No steps yet",nil,true) end
        items[#items+1] = separator("")
        for _,entry in ipairs(opts and opts.adds or {{"animation","Add Animation"},{"move","Add Move"},{"jump","Add Jump"},
            {"exitVehicle","Exit vehicle"},{"group","Add Group Change"}}) do
            if not kinds or kinds[entry[1]] then
                items[#items+1] = link(entry[2],function() add(entry[1]) end)
            end
        end
        items[#items+1] = link("Back",function() remove(entry,false); onBack() end)
        return {title=opts and opts.menuTitle or "Actors",header=opts and opts.title or ("Actor %d action queue"):format(actorId),items=items}
    end,{form=true,onBack=onBack})
    if selection then entry.index = selection end
end

-------------------------------------------------------------------------------
-- Pages
-------------------------------------------------------------------------------
local function mark(group) return DyomDesign and DyomDesign.mark(group) or "" end
function pages.main()
    local items = {
        link("Mission Menu",function() push(pages.mission) end),
        link("Settings"..mark("settings"),function() push(pages.settings) end),
        link("Player"..mark("player"),function() api().page("player"); push(pages.player) end),
        link("Objectives"..mark("objectives"),function() api().page("objectives"); push(pages.objectives) end),
        link("Actors"..mark("peds"),function() api().page("actors"); push(pages.actors) end),
        link("Cars"..mark("vehicles"),function() api().page("vehicles"); push(pages.cars) end),
        link("Pickups"..mark("pickups"),function() api().page("pickups"); push(pages.pickups) end),
        link("Objects & Effects"..mark("objects"),function() api().page("objects"); push(pages.objects) end),
        link("Tools",function() push(pages.tools) end),
        separator("MTA"),
    }
    return {title="Dyom",header="Main Menu",items=items,info={("Mission: %s"):format(short(mission().name,30))}}
end

function pages.mission()
    local a = api()
    return {title="Missions",header="Mission Menu",items={
        link("Play Mission",function() a.test() end),
        link("Save Mission",function() a.save() end),
        link("Load Mission",function() a.missions() end),
        link("Publish Mission",function() a.publish() end),
        link("New Mission",function()
            if confirmed("new","Press SPACE again to start a new mission. Unsaved changes are lost.") then a.newMission() end
        end),
        separator(""),
        link("Mission Files",function() a.missionFiles() end),
        link("Close Editor",function() a.closeEditor() end),
    },info={"Publish Mission exports the saved mission as a ZIP."}}
end

local function filePage(index)
    return function()
        local entry = files[index]
        if not entry then return {title="Dyom Files",header="Missing",items={link("This mission was removed",nil,true)}} end
        local a = api()
        return {title="Dyom Files",header=short(entry.name,30),items={
            link("Edit Mission",function() if a.loadMission(entry.key)~=false then Menu.reset() end end),
            link("Play Mission",function() a.playSaved(entry.key) end),
            link("Delete Mission",function()
                if confirmed("delete"..tostring(entry.key),"Press SPACE again to delete \""..short(entry.name,24).."\".") then
                    a.deleteMission(entry.key)
                    pop()
                end
            end),
        },info={("Author: %s, %s objectives"):format(tostring(entry.author or "-"),tostring(entry.count or 0))}}
    end
end

function pages.files()
    local items = {}
    for index,entry in ipairs(files) do
        items[#items+1] = link(short(entry.name,34),function() push(filePage(index),{kind="file"}) end)
    end
    if #items == 0 then items[1] = link("This slot is empty",nil,true) end
    return {title="Dyom Files",header="Dyom Files",items=items}
end

function Menu.showFiles(list)
    -- A late list response must not dismiss a newly opened draft.
    if typing or Menu.formOpen() then return end
    -- List refreshes can reorder rows while a file's action page is open.
    -- Follow its stable key and return to the list if it disappeared.
    local top = stack[#stack]
    local parent = top and top.kind == "file" and stack[#stack-1] or top
    local selected = parent and parent.kind == "files" and files[parent.index]
    files = type(list) == "table" and list or {}
    if selected then
        local index
        for i,file in ipairs(files) do
            if file.key == selected.key then index=i; break end
        end
        if index then
            parent.index=index
            if top.kind == "file" then top.build=filePage(index) end
        elseif top.kind == "file" then
            remove(top,false)
        end
    end
    cancelConfirmation()
    invalidate()
    Menu.show()
    top = stack[#stack]
    if top and (top.kind == "files" or top.kind == "file") then return end
    push(pages.files,{kind="files"})
end

local timerModes = {"off","countdown","stopwatch"}
local timerNames = {off="Off",countdown="Countdown (fails at 0)",stopwatch="Stopwatch"}
local weatherIds = {}
for id = 0,#D.weatherNames-1 do weatherIds[#weatherIds+1] = id end

function pages.settings()
    local a = api()
    local function set(key) return function(value) a.setMission({[key]=value}) end end
    local function ending(label,key)
        return textItem(label,function() return ((mission()[key] or ""):gsub("\n","~n~")) end,function(text)
            local value = D.read(D.endingText,(text:gsub("~n~","\n")))
            if not value then return false,"Use up to 3 lines and 180 characters." end
            set(key)(value)
        end,D.endingText.length+4)
    end
    local function group(name,items,info)
        return link(name.." >",function()
            push(function() return {title="Settings",header=name,items=items,info=info} end)
        end)
    end
    local items = {
        textItem("Mission Name",function() return mission().name end,function(text)
            if text:find("%c") or #text > 32 then return false,"Use up to 32 characters." end
            set("name")(text)
        end,32),
        textItem("Intro Text",function() return mission().description end,function(text)
            local value = D.read(D.description,text)
            if not value then return false,"Use plain text." end
            set("description")(value)
        end,D.description.length),
        separator(""),
        group("Timer",{
            cycleItem("Timed Mission",timerModes,function() return mission().timerMode or "off" end,set("timerMode"),
                function(value) return timerNames[value] or value end),
            numberItem("Time Limit",function() return mission().timerSeconds or 600 end,
                function(value) set("timerSeconds")(math.floor(value)) end,5,86400,30,function(value)
                    return ("%d:%02d"):format(math.floor(value/60),value%60)
                end),
            toggleItem("Show mission time on completion",function() return mission().showMissionTime end,set("showMissionTime")),
        }),
        group("Time and Weather",{
            numberItem("Time Of Day",function() return mission().hour or 12 end,function(value)
                set("hour")(math.floor(value)%24)
            end,0,23,1,function(value)
                return ("%02d:%02d"):format(value,tonumber(mission().player.minute) or 0)
            end),
            cycleItem("Weather",weatherIds,function() return mission().weather or 0 end,set("weather"),
                function(value) return D.weatherNames[value+1] or tostring(value) end),
            toggleItem("Snow Mode",function() return D.snowEnabled(mission().snowMode) end,
                function(on) a.setMission({snowMode=on and "enabled" or "default"}) end),
        }),
        group("Reward and Endings",{
            numberItem("Reward",function() return mission().reward or 0 end,
                function(value) set("reward")(math.floor(value)) end,0,1000000,100,function(value) return "$"..value end),
            ending("Mission Passed","passedText"),
            ending("Mission Failed","failedText"),
        },{"~n~ for a new line (3 max), #RRGGBB for colour."}),
        group("Combat and Riot",{
            cycleItem("Combat",D.combatModes,function() return mission().combatMode or "Enhanced" end,set("combatMode")),
            cycleItem("Melee attackers",D.meleeLimits,function() return mission().meleeLimit or 0 end,set("meleeLimit"),D.meleeLabel),
            toggleItem("Riot Mode",function() return mission().riotMode end,set("riotMode")),
        },{"Minimum / maximum wanted level: use a Set Wanted Level objective."}),
        link("Mission Audio",function() a.missionAudio() end),
        separator("Editor"),
        toggleItem("Solo session",function() return a.privateWorld() end,function(value) a.privateWorld(value) end),
        toggleItem("Waypoint Guides",function() return a.guides() end,function(value) a.guides(value) end),
    }
    return {title="Settings",header="Settings",items=items}
end

function pages.player()
    local a = api()
    local function player() return mission().player end
    local occupied = {}
    for _,extra in ipairs(D.equipmentWeapons(player().weapons or "") or {}) do
        occupied[getSlotFromWeapon(extra[1])] = true
    end
    local skins = P.skins()
    local skinIds,skinNames = {},{}
    for _,row in ipairs(skins) do skinIds[#skinIds+1] = row.model; skinNames[row.model] = row.name end
    local function setPlayer(key) return function(value) a.setMission(nil,{[key]=value}) end end
    local items = {
        link("Starting Point",function() a.setTool("start") end),
        {text=function()
            local own = DyomCoopPlayers.summary(player().coopPlayers)
            return "Co-op Players"..(own ~= "" and ": "..own or "")
        end,run=function() a.coopPlayers() end},
        cycleItem("Skin",skinIds,function() return player().skin or 0 end,function(value) a.setSkin(value) end,
            function(value) return player().customModel or ("%s (%d)"):format(skinNames[value] or "?",value) end,function()
                P.browsePlayerSkins(player(),function(item) a.setSkin(item.model,item.customModel) end)
            end),
        characterWeapon("Weapon",player(),function(base,id)
            a.setMission(nil,{weapon=base,customWeapon=id or false})
        end,0,occupied),
        numberItem("Ammo",function() return player().ammo or 100 end,function(value) setPlayer("ammo")(math.floor(value)) end,0,99999,10),
        numberItem("Health",function() return player().health or 100 end,function(value) setPlayer("health")(math.floor(value)) end,1,200,1),
        numberItem("Armour",function() return player().armour or 0 end,function(value) setPlayer("armour")(math.floor(value)) end,0,100,5),
        link("Equipment",function() a.equipment() end),
        link("Sequence",function() a.playerSequence() end),
        {text=function() return "Equipped Weapon: "..weaponLabel(D.initialEquipped(player())) end,
            left=function() a.cycleEquipped(-1) end,right=function() a.cycleEquipped(1) end,
            run=function() a.cycleEquipped(1) end},
        link("Player Options",function() a.playerOptions() end),
    }
    local start = mission().start
    return {title="Player",header="Player",items=items,
        info={start and ("Start: %.0f, %.0f, %.0f (interior %d)"):format(start.x,start.y,start.z,start.int or 0) or "No starting point yet."}}
end

-- Objectives
local function typePage(category)
    return function()
        local items = {}
        for _,row in ipairs(D.types) do
            if category.types[row[1]] then
                items[#items+1] = link(row[2],function()
                    pop(); pop()
                    api().addObjective(row[1],putAfterSelected)
                end)
            end
        end
        return {title="Objectives",header=category.name,items=items}
    end
end

function pages.addObjective()
    local items = {}
    local section
    for _,category in ipairs(api().categories) do
        if category.section~=section then
            section=category.section
            items[#items+1]=separator(section)
        end
        items[#items+1] = link(category.shortName or category.name,function() push(typePage(category)) end)
    end
    return {title="Objectives",header="Add Objective",items=items}
end

function pages.objectives()
    local a = api()
    local list = mission().objectives
    local selected = a.selected("objectives")
    local row = selected and list[selected]
    local noCutscene = (not row or row.type ~= "cutscene") and "Select a cutscene objective first."
    local items = {
        link("Add Objective",function() push(pages.addObjective) end),
        rowAction("Edit Objective","objectives",function(i) a.edit("objectives",i) end),
        rowAction("Delete Objective","objectives",function(i) a.remove("objectives",i) end),
        selectorItem("Select Objective","objectives","Objective"),
        toggleItem("Put After Selected",function() return putAfterSelected end,function(value) putAfterSelected = value end,"On","Off (at the end)"),
        separator("More"),
        {text="Move Objective (LEFT / RIGHT)",disabled=missing("objectives"),
            left=function() withRow("objectives",function(i) if i == selected then a.moveObjective(i,-1) end end) end,
            right=function() withRow("objectives",function(i) if i == selected then a.moveObjective(i,1) end end) end,
            run=function() toast("LEFT moves the objective up, RIGHT moves it down.") end},
        rowAction("Clone Objective","objectives",function(i) a.clone("objectives",i) end),
        rowAction("Assign Elements","objectives",function(i) a.assignElements(i) end),
        rowAction(row and row.type == "race" and "Record Race Course" or "Place Waypoints","objectives",function(i) a.objectiveWaypoints(i) end),
        link("Cutscene Camera",function() a.cutsceneCamera(selected) end,noCutscene),
        link("Preview Cutscene",function() a.previewCutscene(selected) end,noCutscene),
        rowAction("Teleport to Objective","objectives",function(i) a.goTo("objectives",i) end),
        rowAction("Play From Selected","objectives",function(i) a.test(i) end),
    }
    local info = {row and ("Objective %d / %d: %s"):format(selected,#list,short(a.describe(row),40))
        or ("%d objectives, none selected"):format(#list)}
    if row and row.text and row.text ~= "" then info[2] = short(DyomText and DyomText.strip(row.text) or row.text,46) end
    return {title="Objectives",header="Objectives",items=items,info=info}
end

-- Actors, cars, pick-ups, objects
local function entityInfo(group,singular)
    local a = api()
    local rows = a.rows(group)
    local index = a.selected(group)
    local row = index and rows[index]
    if not row then return {("%d placed, none selected"):format(#rows)} end
    return {("%s %d / %d: %s"):format(singular,index,#rows,short(rowName(group,index),30)),
        ("Spawn %s, hide %s"):format((row.spawn or 0) == 0 and "at start" or ("at objective "..tostring(row.spawn)),
            (row.hide or 0) == 0 and "never" or ("after objective "..row.hide))}
end

function pages.addActor()
    local actorDraft = P.actorChoice(mission())
    actorDraft.spawn = DyomEditorDefaultSpawn and DyomEditorDefaultSpawn() or 0
    local fields = {}
    for _,field in ipairs(D.peds) do fields[field.key] = field end
    local function setValue(field,value) actorDraft[field.key] = value end
    local catalogue = {title="Actor skins",kind="ped",rows=P.skins}
    local items = {}
    for _,key in ipairs({"model","weapon","ammo","group","health"}) do
        items[#items+1] = fieldItem(fields[key],actorDraft,setValue,catalogue)
    end
    items[#items+1] = separator("")
    items[#items+1] = link("Place Actor",function()
        local draft = {}
        for key,value in pairs(actorDraft) do draft[key] = value end
        pop()
        api().placeActor(draft)
    end)
    return {title="Actors",header="Add Actor",items=items,info={"SPACE on Skin opens the skin catalogue.","More options: Edit Actor after placing."}}
end

function pages.actors()
    local a = api()
    local index = a.selected("peds")
    return {title="Actors",header="Actors",items={
        link("Add Actor",function() push(pages.addActor) end),
        stageItem("Spawn Actor","peds","spawn"),
        stageItem("Hide Actor","peds","hide"),
        rowAction("Edit Actor","peds",function(i) a.edit("peds",i) end),
        rowAction("Delete Actor","peds",function(i) a.remove("peds",i) end),
        separator("More"),
        selectorItem("Select Actor","peds","Actor"),
        link("Edit Several Actors",function() editSeveral("peds","actors") end,#a.rows("peds") < 2 and "Place at least two actors first."),
        rowAction("Move Actor","peds",function(i) a.move("peds",i) end),
        rowAction("Clone Actor","peds",function(i) a.clone("peds",i) end),
        rowAction("Action Queue","peds",function(i) a.actionQueue(i) end),
        rowAction("Patrol Waypoints","peds",function(i) a.actorPatrol(i) end),
        rowAction("Glue Position","peds",function(i) a.actorGlue(i) end),
        rowAction("Go To Actor","peds",function(i) a.goTo("peds",i) end),
    },info=entityInfo("peds","Actor"),marker={"peds",index}}
end

function pages.addCar()
    local carDraft = P.vehicleChoice(mission())
    local vehicles = P.vehicles()
    local ids,names = {},{}
    for _,row in ipairs(vehicles) do ids[#ids+1] = row.model; names[row.model] = row.name end
    return {title="Cars",header="Add Car",items={
        cycleItem("Model",ids,function() return carDraft.model end,function(value) carDraft.model,carDraft.customModel = value,nil end,
            function(value) return ("%s (%d)"):format(carDraft.customModel or names[value] or "?",value) end,function()
                P.browseNewVehicle(mission(),function(item,draft,palette)
                    pop()
                    api().placeVehicle(draft or {model=item.model,customModel=item.customModel},palette)
                end)
            end),
        separator(""),
        link("Place Car",function()
            pop()
            api().placeVehicle({model=carDraft.model,customModel=carDraft.customModel})
        end),
    },info={"SPACE on Model opens the vehicle catalogue and workshop."}}
end

function pages.cars()
    local a = api()
    local index = a.selected("vehicles")
    return {title="Cars",header="Cars",items={
        link("Add Car",function() push(pages.addCar) end),
        stageItem("Spawn Car","vehicles","spawn"),
        stageItem("Hide Car","vehicles","hide"),
        rowAction("Edit Car","vehicles",function(i) a.edit("vehicles",i) end),
        rowAction("Delete Car","vehicles",function(i) a.remove("vehicles",i) end),
        separator("More"),
        selectorItem("Select Car","vehicles","Car"),
        link("Edit Several Cars",function() editSeveral("vehicles","cars") end,#api().rows("vehicles") < 2 and "Place at least two cars first."),
        rowAction("Move Car","vehicles",function(i) a.move("vehicles",i) end),
        rowAction("Drive to Position","vehicles",function(i) a.drivePosition(i) end),
        rowAction("Car Sequence","vehicles",function(i) a.carSequence(i) end),
        rowAction("Clone Car","vehicles",function(i) a.clone("vehicles",i) end),
        rowAction("Go To Car","vehicles",function(i) a.goTo("vehicles",i) end),
    },info=entityInfo("vehicles","Car"),marker={"vehicles",index}}
end

local pickupDraft = {choice=2,ammo=500,spawn=0}
function pages.addPickup()
    pickupDraft.spawn = DyomEditorDefaultSpawn and DyomEditorDefaultSpawn() or 0   -- the objective placed last
    local choices = api().pickupChoices()
    local indices = {}
    for i in ipairs(choices) do indices[i] = i end
    local function choice() return choices[pickupDraft.choice] or choices[1] end
    return {title="Pickups",header="Add Pickup",items={
        cycleItem("Type",indices,function() return pickupDraft.choice end,function(value) pickupDraft.choice = value end,
            function(value) return choices[value] and choices[value].name or "?" end,function()
                push(function()
                    local items = {}
                    for i,entry in ipairs(choices) do
                        items[#items+1] = link(entry.name,function() pickupDraft.choice = i; pop() end)
                    end
                    return {title="Pickups",header="Pickup type",items=items,initial=pickupDraft.choice}
                end)
            end),
        numberItem("Ammo",function() return pickupDraft.ammo end,function(value) pickupDraft.ammo = math.floor(value) end,1,9999,10),
        numberItem("Spawn At Objective",function() return pickupDraft.spawn end,function(value) pickupDraft.spawn = math.floor(value) end,
            0,100,1,function(value) return value == 0 and "start" or tostring(value) end),
        separator(""),
        link("Place Pickup",function()
            local entry = choice()
            if not entry then return end
            pop()
            api().placePickup(entry,pickupDraft.ammo,pickupDraft.spawn)
        end),
    },info={"Ammo is used by weapon pickups."}}
end

function pages.pickups()
    local a = api()
    local index = a.selected("pickups")
    return {title="Pickups",header="Pickups",items={
        link("Add Pickup",function() push(pages.addPickup) end),
        stageItem("Spawn Pickup","pickups","spawn"),
        stageItem("Hide Pickup","pickups","hide"),
        rowAction("Edit Pickup","pickups",function(i) a.edit("pickups",i) end),
        rowAction("Delete Pickup","pickups",function(i) a.remove("pickups",i) end),
        separator("More"),
        selectorItem("Select Pickup","pickups","Pickup"),
        rowAction("Move Pickup","pickups",function(i) a.move("pickups",i) end),
        rowAction("Clone Pickup","pickups",function(i) a.clone("pickups",i) end),
        rowAction("Go To Pickup","pickups",function(i) a.goTo("pickups",i) end),
    },info=entityInfo("pickups","Pickup"),marker={"pickups",index}}
end

local objectDraft = {category=1,item=1,spawn=0,hide=0,breakable=false}   -- custom = a typed model ID instead
function pages.addObject()
    objectDraft.spawn = DyomEditorDefaultSpawn and DyomEditorDefaultSpawn() or 0   -- the objective placed last
    local E = DyomObjectsEditor
    local categories = DyomObjects.CATEGORIES
    local rows = E.catalogue(objectDraft.category)
    if not rows[objectDraft.item] then objectDraft.item = 1 end
    local indices = {}
    for i in ipairs(rows) do indices[i] = i end
    local categoryIds = {}
    for i in ipairs(categories) do categoryIds[i] = i end
    local function item() return rows[objectDraft.item] end
    return {title="Objects/Effects",header="Add Object",items={
        cycleItem("Category",categoryIds,function() return objectDraft.category end,function(value)
            objectDraft.custom = nil
            objectDraft.category,objectDraft.item = value,1
            local first = E.catalogue(value)[1]
            objectDraft.breakable = first and first.breakable == true or false
        end,function(value) return categories[value] end),
        cycleItem("Object",indices,function() return objectDraft.item end,function(value)
            objectDraft.custom = nil
            objectDraft.item = value
            objectDraft.breakable = rows[value] and rows[value].breakable == true or false
        end,function(value)
            if objectDraft.custom then return "by ID" end
            local row = rows[value]
            return row and short(("%s [%d]"):format(row.name,row.model),28) or "none"
        end,function()
            P.browse("Object catalogue","object",rows,item() and item().model,function(chosen)
                objectDraft.custom = nil
                for i,row in ipairs(rows) do
                    if row.model == chosen.model then objectDraft.item = i; objectDraft.breakable = row.breakable == true end
                end
            end)
        end),
        numberItem("Object By ID",function() return objectDraft.custom or item() and item().model or 1225 end,function(value)
            objectDraft.custom,objectDraft.breakable = math.floor(value),E.modelBreaks(math.floor(value))
        end,321,19999,1,function(value)
            if not objectDraft.custom then return "off" end
            local name = E.modelName(value)
            return short(name and ("%d (%s)"):format(value,name) or tostring(value),28)
        end),
        numberItem("Spawn At Objective",function() return objectDraft.spawn end,function(value) objectDraft.spawn = math.floor(value) end,
            0,100,1,function(value) return value == 0 and "start" or tostring(value) end),
        numberItem("Hide After Objective",function() return objectDraft.hide end,function(value) objectDraft.hide = math.floor(value) end,
            0,100,1,function(value) return value == 0 and "never" or tostring(value) end),
        toggleItem("Breakable",function() return objectDraft.breakable end,function(value) objectDraft.breakable = value end),
        separator(""),
        link("Place Object",function()
            local id = objectDraft.custom
            if id then
                if not E.modelExists(id) then return toast(("No object has the ID %d."):format(id)) end
                pop()
                return E.placeNew("object",id,objectDraft.spawn,objectDraft.hide,objectDraft.breakable,E.modelName(id))
            end
            local row = item()
            if not row then return toast("Choose an object first.") end
            pop()
            local name = row.cat == DyomObjects.CATEGORY_ORIGINAL and (row.name:gsub("^%d+%.%s*","")) or nil
            E.placeNew("object",row.model,objectDraft.spawn,objectDraft.hide,objectDraft.breakable,name)
        end),
    },info={"Object By ID: SPACE, then type any GTA object ID (321-19999).",
        "Arrows move, Q / E rotate, SPACE places, F goes back."}}
end

function pages.objects()
    local a = api()
    local E = DyomObjectsEditor
    local index = a.selected("objects")
    return {title="Objects/Effects",header="Objects & Effects",items={
        link("Add Object",function() push(pages.addObject) end),
        stageItem("Spawn Object","objects","spawn"),
        stageItem("Hide Object","objects","hide"),
        rowAction("Edit Object","objects",function(i) a.edit("objects",i) end),
        rowAction("Destroy Object","objects",function(i) a.remove("objects",i) end),
        separator("More"),
        selectorItem("Select Object","objects","Object"),
        rowAction("Move / Rotate Object","objects",function(i) E.move(i) end),
        rowAction("Clone Object","objects",function(i) a.clone("objects",i) end),
        link("Add Effect",function() E.placeNew("effect",nil,objectDraft.spawn,objectDraft.hide) end),
        link("Add Sound",function() E.placeNew("sound",nil,objectDraft.spawn,objectDraft.hide) end),
        link("Add Security Camera",function() E.placeNew("camera",nil,objectDraft.spawn,objectDraft.hide) end),
        rowAction("Go To Object","objects",function(i) a.goTo("objects",i) end),
    },info=entityInfo("objects","Object")}
end

-- Tools
local function interiorPage(group)
    return function()
        local items = {}
        for _,entry in ipairs(group.items) do
            items[#items+1] = link(entry.label,function()
                if dyomJumpToInterior(entry.value) then pop(); pop() end
            end)
        end
        return {title="Interiors",header=group.name,items=items}
    end
end

function pages.interiors()
    local items = {}
    for _,group in ipairs(dyomInteriorGroups()) do
        items[#items+1] = link(group.name,function() push(interiorPage(group)) end)
    end
    return {title="Interiors",header="Browse Interiors",items=items}
end

function pages.tools()
    local a = api()
    local selected = a.selected("objectives")
    local items = {
        rowAction("Teleport to Objective","objectives",function(i) a.goTo("objectives",i) end),
    }
    items[#items+1] = link("Developer Tools",function() DyomTools.toggle() end)
    items[#items+1] = link("Browse Interiors",function() push(pages.interiors) end)
    items[#items+1] = rowAction("Play From Selected","objectives",function(i) a.test(i) end)
    items[#items+1] = separator("More")
    items[#items+1] = link("Undo",function() a.undo() end)
    items[#items+1] = link("Redo",function() a.redo() end)
    return {title="Tools",header="Tools",items=items,
        info={selected and ("Selected objective: %d"):format(selected) or "No objective selected."}}
end

stack[1] = {build=pages.main,index=1,offset=0}
sections[pages.objectives],sections[pages.actors],sections[pages.cars] = "objectives","peds","vehicles"
sections[pages.pickups],sections[pages.objects] = "pickups","objects"
sections[pages.player],sections[pages.settings] = "mission","mission"

function Menu.openPage(id)
    Menu.reset()
    if pages[id] then push(pages[id]) end
end

-------------------------------------------------------------------------------
-- Page building and input
-------------------------------------------------------------------------------
local function selectable(item) return item and not item.separator end

local function currentPage()
    local entry = stack[#stack]
    -- the other designer is on this page: it opens when they leave it
    local taken = DyomDesign and DyomDesign.blockedText()
    if taken then
        entry.page = nil
        return {title="Design together",header="Please wait",items={link("Back",pop)},
            info={taken,"You can work on anything else. This page opens when they are done."}},{index=1,offset=0}
    end
    if entry.page and getTickCount() < entry.pageUntil then return entry.page,entry end
    local ok,page = pcall(entry.build)
    if not ok or type(page) ~= "table" then
        outputDebugString("Classic DYOM menu: "..tostring(page),1)
        while #stack > 1 do table.remove(stack) end
        entry = stack[1]
        ok,page = pcall(entry.build)
        if not ok then return end
    end
    if page.initial and not entry.placed then entry.index = page.initial end
    entry.placed = true
    entry.page,entry.pageUntil = page,getTickCount()+250
    local items = page.items
    if not selectable(items[entry.index]) then
        for i = 1,#items do
            if selectable(items[i]) then entry.index = i; break end
        end
    end
    return page,entry
end

local function moveCursor(delta)
    local page,entry = currentPage()
    if not page then return end
    local items = page.items
    local count = #items
    if count == 0 then return end
    local index = entry.index
    local steps = math.abs(delta)
    local direction = delta < 0 and -1 or 1
    for _ = 1,steps do
        local nextIndex = index
        repeat
            nextIndex = nextIndex+direction
            if steps == 1 then nextIndex = (nextIndex-1)%count+1 end
        until nextIndex < 1 or nextIndex > count or selectable(items[nextIndex]) or nextIndex == index
        if nextIndex >= 1 and nextIndex <= count and selectable(items[nextIndex]) then index = nextIndex end
    end
    if index ~= entry.index then cancelConfirmation() end
    entry.index = index
end

local function activate(index)
    local page,entry = currentPage()
    if not page then return end
    local item = page.items[index or entry.index]
    if not selectable(item) then return end
    if index and index ~= entry.index then cancelConfirmation() end
    entry.index = index or entry.index
    if item.disabled then return toast(type(item.disabled) == "string" and item.disabled or "Not available right now.") end
    if item.run then dyomEditorClick(); item.run() end
    invalidate()
end

local function adjust(direction)
    local page,entry = currentPage()
    if not page then return end
    local item = page.items[entry.index]
    if not selectable(item) or item.disabled then return end
    local fn = direction < 0 and item.left or item.right
    if fn then dyomEditorClick(); fn() end
    invalidate()
end

addEventHandler("onClientKey",root,function(key,down)
    -- (the help window lies over the menu and has the keyboard and the mouse)
    if not Menu.isOpen() or isMTAWindowActive() or helpOpen() then pendingEnter=nil; return end
    if key=="enter" or key=="num_enter" then
        -- Keep the menu and its input mode active until the key is released.
        cancelEvent()
        local context=typing or stack[#stack]
        if down then
            pendingEnter={key=key,context=context}
        elseif pendingEnter and pendingEnter.key==key then
            local pending=pendingEnter
            pendingEnter=nil
            if pending.context==context then
                dyomEditorClick()
                if typing then finishTyping() else back() end
            end
        end
        return
    end
    if typing then
        if key:find("^mouse") or key:find("^f%d+$") then return end
        cancelEvent()
        if not down then return end
        if key == "backspace" then
            typing.text = typing.text:gsub("[%z\1-\127\194-\244][\128-\191]*$","")
            typing.fresh = false
        elseif key == "delete" then typing.text = ""; typing.fresh = false
        elseif key == "tab" then stopTyping() end
        return
    end
    if key == "mouse1" or key == "mouse2" then
        if not isCursorShowing() then return end
        if not hovered then
            if key == "mouse2" and down and hoverArea then dyomEditorClick(); back(); cancelEvent() end
            return
        end
        cancelEvent()
        if not down then return end
        if key == "mouse2" then dyomEditorClick(); return back() end
        if hovered.arrow then
            local page,entry = currentPage()
            if page then entry.index = hovered.index end
            return adjust(hovered.arrow)
        end
        return activate(hovered.index)
    end
    if (key == "mouse_wheel_up" or key == "mouse_wheel_down") then
        if not hoverArea then return end
        cancelEvent()
        if down then
            local page,now=stack[#stack],getTickCount()
            if page.wheelKey==key and (now-page.wheelTick)%4294967296 < 60 then return end
            page.wheelKey,page.wheelTick=key,now
            moveCursor(key == "mouse_wheel_up" and -1 or 1)
        end
        return
    end
    local handled = true
    if key == "arrow_u" then if down then moveCursor(-1) end
    elseif key == "arrow_d" then if down then moveCursor(1) end
    elseif key == "pgup" then if down then moveCursor(-8) end
    elseif key == "pgdn" then if down then moveCursor(8) end
    elseif key == "home" then if down then moveCursor(-1000) end
    elseif key == "end" then if down then moveCursor(1000) end
    elseif key == "arrow_l" then if down then adjust(-1) end
    elseif key == "arrow_r" then if down then adjust(1) end
    elseif key == "space" then if down then activate() end
    elseif key == "f" or key == "backspace" then if down then dyomEditorClick(); back() end
    else handled = false end
    if handled then cancelEvent() end
end,true,"high+1")

addEventHandler("onClientCharacter",root,function(character)
    if not typing or not Menu.isOpen() then return end
    local byte = character:byte()
    if not byte or byte < 32 or byte == 127 then return end
    if typing.numeric and character=="," then character="." end
    if typing.numeric and not character:match("^[%d%.%-]$") then return end
    if typing.fresh then typing.text = ""; typing.fresh = false end
    if (utf8.len(typing.text) or 0) < typing.max then typing.text = typing.text..character end
end)

-------------------------------------------------------------------------------
-- Drawing
-------------------------------------------------------------------------------
local boxColor = tocolor(0,0,0,165)
local hintColor = tocolor(236,236,236)
local itemColor = tocolor(96,118,170)
local selectedColor = tocolor(196,216,255)
local disabledColor = tocolor(78,84,100)
local headerColor = tocolor(240,240,240)
local sectionColor = tocolor(150,150,150)
local noticeColor = tocolor(255,214,120)
local font = "default-bold"

local function outlined(text,x1,y1,x2,y2,color,scale,face,alignX,alignY)
    local shadow = tocolor(0,0,0,230)
    for _,offset in ipairs({{-1,0},{1,0},{0,-1},{0,1}}) do
        dxDrawText(text,x1+offset[1],y1+offset[2],x2+offset[1],y2+offset[2],shadow,scale,face,alignX,alignY,true,false,true)
    end
    dxDrawText(text,x1,y1,x2,y2,color,scale,face,alignX,alignY,true,false,true)
end

local function fit(text,face,scale,width)
    local actual = dxGetTextWidth(text,scale,face)
    if actual > width then scale = scale*width/actual end
    return scale
end

local function syncCursor()
    local a = api()
    if not a or not L.classic or not a.active() or a.testing() then
        cursorForced = false
        return
    end
    if windowOpen() then
        if not isCursorShowing() then showCursor(true); cursorForced = true end
    elseif Menu.isOpen() then
        if isCursorShowing() ~= mouse then showCursor(mouse) end
        cursorForced = false
    elseif cursorForced then
        cursorForced = false
        if isCursorShowing() then showCursor(false) end
    end
end

-- the animation under the cursor, or none
local function showClip(item)
    if not DyomClassicAnimation then return end
    if item and item.clip and not item.disabled then DyomClassicAnimation.play(item.source,item.clip())
    else DyomClassicAnimation.stop() end
end

local function drawMarker(page)
    local marker = page.marker
    if not marker or not marker[2] then return end
    local element = api().previewElement(marker[1],marker[2])
    if not element then return end
    local x,y,z = getElementPosition(element)
    local sx,sy = getScreenFromWorldPosition(x,y,z+1.3+0.15*math.sin(getTickCount()/180))
    if not sx then return end
    local size = math.max(9,sh/90)
    local color = tocolor(255,214,80,230)
    dxDrawPrimitive("trianglelist",false,{sx-size,sy-size*1.4,color},{sx+size,sy-size*1.4,color},{sx,sy,color})
end

addEventHandler("onClientRender",root,function()
    syncCursor()
    hovered,hoverArea = nil,nil
    if not Menu.isOpen() then
        lastMouseX,lastMouseY=nil,nil
        cancelConfirmation()
        if typing then stopTyping() end
        return showClip()
    end
    local page,entry = currentPage()
    if not page then return showClip() end
    drawMarker(page)

    local u = math.max(0.72,sh/1080)
    local pad = math.floor(10*u)
    local x = math.floor(sw*0.035)
    local rowHeight = math.floor(24*u)
    local itemScale = 1.12*u
    local panelWidth = math.floor(math.max(380*u,sw*(page.wide and 0.3 or 0.25)))

    local items,index = page.items,entry.index
    local header = page.header
    local helpLines
    if typing then
        header = typing.label
        items = {{text=typing.text..(getTickCount()%900 < 450 and "_" or " ")}}
        index = 1
        helpLines = {"Type the new value.","ENTER Accept","BACKSPACE Delete  TAB Cancel"}
    else
        helpLines = {"Use UP and DOWN to select.","SPACE Select",
            "F "..(#stack > 1 and "Back" or "Exit")}
        local current = items[index]
        if current and (current.left or current.right) and not current.disabled then
            helpLines[#helpLines+1] = "LEFT / RIGHT Change (CTRL x10)"
        end
    end

    -- help box (top left)
    local helpWidth = math.floor(300*u)
    local lineHeight = math.floor(21*u)
    local helpY = math.floor(sh*0.045)
    local helpHeight = #helpLines*lineHeight+pad*2
    dxDrawRectangle(x,helpY,helpWidth,helpHeight,boxColor,true)
    for i,line in ipairs(helpLines) do
        outlined(line,x+pad,helpY+pad+(i-1)*lineHeight,x+helpWidth-pad,helpY+pad+i*lineHeight,hintColor,
            fit(line,font,1.05*u,helpWidth-pad*2),font,"left","center")
    end

    -- gothic title and the box
    local titleY = math.max(helpY+helpHeight+pad,math.floor(sh*0.3))
    local titleHeight = math.floor(52*u)
    local title = page.title or "Dyom"
    outlined(title,x,titleY,x+panelWidth,titleY+titleHeight,tocolor(245,245,245),fit(title,"diploma",1.45*u,panelWidth),
        "diploma","left","bottom")
    local panelY = titleY+titleHeight-math.floor(8*u)
    local maxRows = math.max(5,math.floor((sh*0.9-panelY-pad*2)/rowHeight)-1)
    local visible = math.min(#items,maxRows)
    if index <= entry.offset then entry.offset = index-1 end
    if index > entry.offset+visible then entry.offset = index-visible end
    entry.offset = clamp(entry.offset,0,math.max(0,#items-visible))
    local offset = typing and 0 or entry.offset
    local panelHeight = (visible+1)*rowHeight+pad*2
    dxDrawRectangle(x,panelY,panelWidth,panelHeight,boxColor,true)
    local textWidth = panelWidth-pad*2-math.floor(40*u)
    local y = panelY+pad
    outlined(header,x+pad,y,x+panelWidth-pad,y+rowHeight,headerColor,fit(header,font,itemScale,textWidth),font,"center","center")

    local mx,my
    if isCursorShowing() and not typing then
        local cx,cy = getCursorPosition()
        if helpOpen() then cx,cy = nil,nil end
        if cx then mx,my = cx*sw,cy*sh end
        hoverArea = mx and mx >= x and mx < x+panelWidth and my >= panelY and my < panelY+panelHeight
    end
    -- A stationary pointer must not reset wheel/keyboard navigation on
    -- every frame. Clicking still targets the row under the pointer.
    local moved = mx ~= lastMouseX or my ~= lastMouseY
    lastMouseX,lastMouseY=mx,my
    if hoverArea then
        local row=math.floor((my-y)/rowHeight)
        local itemIndex=offset+row
        local item=items[itemIndex]
        if row>=1 and row<=visible and selectable(item) then
            hovered={index=itemIndex}
            if dyomHover then dyomHover("classic:"..tostring(page.title)..":"..itemIndex) end
            if moved and entry.index~=itemIndex then
                cancelConfirmation()
                entry.index,index=itemIndex,itemIndex
            end
            if not item.disabled and (item.left or item.right) and itemIndex==index then
                if mx < x+pad+math.floor(26*u) then hovered.arrow = -1
                elseif mx > x+panelWidth-pad-math.floor(26*u) then hovered.arrow = 1 end
            end
        end
    end
    showClip(items[index])
    for row = 1,visible do
        local itemIndex = offset+row
        local item = items[itemIndex]
        local rowY = y+row*rowHeight
        local text = type(item.text) == "function" and item.text() or tostring(item.text)
        local adjustable = (item.left or item.right) and not item.disabled
        local color
        if item.separator then color = item.plain and hintColor or sectionColor
        elseif item.disabled then color = disabledColor
        elseif itemIndex == index then color = selectedColor
        else color = itemColor end
        local scale = fit(text,font,item.separator and not item.plain and itemScale*0.82 or itemScale,textWidth)
        outlined(text,x+pad,rowY,x+panelWidth-pad,rowY+rowHeight,color,scale,font,"center","center")
        if itemIndex == index and adjustable and (mx or getKeyState("arrow_l") or getKeyState("arrow_r")) then
            outlined("<",x+pad,rowY,x+pad+math.floor(26*u),rowY+rowHeight,selectedColor,itemScale,font,"center","center")
            outlined(">",x+panelWidth-pad-math.floor(26*u),rowY,x+panelWidth-pad,rowY+rowHeight,selectedColor,itemScale,font,"center","center")
        end
    end
    if offset > 0 then
        outlined("...",x,panelY,x+panelWidth-pad,panelY+pad+rowHeight,itemColor,0.9*u,font,"right","center")
    end
    if offset+visible < #items then
        outlined("...",x,panelY+panelHeight-rowHeight,x+panelWidth-pad,panelY+panelHeight,itemColor,0.9*u,font,"right","center")
    end

    -- info lines and messages under the box
    local infoY = panelY+panelHeight+math.floor(6*u)
    local lines = {}
    for _,line in ipairs(page.info or {}) do if line then lines[#lines+1] = {line,hintColor} end end
    if notice and getTickCount() < noticeUntil then lines[#lines+1] = {notice,noticeColor} end
    if mouse then lines[#lines+1] = {"Mouse: click selects, right click goes back. 1 turns the mouse off.",sectionColor} end
    for i,line in ipairs(lines) do
        outlined(line[1],x,infoY+(i-1)*lineHeight,x+panelWidth*1.6,infoY+i*lineHeight,line[2],
            fit(line[1],font,0.95*u,panelWidth*1.6),font,"left","center")
    end
end)

addEventHandler("onClientResourceStop",resourceRoot,stopTyping)
