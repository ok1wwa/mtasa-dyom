-- Placed items use the same collapsible field renderer as vehicles. Catalogue
-- selection starts placement. Editing a placed row never changes that template.
DyomItemPanel = {}
local L = DyomLayout

function DyomItemPanel.create(page,options)
    local scale = L.scale
    options.x=407
    local form=DyomVehiclePanel.create(page,scale,options)
    L.registerFormScrollPane(page,form.pane)
    local current,index
    local function clean()
        if current and form.dirty then
            options.say("Apply changes or cancel them before continuing.")
            return false
        end
        return true
    end
    local beforePage,beforeRows=L.beforeSelectPage,L.beforeSelectRows
    L.beforeSelectPage=function(from,to)
        if beforePage and not beforePage(from,to) then return false end
        return from~=page or from==to or clean()
    end
    L.beforeSelectRows=function(target,ids)
        if beforeRows and not beforeRows(target,ids) then return false end
        return target~=page or (#ids==1 and index==ids[1]) or current~=options.rows()[index] or clean()
    end
    local function button(text,x,y,w,fn)
        local b=guiCreateButton(x*scale,y*scale,w*scale,26*scale,text,false,page)
        L.styleButton(b,page,text,x,y,w,26)
        addEventHandler("onClientGUIClick",b,function(key,state)
            if key=="left" and (not state or state=="up") and not L.blocked() then fn() end
        end,false)
        return b
    end
    local controls={}
    controls.details=button("Details",533,0,77,function() if clean() then options.details(index) end end)
    controls.move=button("Move",616,0,72,function() if clean() then options.move(index) end end)
    controls.delete=button("Delete",694,0,78,function() if clean() then options.remove() end end)
    controls.apply=button("Apply changes",406,433,201,function()
        if not current or options.rows()[index]~=current then return end
        local changes,reason=form.read()
        if not changes then return options.say(reason) end
        form.dirty=false
        local ok,err=options.apply(index,changes)
        if not ok then form.dirty=true; return options.say(err) end
        form.show(true)
    end)
    controls.cancel=button("Cancel",616,433,156,function() form.show(true) end)
    function form.draftRow(id)
        if form.dirty and id==index and current and current==options.rows()[id] then return form.draft end
    end
    function form.draftKind(id)
        local kind=form.fields.kind
        if kind and form.draftRow(id) then
            local value=kind.values[guiComboBoxGetSelected(kind.control)+1]
            if value~=current.kind then return value end
        end
    end
    function form.show(force)
        local ids=L.rowSelection(page)
        index=#ids==1 and ids[1] or nil
        local item=options.rows()[index]
        for _,b in pairs(controls) do guiSetEnabled(b,item~=nil) end
        guiSetEnabled(controls.delete,#ids>0)
        if current==item and form.dirty and not force then return end
        if current~=item then guiScrollPaneSetVerticalScrollPosition(form.pane,0) end
        current=item
        form.load(item)
        if options.onLoad then options.onLoad(index,item,form) end
        guiSetEnabled(form.pane,item~=nil)
        if options.special then
            local special=item and (item.effect or item.camera or item.sound)
            for _,key in ipairs(options.special) do guiSetEnabled(form.fields[key].control,not special) end
        end
    end
    local search=guiCreateEdit(148*scale,42*scale,232*scale,26*scale,"",false,page)
    L.styleInput(search,page,"Search "..options.title)
    local previous=""
    function form.filter(reset)
        local query=guiGetText(search)
        if reset and query==previous then return end
        if reset and not clean() then guiSetText(search,previous); return end
        previous=query
        local ids
        if query~="" then
            ids={}
            for id,item in ipairs(options.rows()) do
                local text=id.." "..options.caption(item)
                if text:lower():find(query:lower(),1,true) then ids[#ids+1]=id end
            end
        end
        L.filterRows(page,ids,reset)
    end
    addEventHandler("onClientGUIChanged",search,function() form.filter(true) end,false)
    button("Browse "..options.title,10,42,130,function()
        if not clean() then return end
        guiSetText(search,"")
        options.add()
    end)
    form.show(true)
    return form
end
