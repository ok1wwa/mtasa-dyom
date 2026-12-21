-- Generic searchable picker window, used instead of long native drop-down menus.
--   DyomPicker.open{title=, items={{label=,value=}}  or  groups={{name=,items={{label=,value=}}}},
--                   group=<name of the group to show first>, current=<value>, onPick=function(value,label,groupName)}
--   descriptions[value] adds a read-only description below the item list.
--   multiple=true takes an ordered array of IDs as current and returns the selected IDs to onPick.
--   DyomPicker.dropdown(comboBox, onChanged, title) hides a native combo box, puts a button in its place
--   and lets the button choose the combo box item through the picker.
DyomPicker = {}

local sw,sh = guiGetScreenSize()
local current

local function lower(text) return tostring(text or ""):lower() end

function DyomPicker.close()
    local state = current
    current = nil
    if state and isElement(state.window) then destroyElement(state.window) end
end

function DyomPicker.isOpen() return current ~= nil and isElement(current.window) end

function DyomPicker.open(opts)
    DyomPicker.close()
    local selectedIds,checked = {},{}
    if opts.multiple then
        for _,id in ipairs(opts.current or {}) do
            selectedIds[#selectedIds+1]=id
            checked[id]=true
        end
    end
    local function caption(item)
        if not opts.multiple then return item.label end
        return (checked[item.value] and "[x]  " or "[ ]  ")..item.label
    end
    local groups = opts.groups
    local grouped = type(groups) == "table" and #groups > 0
    if not grouped then groups = {{name="",items=opts.items or {}}} end
    local w,h = math.min(grouped and 620 or 440,sw-12),math.min(470,sh-12)
    local win = guiCreateWindow(math.max(5,(sw-w)/2),math.max(5,(sh-h)/2),w,h,opts.title or "Choose",false)
    DyomLayout.styleWindow(win)
    local state = {window=win,group=nil,visibleGroups={},visibleItems={}}
    current = state

    guiCreateLabel(14,30,54,22,"Search",false,win)
    local search = guiCreateEdit(70,28,w-84,26,"",false,win)
    local listTop,listHeight = 62,h-142
    local groupGrid
    local itemX,itemWidth = 14,w-28
    if grouped then
        groupGrid = guiCreateGridList(14,listTop,200,listHeight,false,win)
        guiGridListSetSortingEnabled(groupGrid,false)
        guiGridListAddColumn(groupGrid,"Category",0.88)
        itemX,itemWidth = 222,w-236
    end
    local itemHeight,description = listHeight
    if opts.descriptions then
        -- Use the same native column header and divider as Name and Category.
        local height = math.floor(listHeight * 0.36)
        itemHeight = listHeight-height-4
        local panel = guiCreateGridList(itemX,listTop+listHeight-height,itemWidth,height,false,win)
        guiGridListSetSortingEnabled(panel,false)
        guiGridListAddColumn(panel,"Description",0.9)
        description = guiCreateLabel(19,26,itemWidth-48,height-34,"",false,panel)
        guiLabelSetHorizontalAlign(description,"left",true)
        guiLabelSetVerticalAlign(description,"top")
    end
    local itemGrid = guiCreateGridList(itemX,listTop,itemWidth,itemHeight,false,win)
    guiGridListSetSortingEnabled(itemGrid,false)
    guiGridListAddColumn(itemGrid,"Name",0.9)
    local status = guiCreateLabel(14,h-74,w-28,20,"",false,win)
    guiLabelSetColor(status,255,190,110)

    local function query() return lower(guiGetText(search)):gsub("^%s+",""):gsub("%s+$","") end
    local function groupMatches(group,q)
        if q == "" or lower(group.name):find(q,1,true) then return true end
        for _,item in ipairs(group.items) do
            if lower(item.label):find(q,1,true) then return true end
        end
        return false
    end

    local function chosen()
        local row = guiGridListGetSelectedItem(itemGrid)
        return row and row >= 0 and state.visibleItems[row+1] or nil
    end
    local function showDescription()
        local item = chosen()
        guiSetText(description,item and opts.descriptions[item.value] or "")
    end
    local function fillItems()
        guiGridListClear(itemGrid)
        state.visibleItems = {}
        if description then guiSetText(description,"") end
        local group = state.group
        if not group then return end
        local q = query()
        local showAll = q == "" or lower(group.name):find(q,1,true)
        local selected
        for _,item in ipairs(group.items) do
            if showAll or lower(item.label):find(q,1,true) then
                local row = guiGridListAddRow(itemGrid)
                guiGridListSetItemText(itemGrid,row,1,caption(item),false,false)
                state.visibleItems[row+1] = item
                if opts.current ~= nil and item.value == opts.current then selected = row end
            end
        end
        if selected then guiGridListSetSelectedItem(itemGrid,selected,1) end
        if description and selected then showDescription() end
    end

    local function fillGroups()
        local q = query()
        if grouped then
            guiGridListClear(groupGrid)
            state.visibleGroups = {}
            local keep,first,section
            for _,group in ipairs(groups) do
                if groupMatches(group,q) then
                    if group.section and section~=group.section then
                        section=group.section
                        local header=guiGridListAddRow(groupGrid)
                        guiGridListSetItemText(groupGrid,header,1,section,true,false)
                        guiGridListSetItemColor(groupGrid,header,1,255,199,46)
                    end
                    local row = guiGridListAddRow(groupGrid)
                    first=first or row
                    guiGridListSetItemText(groupGrid,row,1,group.caption or group.name,false,false)
                    state.visibleGroups[row+1] = group
                    if group == state.group then keep = row end
                end
            end
            keep=keep or first
            state.group=keep and state.visibleGroups[keep+1] or nil
            if keep then guiGridListSetSelectedItem(groupGrid,keep,1) end
        else
            state.group = groups[1]
        end
        fillItems()
        local empty = (grouped and not state.group) or (not grouped and #state.visibleItems == 0)
        guiSetText(status,empty and "Nothing matches the search." or opts.multiple and (#selectedIds.." selected") or "")
    end

    -- start on the group that holds the current value, or the requested group
    for _,group in ipairs(groups) do
        if opts.group and group.name == opts.group then state.group = group end
        if not state.group and opts.current ~= nil then
            for _,item in ipairs(group.items) do
                if item.value == opts.current then state.group = group; break end
            end
        end
    end
    state.group = state.group or groups[1]

    local function pick()
        if opts.multiple then
            if opts.maxLength and #table.concat(selectedIds,",")>opts.maxLength then
                return guiSetText(status,"Too many selected. Remove some entries and try again.")
            end
            DyomPicker.close()
            return opts.onPick(selectedIds)
        end
        local item = chosen()
        if not item then return guiSetText(status,"Select an entry first.") end
        local groupName = state.group and state.group.name
        DyomPicker.close()
        if opts.onPick then opts.onPick(item.value,item.label,groupName) end
    end
    local function button(text,x,width,fn)
        local control = guiCreateButton(x,h-46,width,28,text,false,win)
        addEventHandler("onClientGUIClick",control,function(btn) if btn == "left" then fn() end end,false)
    end
    local half = (w-34)/2
    button("Select",14,half,pick)
    button("Cancel",20+half,half,DyomPicker.close)

    addEventHandler("onClientGUIChanged",search,fillGroups,false)
    if description then addEventHandler("onClientGUIClick",itemGrid,showDescription,false) end
    if grouped then
        addEventHandler("onClientGUIClick",groupGrid,function()
            local row = guiGridListGetSelectedItem(groupGrid)
            local group = row and row >= 0 and state.visibleGroups[row+1]
            if group and group ~= state.group then state.group = group; fillItems() end
        end,false)
    end
    if opts.multiple then
        addEventHandler("onClientGUIClick",itemGrid,function(button,state)
            if button~="left" or (state and state~="up") then return end
            local item=chosen()
            if not item then return end
            local id=item.value
            if checked[id] then
                for i,value in ipairs(selectedIds) do
                    if value==id then table.remove(selectedIds,i); break end
                end
            else
                selectedIds[#selectedIds+1]=id
            end
            checked[id]=not checked[id]
            guiGridListSetItemText(itemGrid,guiGridListGetSelectedItem(itemGrid),1,caption(item),false,false)
            guiSetText(status,#selectedIds.." selected")
        end,false)
    else
        addEventHandler("onClientGUIDoubleClick",itemGrid,pick,false)
    end

    fillGroups()
    guiBringToFront(win)
    guiFocus(search)
    return true
end

-- Mission lists keep their comma-separated storage and selection order.
function DyomPicker.pickIds(field,value,onPick)
    local items={}
    for i,item in ipairs(field.multiple) do items[i]=item end
    local ids=DyomOptions.ids(value,math.huge) or {}
    for _,id in ipairs(ids) do
        if not field.multiple[id] then items[#items+1]={value=id,label=id..": Unavailable"} end
    end
    DyomPicker.open{title=field.label,items=items,multiple=true,maxLength=field.length,current=ids,onPick=function(selected)
        onPick(table.concat(selected,","))
    end}
end

-- Replace a native combo box by a button that opens the picker. The combo box stays as the data holder.
function DyomPicker.dropdown(combo,onChanged,title)
    local parent = getElementParent(combo)
    local x,y = guiGetPosition(combo,false)
    local w = guiGetSize(combo,false)
    local button = guiCreateButton(x,y,w,25,"",false,parent)
    guiSetVisible(combo,false)
    local function sync()
        local index = guiComboBoxGetSelected(combo)
        local text = index and index >= 0 and guiComboBoxGetItemText(combo,index) or ""
        guiSetText(button,text ~= "" and text or "Choose...")
    end
    sync()
    addEventHandler("onClientGUIClick",button,function(btn)
        if btn ~= "left" then return end
        local items = {}
        for index=0,(guiComboBoxGetItemCount(combo) or 0)-1 do
            items[#items+1] = {label=guiComboBoxGetItemText(combo,index),value=index}
        end
        DyomPicker.open{title=title or "Choose",items=items,current=guiComboBoxGetSelected(combo),
            onPick=function(index)
                guiComboBoxSetSelected(combo,index)
                sync()
                if onChanged then onChanged(index) end
            end}
    end,false)
    return button,sync
end

addEventHandler("onClientResourceStop",resourceRoot,DyomPicker.close)
