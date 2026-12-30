-- The player panel edits the current mission directly, including after undo/load.
function dyomBuildPlayerPanel(ui)
    local L,V,D = DyomLayout,DyomPlayerPreview,DyomOptions
    local page = L.player
    local panel = {tab="General"}
    local groups = {General={},Appearance={},Skills={}}
    local tabs,exclusive,fields,inputs,modes = {},{},{},{},{}
    for _,field in ipairs(D.player) do fields[field.key]=field end
    local active,loading
    local function add(control,cj)
        table.insert(groups[active],control)
        if cj then exclusive[#exclusive+1]=control end
        return control
    end
    local function label(text,x,y,w,cj)
        return add(ui.label(page,text,x,y,w),cj)
    end
    local function heading(text,y,cj)
        local e=label(text,11,y,369,cj)
        guiSetFont(e,"default-bold")
        guiLabelSetColor(e,143,178,255)
    end
    local function combo(x,y,w,h,cj)
        return add(ui.combo(x,y,w,h,"",false,page),cj)
    end
    local function button(text,x,y,w,fn,cj)
        return add(ui.button(page,text,x,y,w,fn),cj)
    end
    local function changed()
        ui.preview()
        ui.record()
    end
    local function value(key)
        local p=ui.player()
        return D.skillPresets[p[key.."Preset"]] or p[key] or fields[key].default
    end
    local function write(input,v)
        loading=true
        guiSetText(input,tostring(v))
        loading=false
    end
    local function numeric(key,x,y,w,default,min,max,cj)
        local input=add(ui.edit(page,default,x,y,w),cj)
        inputs[key]=input
        local function set(v)
            if loading or not guiGetEnabled(input) then return end
            ui.player()[key]=math.max(min,math.min(max,math.floor(v)))
            ui.preview()
        end
        addEventHandler("onClientGUIChanged",input,function()
            local v=tonumber(guiGetText(input))
            if v then set(v) end
        end,false)
        local function finish()
            if loading or not guiGetEnabled(input) then return end
            write(input,ui.player()[key] or default)
            ui.record()
        end
        addEventHandler("onClientGUIBlur",input,finish,false)
        addEventHandler("onClientGUIAccepted",input,finish,false)
        if max==1000 then
            L.registerPlayerSlider(input,y,function(v)
                if guiGetText(input)==tostring(v) then return end
                write(input,v)
                set(v)
            end,finish)
        end
        return input
    end
    local function stat(key,y,cj)
        local f=fields[key]
        return numeric(key,310,y,70,f.default,f.min,f.max,cj)
    end

    active="General"
    local gap=18
    local fieldOffset=23 -- 20 for the label and 3 above the input, as on the Mission page
    local startY=40+26+gap
    local healthY=startY+26+gap
    local equipmentY=healthY+fieldOffset+24+gap
    local weaponY=equipmentY+20+gap
    button("Starting point",10,startY,181,ui.start)
    -- places and skins of their own for players 2 to 4
    button("Co-op players",199,startY,181,ui.coop)
    add(L.createFieldLabel(page,"Health (1 - 200)",11,healthY,180))
    numeric("health",10,healthY+fieldOffset,181,100,1,200)
    add(L.createFieldLabel(page,"Armour",200,healthY,180))
    panel.armour=combo(199,healthY+fieldOffset,181,164)
    heading("Equipment",equipmentY)
    add(L.createFieldLabel(page,"Main weapon",11,weaponY,239))
    panel.weapon=add(ui.weapon(10,weaponY+fieldOffset,245))
    add(L.createFieldLabel(page,"Ammo",265,weaponY,115))
    panel.ammo=add(ui.edit(page,100,264,weaponY+fieldOffset,116))
    button("Select equipment",10,weaponY+fieldOffset+24+gap,370,ui.equipment)
    -- animations, walks and jumps the player does, each at an objective chosen for it
    button("Sequence (plays at chosen objectives)",10,weaponY+fieldOffset+24+gap+24+gap,370,ui.sequence)
    local x,y,w=L.playerPreviewButtonPosition()
    panel.equipped=button("Equipped: Unarmed",x,y,w,ui.cycle)

    active="Appearance"
    local skin=label("",11,86,180)
    guiSetFont(skin,"default-bold")
    button("Select skin",199,80,181,ui.skin)
    label("Walking style",11,121,118)
    local walk=combo(128,117,252,174)
    local walks,rows={},{}
    for id=0,138 do
        if D.walks[id] then
            local name=D.walkNames[id]:lower():gsub("_"," "):gsub("^%l",string.upper)
            local index=guiComboBoxAddItem(walk,name)
            rows[id],walks[index]=index,id
        end
    end
    addEventHandler("onClientGUIComboBoxAccepted",walk,function()
        ui.player().walk=walks[guiComboBoxGetSelected(walk)] or 0
        changed()
        V.walk(ui.player().walk)
    end,false)
    heading("Body",163,true)
    label("Fat",11,189,180,true)
    stat("fat",207,true)
    label("Muscle",11,236,180,true)
    stat("muscle",254,true)
    heading("Clothing",295,true)
    local category=combo(10,321,135,144,true)
    local item=combo(154,321,226,144,true)
    local read,load,choose,applyItem
    read,load,choose,applyItem=dyomBindClothingMenus(category,item,"",function()
        if loading or (ui.player().skin or 0)~=0 then return end
        ui.player().clothes=read()
        changed()
    end)
    addEventHandler("onClientGUIComboBoxAccepted",category,function()
        V.focus(guiComboBoxGetSelected(category))
    end,false)
    local function pick(slot)
        if panel.tab~="Appearance" or (ui.player().skin or 0)~=0 then return end
        choose(slot)
        V.focus(slot)
        guiBringToFront(item)
        if guiComboBoxSetOpen then guiComboBoxSetOpen(item,true) end
    end
    local function step(direction)
        local count=guiComboBoxGetItemCount(item)
        if count<=1 then return end
        guiComboBoxSetSelected(item,(guiComboBoxGetSelected(item)+direction)%count)
        applyItem()
    end
    button("<  Previous",10,353,181,function() step(-1) end,true)
    button("Next  >",199,353,181,function() step(1) end,true)
    local tip=label("",11,389,369)
    button("Reset appearance",10,416,370,function()
        local p=ui.player()
        p.fat,p.muscle,p.clothes,p.walk=0,0,D.defaultCJ,0
        V.resetAppearance()
        panel.load()
        ui.refresh() -- rebuild the starting-point ped as well
    end,true)
    button("Full body",417,409,178,V.fullBody)
    button("Reset view",602,409,178,V.resetView)
    local hint=label("Drag to rotate  /  Scroll to zoom  /  Right-click for full body",407,440,370)
    guiLabelSetHorizontalAlign(hint,"center")

    active="Skills"
    heading("Stamina",93)
    stat("stamina",122)
    local function skill(key,title,y)
        heading(title,y)
        label("Skill mode",11,y+34,114)
        local mode=combo(128,y+30,252,118)
        local presets=fields[key.."Preset"].values
        for _,id in ipairs(presets) do
            local amount=D.skillPresets[id]
            local name=id:gsub("^%l",string.upper)
            guiComboBoxAddItem(mode,amount and (name.." ("..amount..")") or name)
        end
        local input=stat(key,y+69)
        modes[key]=function()
            local current=ui.player()[key.."Preset"] or "manual"
            for i,id in ipairs(presets) do
                if current==id then guiComboBoxSetSelected(mode,i-1) end
            end
            guiSetEnabled(input,current=="manual")
            write(input,value(key))
        end
        addEventHandler("onClientGUIComboBoxAccepted",mode,function()
            ui.player()[key.."Preset"]=presets[guiComboBoxGetSelected(mode)+1]
            modes[key]()
            changed()
        end,false)
    end
    skill("drive","Driving",174)
    skill("shoot","Weapon proficiency",291)
    button("Reset skills",10,416,370,function()
        local p=ui.player()
        for _,key in ipairs({"drive","shoot","stamina","drivePreset","shootPreset"}) do
            p[key]=fields[key].default
        end
        panel.load()
        changed()
    end)

    function panel.load()
        local p=ui.player()
        local id=p.skin or 0
        guiSetText(skin,p.customModel or ("Skin %d  /  %s"):format(id,id==0 and "CJ" or DyomSkinNames[id] or ""))
        for _,e in ipairs(exclusive) do
            guiSetEnabled(e,id==0)
            if getElementType(e)~="gui-edit" and getElementType(e)~="gui-button" then
                guiSetAlpha(e,id==0 and 1 or 0.38)
            end
        end
        guiSetText(tip,id==0 and "Click CJ to choose clothing, or select a category." or "Body and clothing require CJ (skin 0).")
        guiComboBoxSetSelected(walk,rows[p.walk or 0] or 0)
        load(p.clothes or "")
        write(inputs.health,p.health or 100)
        for _,key in ipairs({"fat","muscle","stamina"}) do write(inputs[key],value(key)) end
        for _,update in pairs(modes) do update() end
    end

    function panel.summary(row)
        if panel.tab~="Skills" then return false end
        local p=ui.player()
        row("Stamina",value("stamina"))
        row("Driving skill",value("drive"))
        row("Driving mode",p.drivePreset or "manual")
        row("Weapon skill",value("shoot"))
        row("Weapon mode",p.shootPreset or "manual")
        return true
    end
    local function selectTab(name)
        panel.tab=name
        for key,controls in pairs(groups) do
            for _,e in ipairs(controls) do guiSetVisible(e,key==name) end
            L.setButtonActive(tabs[key],key==name)
        end
        L.dressing=name=="Appearance"
        V.dress(L.dressing,pick)
        ui.switch()
    end
    for i,name in ipairs({"General","Appearance","Skills"}) do
        tabs[name]=ui.button(page,name,10+(i-1)*126,40,118,function() selectTab(name) end)
    end
    panel.load()
    selectTab("General")
    return panel
end
