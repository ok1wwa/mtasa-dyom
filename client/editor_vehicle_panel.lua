-- Vehicle properties remain a draft until Apply changes.
DyomVehiclePanel = {}
local D = DyomOptions
-- A replacement model can hide the controls needed to fix a route, or
-- invalidate workshop parts that the server checks on save. Validate before
-- applying the draft so the original vehicle and recording stay editable.
local upgradeSlots = {}
function DyomVehiclePanel.checkModelChange(row,changes)
    local model = changes.model
    if not row then return true end
    local ok,reason=D.checkTrainRide(row,changes)
    if not ok then return nil,reason end
    if not model or model==row.model then return true end
    local recording = changes.routeRec or row.routeRec or ""
    if recording~="" or (changes.drivePath or row.drivePath or "")~="" then
        if not DyomCarrec.canRecordModel(model) or (recording~="" and not DyomCarrec.validate(recording,model)) then
            return nil,"Clear the vehicle route before switching to this model."
        end
    end
    if (changes.trainRide or row.trainRide or "")~="" and (not D.isTrain(model) or D.TRAINS[model]=="carriage") then
        return nil,"Clear the recorded train ride before switching to this model."
    end
    local upgrades,rims = changes.upgrades or row.upgrades or {},changes.rims or row.rims or 0
    if not changes.customModel and (#upgrades>0 or rims>0) then
        if not upgradeSlots[model] then
            local vehicle = createVehicle(model,0,0,-1000)
            if not vehicle then return nil,"Could not check the new vehicle model." end
            local _,slots = D.vehicleUpgradeCatalog(vehicle)
            destroyElement(vehicle)
            upgradeSlots[model] = slots
        end
        local slots = upgradeSlots[model]
        if (rims>0 and not slots[rims]) or not D.readVehicleUpgrades(upgrades,slots) then
            return nil,"Remove incompatible upgrades in the vehicle workshop before changing models."
        end
    end
    return true
end

local groups = {
    {name="General",keys={"name","model","trailerAttach","spawn","hide","arrow","arrowSize","arrowColor","survive","bar","hp"}},
    {name="Protection",keys={"locked","proof","bullets","explosions","tyres"}},
    {name="Trunk",keys={"trunkEnabled","trunkLocked","trunkMarker","trunkHideEmpty","trunkRefill","trunkItem1","trunkAmount1","trunkItem2","trunkAmount2","trunkItem3","trunkAmount3","trunkItem4","trunkAmount4","trunkItem5","trunkAmount5","trunkItem6","trunkAmount6"}},
    {name="Vehicle route",keys={"routeLoop","routeSpeed","routeScale","driverSkin","driverHidden"}},
    -- shown for trains and trams only
    {name="Train",keys={"trainMode","trainSpeed","trainDirection","trainAttach","trainRideLoop"},
        actions={"Record train ride","Clear ride"},callbacks={"trainRecord","trainClear"}},
}
function DyomVehiclePanel.create(parent,scale,options)
    local pane=guiCreateScrollPane((options.x or 11)*scale,31*scale,376*scale,392*scale,false,parent)
    local panel={pane=pane,fields={},groups={},dirty=false,loading=false}
    local specs={}
    for _,field in ipairs(options.fields or D.vehicles) do specs[field.key]=field end
    local updateWeaponFields
    local function readControl(row)
        local raw
        if row.values then raw=row.values[guiComboBoxGetSelected(row.control)+1]
        elseif type(row.field.default)=="boolean" then raw=guiCheckBoxGetSelected(row.control)
        else raw=guiGetText(row.control) end
        return D.read(row.field,raw)
    end
    for _,group in ipairs(options.groups or groups) do
        local section={name=group.name,open=group.name=="General",rows={}}
        panel.groups[#panel.groups+1]=section
        section.border=guiCreateStaticImage(2*scale,0,350*scale,25*scale,"client/ui/panel.png",false,pane)
        guiSetProperty(section.border,"ImageColours","tl:FF424D65 tr:FF424D65 bl:FF424D65 br:FF424D65")
        guiSetEnabled(section.border,false)
        section.background=guiCreateStaticImage(3*scale,scale,348*scale,23*scale,"client/ui/panel.png",false,pane)
        local function colour(hover)
            local c=hover and "FF354264" or "FF252C3D"
            guiSetProperty(section.background,"ImageColours",("tl:%s tr:%s bl:%s br:%s"):format(c,c,c,c))
        end
        colour(false); guiSetEnabled(section.background,false)
        section.title=guiCreateLabel(2*scale,0,350*scale,25*scale,"",false,pane)
        guiSetFont(section.title,"default-bold-small")
        guiLabelSetHorizontalAlign(section.title,"center",false); guiLabelSetVerticalAlign(section.title,"center")
        section.button=guiCreateButton(2*scale,0,350*scale,25*scale,"",false,pane)
        guiSetAlpha(section.button,0)
        addEventHandler("onClientMouseEnter",section.button,function() colour(true) end,false)
        addEventHandler("onClientMouseLeave",section.button,function() colour(false) end,false)
        addEventHandler("onClientGUIClick",section.button,function(b,s) if b=="left" and (not s or s=="up") then section.open=not section.open; panel.layout() end end,false)
        for _,key in ipairs(group.keys) do
            local field=specs[key]
            if field then
                local label=(options.labels and options.labels[key]) or ({name="Vehicle name",model="Vehicle",spawn="Spawn at objective",hide="Hide after objective",arrowSize="Marker size",arrowColor="Marker colour",survive="Protect through objective",trunkEnabled="Enable trunk",trunkRefill="Refill delay (seconds)"})[key] or field.label
                local row={field=field,values=nil,height=math.max(30,math.ceil(#label/25)*14+6)}
                local function dirty()
                    if panel.loading or not panel.vehicle then return end
                    panel.dirty=true
                    if key=="kind" then updateWeaponFields() end
                    local value=readControl(row)
                    if row.variants then
                        panel.draft.customWeapon=row.variants[guiComboBoxGetSelected(row.control)] or false
                    elseif rawget(panel.draft,key)==value then
                        panel.dirty=panel.differs()
                        return
                    end
                    if value~=nil then
                        panel.draft[key]=value
                        if options.preview then options.preview(key,value,panel.draft) end
                        if key=="model" then panel.refreshTrailer(); panel.layout() end
                    end
                    -- the same value again, or a field changed back, is not a change
                    panel.dirty=panel.differs()
                end
                local slotItem=key:match("^trunkItem(%d)$")
                local slotAmmo=key:match("^trunkAmount(%d)$")
                if slotAmmo then label="Ammo" end
                row.slot=tonumber(slotItem or slotAmmo)
                row.slotAmmo=slotAmmo~=nil
                row.label=guiCreateLabel(4*scale,0,(row.slot and (row.slotAmmo and 43 or 111) or 165)*scale,(row.slot and (row.slotAmmo and 25 or 18) or row.height-3)*scale,label,false,pane)
                guiLabelSetVerticalAlign(row.label,"center"); guiLabelSetHorizontalAlign(row.label,"left",true)
                if field.values or key=="trailerAttach" or key=="car" or key=="weapon" or key=="spawn" or key=="hide" or key=="survive" then
                    row.values=field.values or {}
                    row.control=guiCreateComboBox(172*scale,0,(row.slot and 111 or 175)*scale,(row.slot and 130 or 150)*scale,"",false,pane)
                    for _,v in ipairs(row.values) do
                        local text=field.optionLabel and field.optionLabel(v) or tostring(v)
                        if key=="arrowColor" or key=="kind" or key=="mode" then text=text:gsub("^%l",string.upper) end
                        guiComboBoxAddItem(row.control,text)
                    end
                    addEventHandler("onClientGUIComboBoxAccepted",row.control,dirty,false)
                elseif type(field.default)=="boolean" then
                    row.control=guiCreateCheckBox(172*scale,0,160*scale,25*scale,"Enabled",false,false,pane)
                    addEventHandler("onClientGUIClick",row.control,dirty,false)
                else
                    local catalogue=key=="model" and options.catalogue
                    row.control=guiCreateEdit(172*scale,0,(row.slot and 65 or catalogue and 107 or 175)*scale,25*scale,"",false,pane)
                    guiEditSetMaxLength(row.control,field.length or 16)
                    addEventHandler("onClientGUIChanged",row.control,dirty,false)
                    if catalogue then
                        row.browse=guiCreateButton(285*scale,0,62*scale,25*scale,"Browse",false,pane)
                        addEventHandler("onClientGUIClick",row.browse,function(button,state)
                            if button~="left" or (state and state~="up") or DyomLayout.blocked() then return end
                            local current=panel.draft
                            if not current then return end
                            DyomAssetPreview.browse(catalogue.title,catalogue.kind,catalogue.rows(),tonumber(guiGetText(row.control)),function(item)
                                if panel.draft==current and isElement(row.control) then
                                    guiSetText(row.control,tostring(item.model))
                                    dirty()
                                end
                            end)
                        end,false)
                    elseif key=="model" and options.browse then
                        row.background=guiCreateStaticImage(172*scale,0,175*scale,25*scale,"client/ui/panel.png",false,pane)
                        guiSetProperty(row.background,"ImageColours","tl:FF424D65 tr:FF424D65 bl:FF424D65 br:FF424D65")
                        guiSetEnabled(row.background,false)
                        row.fill=guiCreateStaticImage(173*scale,scale,173*scale,23*scale,"client/ui/panel.png",false,pane)
                        guiSetProperty(row.fill,"ImageColours","tl:FF252C3D tr:FF252C3D bl:FF252C3D br:FF252C3D")
                        guiSetEnabled(row.fill,false)
                        local function highlight(hover)
                            local c=hover and "FF354264" or "FF252C3D"
                            guiSetProperty(row.fill,"ImageColours",("tl:%s tr:%s bl:%s br:%s"):format(c,c,c,c))
                        end
                        row.title=guiCreateLabel(172*scale,0,175*scale,25*scale,"Select vehicle",false,pane)
                        guiSetFont(row.title,"default-bold-small")
                        guiLabelSetHorizontalAlign(row.title,"center",false); guiLabelSetVerticalAlign(row.title,"center")
                        row.button=guiCreateButton(172*scale,0,175*scale,25*scale,"",false,pane)
                        guiSetAlpha(row.button,0)
                        addEventHandler("onClientMouseEnter",row.button,function() highlight(true) end,false)
                        addEventHandler("onClientMouseLeave",row.button,function() highlight(false) end,false)
                        addEventHandler("onClientGUIClick",row.button,function(b,s)
                            if b=="left" and (not s or s=="up") then
                                local draft=panel.draft
                                if not draft then return end
                                options.browse(tonumber(guiGetText(row.control)),function(model,customModel,workshop)
                                    if panel.draft~=draft then return end
                                    panel.customModel,panel.workshop=customModel,workshop
                                    panel.draft.customModel=customModel or false
                                    panel.draft.model=nil
                                    guiSetText(row.label,customModel or label)
                                    guiSetText(row.control,tostring(model))
                                    dirty()
                                end,panel.customModel)
                            end
                        end,false)
                    end
                end
                section.rows[#section.rows+1]=row; panel.fields[key]=row
            end
        end
        if group.name=="Vehicle route" or group.actions then
            section.actions={}
            section.actionBreak=group.actionBreak
            local labels=group.actions or {"Record vehicle route","Clear route","Draw route (freecam)","Ghost preview: Off"}
            local callbacks=group.callbacks or {"record","clear","draw","ghost"}
            for i,label in ipairs(labels) do
                local action={}
                action.border=guiCreateStaticImage(2*scale,0,171*scale,25*scale,"client/ui/panel.png",false,pane)
                guiSetProperty(action.border,"ImageColours","tl:FF424D65 tr:FF424D65 bl:FF424D65 br:FF424D65"); guiSetEnabled(action.border,false)
                action.fill=guiCreateStaticImage(3*scale,scale,169*scale,23*scale,"client/ui/panel.png",false,pane)
                local function highlight(hover)
                    local c=hover and "FF354264" or "FF252C3D"
                    guiSetProperty(action.fill,"ImageColours",("tl:%s tr:%s bl:%s br:%s"):format(c,c,c,c))
                end
                highlight(false); guiSetEnabled(action.fill,false)
                action.title=guiCreateLabel(2*scale,0,171*scale,25*scale,label,false,pane)
                guiSetFont(action.title,"default-bold-small"); guiLabelSetHorizontalAlign(action.title,"center",false); guiLabelSetVerticalAlign(action.title,"center")
                action.button=guiCreateButton(2*scale,0,171*scale,25*scale,"",false,pane); guiSetAlpha(action.button,0)
                addEventHandler("onClientMouseEnter",action.button,function() highlight(true) end,false)
                addEventHandler("onClientMouseLeave",action.button,function() highlight(false) end,false)
                local callback=callbacks[i]
                addEventHandler("onClientGUIClick",action.button,function(b,state)
                    if b=="left" and (not state or state=="up") and options.actions and options.actions[callback] then options.actions[callback]() end
                end,false)
                if group.name=="Vehicle route" and i==4 and dyomGhostRegisterButton then dyomGhostRegisterButton(action.title) end
                section.actions[i]=action
            end
        end
    end
    function panel.layout()
        local y=0
        local model=panel.draft and panel.draft.model
        for _,s in ipairs(panel.groups) do
          -- the Train section only for a train or tram; trains have no car routes
          local train=model and D.isTrain(model)
          local carriage=model and D.TRAINS[tonumber(model)]=="carriage"
          local shown=(s.name~="Train" or train) and not (s.name=="Vehicle route" and train)
          for _,element in ipairs({s.border,s.background,s.title,s.button}) do guiSetVisible(element,shown) end
          if not shown then
            for _,r in ipairs(s.rows) do guiSetVisible(r.label,false); guiSetVisible(r.control,false) end
            for _,action in ipairs(s.actions or {}) do
                for _,element in ipairs({action.border,action.fill,action.title,action.button}) do guiSetVisible(element,false) end
            end
          else
            guiSetPosition(s.border,2*scale,y*scale,false); guiSetPosition(s.background,3*scale,(y+1)*scale,false)
            guiSetPosition(s.title,2*scale,y*scale,false); guiSetPosition(s.button,2*scale,y*scale,false)
            guiSetText(s.title,(s.open and "-  " or "+  ")..s.name); y=y+29
            local firstPairY
            for _,r in ipairs(s.rows) do
                -- a carriage only has "attach behind": it follows what pulls it
                local open=s.open and not (carriage and s.name=="Train" and r.field.key~="trainAttach")
                if r.field.key=="trailerAttach" and not D.trailerTows[model] then open=false end
                if open and s.actionBreak==r.field.key then
                    firstPairY=y+4
                    y=y+38
                end
                guiSetVisible(r.label,open); guiSetVisible(r.control,open and not r.button)
                if r.slot then
                    local x=4+((r.slot-1)%3)*116
                    local ry=open and y or 0
                    guiSetPosition(r.label,x*scale,(ry+(r.slotAmmo and 48 or 0))*scale,false)
                    guiSetPosition(r.control,(x+(r.slotAmmo and 45 or 0))*scale,(ry+(r.slotAmmo and 47 or 19))*scale,false)
                    if open and r.slotAmmo and r.slot%3==0 then y=y+94 end
                else
                    guiSetPosition(r.label,4*scale,(open and y or 0)*scale,false)
                    guiSetPosition(r.control,172*scale,(open and (y+(r.height-25)/2) or 0)*scale,false)
                end
                if r.browse then
                    guiSetVisible(r.browse,open)
                    guiSetPosition(r.browse,285*scale,(open and (y+(r.height-25)/2) or 0)*scale,false)
                end
                if r.button then
                    local ry=open and (y+(r.height-25)/2) or 0
                    for _,element in ipairs({r.background,r.fill,r.title,r.button}) do guiSetVisible(element,open) end
                    guiSetPosition(r.background,172*scale,ry*scale,false); guiSetPosition(r.fill,173*scale,(ry+1)*scale,false)
                    guiSetPosition(r.title,172*scale,ry*scale,false); guiSetPosition(r.button,172*scale,ry*scale,false)
                end
                if open and not r.slot then y=y+r.height end
            end
            -- Balance the space before the next header with the space below
            -- this section's own header and keep the protection rows even.
            if s.open and #s.rows>0 then y=y+4 end
            local actionsOpen=s.open and not (carriage and s.name=="Train")
            if s.actions then
                for i,action in ipairs(s.actions) do
                    local x=2+((i-1)%2)*179
                    local ay=0
                    if actionsOpen then
                        local pair=math.floor((i-1)/2)
                        ay=firstPairY and pair==0 and firstPairY or y+(pair-(firstPairY and 1 or 0))*30
                    end
                    for _,element in ipairs({action.border,action.fill,action.title,action.button}) do guiSetVisible(element,actionsOpen) end
                    guiSetPosition(action.border,x*scale,ay*scale,false)
                    guiSetPosition(action.fill,(x+1)*scale,(ay+1)*scale,false)
                    guiSetPosition(action.title,x*scale,ay*scale,false)
                    guiSetPosition(action.button,x*scale,ay*scale,false)
                end
                if actionsOpen then y=y+(math.ceil(#s.actions/2)-(firstPairY and 1 or 0))*30 end
            end
          end
        end
    end
    function updateWeaponFields()
        local kind=panel.fields.kind
        if options.fields~=D.pickups or not kind then return end
        local enabled=kind.values[guiComboBoxGetSelected(kind.control)+1]=="weapon"
        for _,key in ipairs({"weapon","ammo"}) do
            local row=panel.fields[key]
            if row then
                row.inactive=not enabled
                guiSetEnabled(row.control,enabled)
                guiSetEnabled(row.label,enabled)
                guiSetAlpha(row.label,enabled and 1 or 0.5)
                guiSetAlpha(row.control,enabled and 1 or 0.5)
            end
        end
    end
    function panel.refreshTrailer()
        local row=panel.fields.trailerAttach
        if not row then return end
        local model=panel.draft and panel.draft.model
        local selected=panel.draft and panel.draft.trailerAttach or 0
        local loading=panel.loading
        panel.loading=true
        guiComboBoxClear(row.control)
        local labels
        row.values,labels=DyomEditorWorkflow.trailerChoices(options.vehicles and options.vehicles() or {},model,selected)
        for i,id in ipairs(row.values) do
            guiComboBoxAddItem(row.control,labels[id])
            if id==selected then guiComboBoxSetSelected(row.control,i-1) end
        end
        panel.loading=loading
    end
    function panel.refreshTrunk()
        if not panel.vehicle then return end
        local loading=panel.loading
        panel.loading=true
        for key,row in pairs(panel.fields) do
            if row.slot and not row.slotAmmo then
                local value=panel.draft[key] or row.field.default
                row.values=DyomTrunk.choices(value)
                guiComboBoxClear(row.control)
                for i,item in ipairs(row.values) do
                    guiComboBoxAddItem(row.control,DyomTrunk.itemName(item))
                    if item==value then guiComboBoxSetSelected(row.control,i-1) end
                end
            end
        end
        panel.loading=loading
    end
    function panel.refreshWeapons()
        local row=panel.fields.weapon
        if not row then return end
        local draft,loading=panel.draft or {},panel.loading
        panel.loading=true
        row.values,row.variants=DyomWeaponVariants.menu(row.control,draft.weapon or row.field.default,draft.customWeapon,1,row.field.min)
        panel.loading=loading
    end
    local function storedValue(source,row)
        if source and row.field.section then source=source[row.field.section] end
        local value=source and source[row.field.key]
        if value==nil then return row.field.default end
        return value
    end
    function panel.load(vehicle)
        panel.externalDirty=false
        panel.vehicle=vehicle; panel.loading=true
        panel.customModel,panel.workshop=vehicle and vehicle.customModel,nil
        if options.browse and panel.fields.model then
            guiSetText(panel.fields.model.label,panel.customModel or "Vehicle")
        end
        panel.draft=vehicle and setmetatable({},{__index=vehicle})
        panel.refreshTrailer()
        panel.refreshTrunk()
        for key,row in pairs(panel.fields) do
            local value=storedValue(vehicle,row)
            if key=="car" or key=="spawn" or key=="hide" or key=="survive" then
                row.values={0}; guiComboBoxClear(row.control)
                guiComboBoxAddItem(row.control,key=="car" and "None" or key=="spawn" and "Mission start" or key=="hide" and "Never" or "Disabled")
                local choices=key=="car" and options.vehicleNames() or options.objectives()
                for id,caption in ipairs(choices) do row.values[#row.values+1]=id; guiComboBoxAddItem(row.control,id..": "..caption) end
                local found=false; for _,id in ipairs(row.values) do if id==value then found=true end end
                if not found then row.values[#row.values+1]=value; guiComboBoxAddItem(row.control,value..": Unavailable") end
            end
            if key=="weapon" then panel.refreshWeapons()
            elseif row.values then
                local selected=0; for i,v in ipairs(row.values) do if v==value then selected=i-1; break end end
                guiComboBoxSetSelected(row.control,selected)
            elseif type(row.field.default)=="boolean" then guiCheckBoxSetSelected(row.control,value==true)
            else guiSetText(row.control,tostring(value)) end
        end
        updateWeaponFields()
        panel.layout()
        panel.loading=false; panel.dirty=false
    end
    local function same(a,b)
        if type(a)=="number" and type(b)=="number" then return math.abs(a-b) < 1e-6 end
        return a==b
    end
    -- whether the fields differ from the stored row (an invalid field counts as a change)
    function panel.differs()
        local current=panel.vehicle
        if not current then return false end
        if panel.externalDirty then return true end
        local ok,changes=pcall(panel.read)
        if not ok or not changes then return true end
        for key,row in pairs(panel.fields) do
            if not row.inactive then
                local before=storedValue(current,row)
                local stored=D.read(row.field,before)
                if stored==nil then stored=before end
                if not same(stored,changes[key]) then return true end
            end
        end
        if not options.fields and (changes.customModel or false)~=(current.customModel or false) then return true end
        if changes.customWeapon~=nil and (changes.customWeapon or false)~=(current.customWeapon or false) then return true end
        for key,value in pairs(panel.workshop or {}) do
            if type(value)=="table" or not same(value,current[key]) then return true end
        end
        return false
    end
    function panel.read()
        local changes={}
        for key,row in pairs(panel.fields) do
            -- An unfinished ammo edit must not block saving a different pickup type.
            local value=readControl(row)
            if row.inactive then value=D.read(row.field,panel.vehicle and panel.vehicle[key]) end
            if key=="trainAttach" and not D.isTrain(panel.draft and panel.draft.model) then value=0 end
            if value==nil then return nil,"Check "..row.field.label.."." end
            changes[key]=value
        end
        if options.fields then
            if panel.fields.weapon then
                changes.customWeapon=changes.kind=="weapon" and panel.draft.customWeapon or false
            end
            if changes.hide>0 and changes.hide<changes.spawn then return nil,"Check spawn and hide objectives." end
            return changes
        end
        if changes.hide>0 and changes.hide<math.max(changes.spawn,changes.survive) or changes.survive>0 and changes.survive<changes.spawn then return nil,"Check spawn, hide and protection objectives." end
        for key,value in pairs(panel.workshop or {}) do changes[key]=value end
        changes.customModel=panel.customModel
        if panel.customModel then changes.upgrades,changes.rims={},0 end
        local valid,err=DyomVehiclePanel.checkModelChange(panel.vehicle,changes)
        if not valid then return nil,err end
        local candidate={model=changes.model or (panel.vehicle and panel.vehicle.model)}
        for k,v in pairs(changes) do candidate[k]=v end
        local ok,reason=DyomTrunk.validate(candidate); if not ok then return nil,reason end
        return changes
    end
    panel.load(nil)
    return panel
end
