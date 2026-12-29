-- Actor properties, kept as a draft until the user applies them.
DyomActorPanel = {}
local D = DyomOptions

-- Context-menu changes contain just one field. Validate the resulting actor,
-- keeping the saved row and any other actor in the same seat untouched.
function DyomActorPanel.checkChange(actor,changes,mission)
    local row=changes
    if actor then
        row=setmetatable({},{__index=actor})
        for key,value in pairs(changes) do row[key]=value end
    end
    if not D.validActorBehaviour(row.group,row.behaviour) then
        return nil,"Choose a behaviour that matches the actor's group."
    end
    if ((row.block or "")=="") ~= ((row.anim or "")=="") then
        return nil,"Enter both actor animation fields or clear them both."
    end
    if changes.customWeapon and select(2,D.weaponVariant(changes.customWeapon))~=row.weapon then
        return nil,"Choose a weapon variant that matches the selected weapon."
    end
    if row.dual and not D.dualStats[row.weapon] then return nil,"Akimbo needs weapon 22, 26, 28 or 32." end
    local spawn,hide,survive=row.spawn or 0,row.hide or 0,row.survive or 0
    if hide>0 and hide<math.max(spawn,survive) or survive>0 and survive<spawn then
        return nil,"Check spawn, hide and protection IDs."
    end
    if hide>0 then
        if (row.actionStart or 0)>hide then return nil,"The sequence cannot start after the actor disappears." end
        for i,step in ipairs(row.actions or {}) do
            if (step.objective or 0)>hide then return nil,"Sequence step "..i.." starts after the actor disappears." end
        end
    end
    if not mission then return true end
    local vehicle,glue,seat=row.vehicle or 0,row.glue or 0,row.seat or 0
    if vehicle>0 and glue>0 then return nil,"Choose either a vehicle seat or Glue to vehicle." end
    local id=math.max(vehicle,glue)
    if id>0 then
        local car=mission.vehicles[id]
        if not car or (car.spawn or 0)>spawn or ((car.hide or 0)>0 and car.hide<spawn) then
            return nil,"Vehicle ID "..id.." must be available when the actor appears."
        end
        if vehicle>0 then
            local capacity=getVehicleMaxPassengers(car.model)
            if not capacity or seat>capacity then return nil,"Vehicle ID "..id.." has no such seat." end
            for index,other in ipairs(mission.peds) do
                if other~=actor and other.vehicle==vehicle and (other.seat or 0)==seat
                    and (hide==0 or (other.spawn or 0)<=hide) and ((other.hide or 0)==0 or spawn<=other.hide) then
                    return nil,"Actor ID "..index.." already uses this seat during those stages."
                end
            end
        end
    end
    local drop=row.dropPickup or 0
    if drop>0 then
        local pickup=mission.pickups[drop]
        if not pickup then return nil,"Select an existing pick-up to drop." end
        for index,other in ipairs(mission.peds) do
            if other~=actor and other.dropPickup==drop then
                return nil,"Actor ID "..index.." already carries this pick-up."
            end
        end
        -- Authors can place actors before adding the first objective.
        local last=math.min(hide>0 and hide or math.huge,(pickup.hide or 0)>0 and pickup.hide or math.huge)
        if row.mustSurvive or spawn>last or (survive>0 and survive>=last) then
            return nil,"The actor cannot drop this pick-up during its active stages."
        end
    end
    return true
end

local groups = {
    {name="General", keys={"name","model","clothes","group","health","spawn","hide","mustSurvive","survive","dropPickup","arrow","arrowSize","arrowColor","bar","dropWeapon","randomSkin","randomWeapon"}},
    {name="Combat and behaviour", keys={"behaviour","attackRadius","showAttackRadius","sightMode","coneAngle","alertSeconds","fightRivals","follow",
        "combatStyle","weapon","ammo","accuracy","headshot","shoot","shootPreset","dual","meleeDifficulty","meleeDamage","fightStyle"}},
    {name="Patrol settings", keys={"patrolLoop","patrolSpeed","routeFirst","routeSight"}},
    {name="Vehicle settings", keys={"driveMode","followDistance","followVehicle","vehicleFire","vehicle","seat","leaveAfterRoute","glue","glueX","glueY","glueZ","glueRx","glueRy","glueRz"}},
    {name="Animation", keys={"actionStart","block","anim"}},
    {name="Dialogue box (optional)", keys={"flavourText","flavourRadius","flavourUntil"}},
}

DyomActorPanel.groups = groups      -- the classic menu uses the same ones (client/classic_groups.lua)

function DyomActorPanel.create(parent,scale,options)
    local pane = guiCreateScrollPane(11*scale,31*scale,376*scale,392*scale,false,parent)
    local panel = {pane=pane,fields={},loading=false,dirty=false,actor=nil,groups={}}
    local specs = {}
    for _,field in ipairs(D.peds) do specs[field.key]=field end
    local function onChange()
        if not panel.loading then panel.dirty=true end
    end
    local function enableClothes(model)
        local enabled=tonumber(model)==0 and not panel.customModel
        local row=panel.fields.clothes
        guiSetEnabled(row.control,enabled)
        guiSetEnabled(row.item,enabled)
        local alpha=enabled and 1 or 0.4
        guiSetAlpha(row.label,alpha)
        guiSetAlpha(row.control,alpha)
        guiSetAlpha(row.item,alpha)
    end
    -- "Changed" means the fields differ from the actor: a field changed back, or the same value chosen again,
    -- is not a change (an Apply prompt came up for changes that were already applied)
    local function settle()
        if not panel.loading and panel.actor and panel.differs then panel.dirty = panel.differs() end
    end
    local function readControl(row)
        local raw
        if row.read then raw=row.read()
        elseif row.values then
            raw=row.values[guiComboBoxGetSelected(row.control)+1]
            -- D.read(nil) supplies a missing file field's default. An empty
            -- GUI selection must instead ask the author to make a choice.
            if raw==nil then return nil end
        elseif type(row.field.default)=="boolean" then raw=guiCheckBoxGetSelected(row.control)
        else raw=guiGetText(row.control) end
        return D.read(row.field,raw)
    end
    -- Match the server's conversion of old groups when opening a local draft.
    local function storedValue(actor,key,field)
        local value=actor and actor[key]
        if key=="group" and actor then
            if value=="follow" then return "friend" end
            if value=="enemy" or (value==nil and actor.hostile) then return "enemy1" end
        elseif key=="behaviour" and actor and actor.group=="follow" and (not value or value=="Legacy") then
            return "ALLY_FOLLOW"
        end
        if value==nil then return field.default end
        return value
    end
    local updateDraft
    local function fieldChanged(key,row)
        onChange()
        updateDraft(key,row)
        if (key=="driveMode" or key=="meleeDifficulty") and not panel.loading then panel.layout() end
        settle()
    end
    function updateDraft(key,row)
        if panel.loading or not panel.actor then return end
        local value=readControl(row)
        if value==nil then return end
        if key=="weapon" then
            panel.customWeapon=row.variants[guiComboBoxGetSelected(row.control)]
            panel.draft.customWeapon=panel.customWeapon or false
            panel.draft.weapon=nil
        end
        if rawget(panel.draft,key)==value or (key=="model" and not options.validSkin(value)) then return end
        panel.draft[key]=value
        if options.preview then options.preview(key,value,panel.draft) end
    end
    local function makeButton(text,x,y,w,h,fn)
        local element = guiCreateButton(x*scale,y*scale,w*scale,h*scale,text,false,pane)
        addEventHandler("onClientGUIClick",element,function(button,state)
            if button=="left" and (not state or state=="up") then fn() end
        end,false)
        return element
    end
    local function makeAction(text,w,fn)
        local border=guiCreateStaticImage(4*scale,0,w*scale,25*scale,"client/ui/panel.png",false,pane)
        guiSetProperty(border,"ImageColours","tl:FF424D65 tr:FF424D65 bl:FF424D65 br:FF424D65")
        guiSetEnabled(border,false)
        local background=guiCreateStaticImage(5*scale,scale,(w-2)*scale,23*scale,"client/ui/panel.png",false,pane)
        local function setHover(hover)
            local colour=hover and "FF354264" or "FF252C3D"
            guiSetProperty(background,"ImageColours",("tl:%s tr:%s bl:%s br:%s"):format(colour,colour,colour,colour))
        end
        setHover(false)
        guiSetEnabled(background,false)
        local title=guiCreateLabel(4*scale,0,w*scale,25*scale,text,false,pane)
        guiSetFont(title,"default-bold-small")
        guiLabelSetHorizontalAlign(title,"center",false)
        guiLabelSetVerticalAlign(title,"center")
        local button=makeButton(text,4,0,w,25,fn)
        guiSetAlpha(button,0)
        addEventHandler("onClientMouseEnter",button,function() setHover(true) end,false)
        addEventHandler("onClientMouseLeave",button,function() setHover(false) end,false)
        return button,{border=border,background=background,title=title}
    end
    local function animationBrowser()
        local draft=panel.draft
        if not draft or not DyomAnimationBrowser then return end
        local blocks,originals = {},DyomOriginalAnimations or {}
        for block in pairs(DyomAnimations or {}) do blocks[#blocks+1]=block end
        table.sort(blocks,DyomAnimationOrder)
        local original = "* Original DYOM animations"
        if #originals>0 then table.insert(blocks,1,original) end
        local function clipsOf(block)
            local rows={}
            if block==original then
                for _,entry in ipairs(originals) do rows[#rows+1]={label=("%d. %s / %s"):format(entry[1],entry[2],entry[3]),value=entry[3],block=entry[2]} end
            else
                for _,name in ipairs((DyomAnimations or {})[block] or {}) do rows[#rows+1]={label=name,value=name,block=block} end
            end
            return rows
        end
        DyomAnimationBrowser.open{blocks=blocks,clipsOf=clipsOf,block=guiGetText(panel.fields.block.control),clip=guiGetText(panel.fields.anim.control),
            onSelect=function(block,clip)
                if panel.draft~=draft then return end
                DyomPlayerPreview.animation(DyomMissionModels.id("actors",panel.value("model"),panel.customModel),block,clip)
            end,
            onPick=function(block,clip)
                if panel.draft~=draft then return end
                if block==original then
                    for _,entry in ipairs(originals) do
                        if entry[3]==clip then block=entry[2]; break end
                    end
                end
                -- Update the pair together, including when programmatic text
                -- changes do not fire onClientGUIChanged.
                panel.loading=true
                guiSetText(panel.fields.block.control,block)
                guiSetText(panel.fields.anim.control,clip)
                panel.loading=false
                onChange()
                if panel.draft then
                    panel.draft.block,panel.draft.anim=block,clip
                    if options.preview then options.preview("anim",clip,panel.draft) end
                end
                settle()
            end,
            onClose=function() DyomPlayerPreview.stopAnimation() end}
    end
    for _,definition in ipairs(groups) do
        local section = {name=definition.name,open=definition.name=="General",rows={}}
        panel.groups[#panel.groups+1]=section
        -- Native controls inside the scroll pane keep the section clipped while
        -- matching the editor's secondary buttons instead of the default skin.
        section.border = guiCreateStaticImage(2*scale,0,350*scale,25*scale,"client/ui/panel.png",false,pane)
        guiSetProperty(section.border,"ImageColours","tl:FF424D65 tr:FF424D65 bl:FF424D65 br:FF424D65")
        guiSetEnabled(section.border,false)
        section.background = guiCreateStaticImage(3*scale,1*scale,348*scale,23*scale,"client/ui/panel.png",false,pane)
        guiSetProperty(section.background,"ImageColours","tl:FF252C3D tr:FF252C3D bl:FF252C3D br:FF252C3D")
        guiSetEnabled(section.background,false)
        section.title = guiCreateLabel(2*scale,0,350*scale,25*scale,"",false,pane)
        guiSetFont(section.title,"default-bold-small")
        guiLabelSetHorizontalAlign(section.title,"center",false)
        guiLabelSetVerticalAlign(section.title,"center")
        section.header = makeButton("",0,0,350,25,function()
            section.open=not section.open
            panel.layout()
        end)
        guiSetAlpha(section.header,0)
        local function setHover(hover)
            local colour=hover and "FF354264" or "FF252C3D"
            guiSetProperty(section.background,"ImageColours",("tl:%s tr:%s bl:%s br:%s"):format(colour,colour,colour,colour))
        end
        addEventHandler("onClientMouseEnter",section.header,function() setHover(true) end,false)
        addEventHandler("onClientMouseLeave",section.header,function() setHover(false) end,false)
        for _,key in ipairs(definition.keys) do
            local field=assert(specs[key],"Unknown actor field "..key)
            local row={field=field,values=nil,height=math.max(30,math.ceil(#field.label/25)*14+6)}
            if definition.name=="General" then row.height=30 end
            -- This label wraps to two lines, not the three estimated from its length.
            if key=="routeFirst" or key=="routeSight" then row.height=38 end
            if key=="vehicle" or key=="glue" or key=="spawn" or key=="hide" or key=="survive" or key=="bar" or key=="driveMode" then row.height=30 end
            if key=="actionStart" then row.height=38 end
            local label = key=="model" and "Skin" or key=="vehicle" and "Put in a vehicle" or key=="glue" and "Glue to vehicle"
                or key=="spawn" and "Spawn at objective" or key=="hide" and "Hide after objective"
                or key=="survive" and "Protect through objective"
                or key=="actionStart" and "Start sequence / animation at objective"
                or key=="bar" and "Show name and health"
                or key=="driveMode" and "Driver AI (while driving)"
                or key=="randomSkin" and "Randomise skin" or key=="randomWeapon" and "Randomise weapon"
                or key=="arrowSize" and "Marker size" or key=="arrowColor" and "Marker colour" or field.label
            row.label=guiCreateLabel(4*scale,0,165*scale,(row.height-3)*scale,label,false,pane)
            guiLabelSetVerticalAlign(row.label,"center")
            guiLabelSetHorizontalAlign(row.label,"left",true)
            if key=="clothes" then
                row.height=60
                row.control=guiCreateComboBox(172*scale,0,175*scale,150*scale,"",false,pane)
                row.item=guiCreateComboBox(172*scale,0,175*scale,150*scale,"",false,pane)
                local read,load=dyomBindClothingMenus(row.control,row.item,"",function() fieldChanged(key,row) end)
                -- The clothing menus sort by slot, while older outfits can
                -- store the same pieces in any order. Keep the original text
                -- until the outfit itself is changed.
                local original,initial
                row.load=function(value)
                    load(value)
                    original,initial=value,read()
                end
                row.read=function()
                    local outfit=read()
                    return outfit==initial and original or outfit
                end
            elseif field.values or key=="seat" or key=="weapon" or key=="vehicle" or key=="glue" or key=="dropPickup" or key=="spawn" or key=="hide" or key=="survive" or key=="actionStart" or key=="flavourUntil" then
                row.values=field.values or {}
                if key=="seat" then for i=0,8 do row.values[#row.values+1]=i end end
                row.control=guiCreateComboBox(172*scale,0,175*scale,(key=="shootPreset" and 85 or 150)*scale,"",false,pane)
                for _,value in ipairs(row.values) do
                    local text = field.optionLabel and field.optionLabel(value) or tostring(value)
                    if key=="seat" then text=value==0 and "Driver" or ("Passenger "..value)
                    elseif key=="group" then text=D.groupLabels[value] or text
                    elseif key=="combatStyle" or key=="arrowColor" or key=="sightMode" or key=="patrolSpeed" or key=="driveMode" or key=="shootPreset" or key=="headshot" then text=text:gsub("^%l",string.upper)
                    elseif key=="behaviour" then text=D.behaviourLabels[value] or text end
                    guiComboBoxAddItem(row.control,text)
                end
                addEventHandler("onClientGUIComboBoxAccepted",row.control,function() fieldChanged(key,row) end,false)
            elseif key=="followDistance" then
                row.slider=guiCreateScrollBar(172*scale,0,113*scale,25*scale,true,false,pane)
                row.control=guiCreateEdit(290*scale,0,57*scale,25*scale,"",false,pane)
                guiEditSetMaxLength(row.control,12)
                row.load=dyomBindNumberSlider(field,row.slider,row.control,function() fieldChanged(key,row) end)
            elseif type(field.default)=="boolean" then
                row.control=guiCreateCheckBox(172*scale,0,160*scale,25*scale,"Enabled",false,false,pane)
                addEventHandler("onClientGUIClick",row.control,function() fieldChanged(key,row) end,false)
            else
                row.control=guiCreateEdit(172*scale,0,(key=="model" and 105 or 175)*scale,25*scale,"",false,pane)
                guiEditSetMaxLength(row.control,field.length or 16)
                addEventHandler("onClientGUIChanged",row.control,function() fieldChanged(key,row) end,false)
                if key=="model" then
                    row.extra,row.extraStyle=makeAction("Select skin",175,function()
                        local draft=panel.draft
                        if not draft then return end
                        DyomAssetPreview.browseActorSkins(tonumber(guiGetText(row.control)) or 0,function(item)
                            if panel.draft==draft then panel.setSkin(item.model,item.customModel) end
                        end,panel.customModel)
                    end)
                end
            end
            panel.fields[key]=row
            section.rows[#section.rows+1]=row
        end
        if definition.name=="Animation" then
            section.extra,section.extraStyle=makeAction("Browse animations",343,animationBrowser)
        elseif definition.name=="Patrol settings" then
            section.extra,section.extraStyle=makeAction("Patrol waypoints",168,options.patrol)
        elseif definition.name=="Vehicle settings" then
            section.extra,section.extraStyle=makeAction("Glue position...",168,options.glue)
        end
    end
    function panel.layout(resetScroll)
        local restore=panel.captureScroll and panel.captureScroll(resetScroll)
        local y=0
        for _,section in ipairs(panel.groups) do
            guiSetPosition(section.header,2*scale,y*scale,false)
            guiSetPosition(section.border,2*scale,y*scale,false)
            guiSetPosition(section.background,3*scale,(y+1)*scale,false)
            guiSetPosition(section.title,2*scale,y*scale,false)
            guiSetText(section.title,(section.open and "-  " or "+  ")..section.name)
            y=y+29
            for _,row in ipairs(section.rows) do
                local visible=section.open
                if row.field.enabledBy and panel.value(row.field.enabledBy)~=row.field.enabledValue then
                    visible=false
                    if not row.values and not D.read(row.field,guiGetText(row.control)) then
                        row.load(panel.draft and panel.draft[row.field.key] or row.field.default)
                    end
                end
                guiSetVisible(row.label,visible)
                guiSetVisible(row.control,visible and row.field.key~="model")
                if row.slider then
                    guiSetVisible(row.slider,visible)
                    guiSetPosition(row.slider,172*scale,visible and (y+(row.height-25)/2)*scale or 0,false)
                end
                if row.item then
                    guiSetVisible(row.item,section.open)
                    guiSetPosition(row.item,172*scale,section.open and (y+32)*scale or 0,false)
                end
                if row.extra then guiSetVisible(row.extra,section.open) end
                if row.extraStyle then
                    for _,element in pairs(row.extraStyle) do guiSetVisible(element,section.open) end
                    local extraY=section.open and (y+(row.height-25)/2) or 0
                    guiSetPosition(row.extraStyle.border,172*scale,extraY*scale,false)
                    guiSetPosition(row.extraStyle.background,173*scale,(extraY+1)*scale,false)
                    guiSetPosition(row.extraStyle.title,172*scale,extraY*scale,false)
                end
                if visible then
                    guiSetPosition(row.label,4*scale,y*scale,false)
                    local controlY = y+(row.item and 2 or (row.height-25)/2)
                    guiSetPosition(row.control,(row.slider and 290 or 172)*scale,controlY*scale,false)
                    if row.extra then guiSetPosition(row.extra,172*scale,controlY*scale,false) end
                    y=y+row.height
                else
                    guiSetPosition(row.label,4*scale,0,false)
                    guiSetPosition(row.control,172*scale,0,false)
                    if row.extra then guiSetPosition(row.extra,172*scale,0,false) end
                end
            end
            if section.open and section.name=="General" then y=y+4 end
            if section.extra then
                guiSetVisible(section.extra,section.open)
                local style=section.extraStyle
                for _,element in pairs(style) do guiSetVisible(element,section.open) end
                local extraY=section.open and y or 0
                guiSetPosition(style.border,2*scale,extraY*scale,false)
                guiSetPosition(style.background,3*scale,(extraY+1)*scale,false)
                guiSetPosition(style.title,2*scale,extraY*scale,false)
                if section.open then guiSetPosition(section.extra,2*scale,y*scale,false); y=y+30
                else guiSetPosition(section.extra,2*scale,0,false) end
            end
        end
        if restore then restore() end
    end
    function panel.refreshTargets(actor)
        local drop=panel.fields.dropPickup
        local labels
        drop.values,labels=options.dropChoices(actor)
        guiComboBoxClear(drop.control)
        for i,id in ipairs(drop.values) do
            guiComboBoxAddItem(drop.control,labels[id])
            if id==(actor and actor.dropPickup or 0) then guiComboBoxSetSelected(drop.control,i-1) end
        end
        for _,key in ipairs({"vehicle","glue"}) do
            local row=panel.fields[key]
            local selected=tonumber(actor and actor[key]) or 0
            row.values={0}
            guiComboBoxClear(row.control)
            guiComboBoxAddItem(row.control,"None")
            for id,vehicle in ipairs(options.vehicles and options.vehicles() or {}) do
                row.values[#row.values+1]=id
                guiComboBoxAddItem(row.control,("%d: %s"):format(id,vehicle.name or "Vehicle"))
            end
            local found
            for i,id in ipairs(row.values) do if id==selected then found=i-1; break end end
            if not found then
                row.values[#row.values+1]=selected
                guiComboBoxAddItem(row.control,("%d: Unavailable"):format(selected))
                found=#row.values-1
            end
            guiComboBoxSetSelected(row.control,found)
        end
    end
    function panel.refreshObjectives(actor)
        for _,key in ipairs({"spawn","hide","survive","actionStart","flavourUntil"}) do
            local row=panel.fields[key]
            local selected=tonumber(actor and actor[key]) or 0
            row.values={0}
            guiComboBoxClear(row.control)
            guiComboBoxAddItem(row.control,key=="spawn" and "Mission start" or (key=="hide" or key=="flavourUntil") and "Never"
                or key=="actionStart" and "When it appears" or "Disabled")
            for id,objective in ipairs(options.objectives and options.objectives() or {}) do
                row.values[#row.values+1]=id
                guiComboBoxAddItem(row.control,("%d: %s"):format(id,objective))
            end
            local found
            for i,id in ipairs(row.values) do if id==selected then found=i-1; break end end
            if not found then
                row.values[#row.values+1]=selected
                guiComboBoxAddItem(row.control,("%d: Unavailable"):format(selected))
                found=#row.values-1
            end
            guiComboBoxSetSelected(row.control,found)
        end
    end
    function panel.refreshWeapons(base,variant)
        local row=panel.fields.weapon
        panel.customWeapon=variant
        row.values,row.variants=DyomWeaponVariants.menu(row.control,base or 0,variant,1)
    end
    function panel.load(actor)
        local changed=actor~=panel.actor
        panel.customModel=actor and actor.customModel
        panel.actor=actor
        panel.draft=actor and setmetatable({},{__index=actor})
        panel.loading=true
        panel.refreshTargets(actor)
        panel.refreshObjectives(actor)
        for key,row in pairs(panel.fields) do
            local value=storedValue(actor,key,row.field)
            if row.load then row.load(value)
            elseif key=="weapon" then panel.refreshWeapons(value,actor and actor.customWeapon)
            elseif row.values then
                local found=-1
                for i,item in ipairs(row.values) do if item==value then found=i-1; break end end
                guiComboBoxSetSelected(row.control,found)
            elseif type(row.field.default)=="boolean" then guiCheckBoxSetSelected(row.control,value==true)
            else guiSetText(row.control,tostring(value)) end
        end
        guiSetText(panel.fields.model.label,panel.customModel or "Skin")
        enableClothes(panel.value("model"))
        panel.layout(changed)
        panel.loading=false
        panel.dirty=false
    end
    -- Freecam saves directly to the mission. Keep Apply from writing the old
    -- offsets back when the same actor stays selected.
    function panel.saveGluePosition(actor,result)
        actor.glueX,actor.glueY,actor.glueZ = result.x,result.y,result.z
        actor.glueRx,actor.glueRy,actor.glueRz = result.rx,result.ry,result.rz
        if panel.actor==actor then panel.load(actor) end
    end
    function panel.read()
        local changes={}
        for key,row in pairs(panel.fields) do
            local value=readControl(row)
            if value==nil then return nil,"Check "..row.field.label.."." end
            changes[key]=value
        end
        if not options.validSkin(changes.model) then return nil,"Choose a valid skin ID." end
        local weapon=panel.fields.weapon
        changes.customWeapon=weapon.variants[guiComboBoxGetSelected(weapon.control)]
        local valid,err=DyomActorPanel.checkChange(panel.actor,changes,options.mission and options.mission())
        if not valid then return nil,err end
        -- Keep old special characters intact until their skin is changed explicitly.
        changes.customModel=panel.customModel
        if panel.actor and (changes.model~=panel.actor.model or panel.customModel~=panel.actor.customModel) then changes.special="None" end
        return changes
    end
    local function same(a,b)
        if type(a)=="number" and type(b)=="number" then return math.abs(a-b) < 1e-6 end
        return a==b
    end
    function panel.differs()
        local actor=panel.actor
        if not actor then return false end
        -- Mission-wide validation belongs to Apply. An unchanged imported
        -- actor must not become dirty just because a link needs repair.
        for key,row in pairs(panel.fields) do
            local before=storedValue(actor,key,row.field)
            local stored=D.read(row.field,before)
            if stored==nil then stored=before end
            if not same(stored,readControl(row)) then return true end
        end
        local weapon=panel.fields.weapon
        local variant=weapon.variants[guiComboBoxGetSelected(weapon.control)]
        return (panel.customModel or false)~=(actor.customModel or false)
            or (variant or false)~=(actor.customWeapon or false)
    end
    function panel.value(key)
        local row=panel.fields[key]
        if row.read then return row.read() end
        if row.values then return row.values[guiComboBoxGetSelected(row.control)+1] end
        return tonumber(guiGetText(row.control))
    end
    function panel.setSkin(model,customModel)
        panel.customModel=customModel
        enableClothes(model)
        if panel.draft then
            panel.draft.customModel=customModel or false
            panel.draft.model=nil
        end
        guiSetText(panel.fields.model.label,customModel or "Skin")
        guiSetText(panel.fields.model.control,tostring(model))
        fieldChanged("model",panel.fields.model)
    end
    panel.load(nil)
    return panel
end
