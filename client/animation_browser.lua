-- Searchable animation browser: one window with a block list, a clip list and a search box,
-- used instead of two long drop-down menus.
DyomAnimationBrowser = {}

local sw,sh = guiGetScreenSize()
local current

local function lower(text) return tostring(text or ""):lower() end

-- opts: blocks (array of names), clipsOf(block) -> array of {label=, value=},
--       block / clip (current choice; clip is a value), onPick(block,value),
--       onSelect(block,value) (preview in the editor panel), onClose()
function DyomAnimationBrowser.open(opts)
    DyomAnimationBrowser.close()
    local w,h = math.min(840,sw-12),math.min(480,sh-12)
    local win = guiCreateWindow(math.max(5,(sw-w)/2),math.max(5,(sh-h)/2),w,h,"Choose animation",false)
    DyomLayout.styleWindow(win)
    local state = {window=win,opts=opts,block=opts.block,clips={},visibleBlocks={},visibleClips={},cache={}}
    current = state

    guiCreateLabel(14,30,54,22,"Search",false,win)
    local search = guiCreateEdit(70,28,w-84,26,"",false,win)
    local blockGrid = guiCreateGridList(14,62,170,h-142,false,win)
    guiGridListSetSortingEnabled(blockGrid,false)
    guiGridListAddColumn(blockGrid,"Block",0.85)
    local previewSize = math.min(240,h-170,math.floor(w*0.31))
    local clipGrid = guiCreateGridList(192,62,w-192-previewSize-30,h-142,false,win)
    state.preview = {x=w-previewSize-14,y=84,size=previewSize}
    guiCreateLabel(state.preview.x,62,previewSize,16,"Preview",false,win)
    state.caption = guiCreateLabel(state.preview.x,84+previewSize+6,previewSize,36,"",false,win)
    guiLabelSetHorizontalAlign(state.caption,"left",true)
    guiGridListSetSortingEnabled(clipGrid,false)
    guiGridListAddColumn(clipGrid,"Animation",0.9)
    local status = guiCreateLabel(14,h-74,w-28,20,"",false,win)
    guiLabelSetColor(status,255,190,110)

    local function clipsOf(block)
        if not state.cache[block] then state.cache[block] = opts.clipsOf(block) or {} end
        return state.cache[block]
    end
    local function query() return lower(guiGetText(search)):gsub("^%s+",""):gsub("%s+$","") end

    local function blockMatches(block,q)
        if q == "" or lower(block):find(q,1,true) then return true end
        for _,clip in ipairs(clipsOf(block)) do
            if lower(clip.label):find(q,1,true) then return true end
        end
        return false
    end

    local function fillClips()
        guiGridListClear(clipGrid)
        state.visibleClips = {}
        if not state.block then return end
        local q = query()
        local showAll = q == "" or lower(state.block):find(q,1,true)
        local selected
        for _,clip in ipairs(clipsOf(state.block)) do
            if showAll or lower(clip.label):find(q,1,true) then
                local row = guiGridListAddRow(clipGrid)
                guiGridListSetItemText(clipGrid,row,1,clip.label,false,false)
                state.visibleClips[row+1] = clip
                if opts.clip ~= nil and state.block == opts.block and clip.value == opts.clip then selected = row end
            end
        end
        if selected then guiGridListSetSelectedItem(clipGrid,selected,1) end
    end

    local function fillBlocks()
        guiGridListClear(blockGrid)
        state.visibleBlocks = {}
        local q = query()
        local keep
        for _,block in ipairs(opts.blocks) do
            if blockMatches(block,q) then
                local row = guiGridListAddRow(blockGrid)
                guiGridListSetItemText(blockGrid,row,1,block,false,false)
                state.visibleBlocks[row+1] = block
                if block == state.block then keep = row end
            end
        end
        if not keep and #state.visibleBlocks > 0 then
            keep = 0
            state.block = state.visibleBlocks[1]
        elseif not keep then
            state.block = nil
        end
        if keep then guiGridListSetSelectedItem(blockGrid,keep,1) end
        fillClips()
        guiSetText(status,#state.visibleBlocks == 0 and "No animation matches the search." or "")
    end

    local function chosen()
        local row = guiGridListGetSelectedItem(clipGrid)
        return row and row >= 0 and state.visibleClips[row+1] or nil
    end
    local function pick()
        local clip = chosen()
        if not clip or not state.block then return guiSetText(status,"Select an animation first.") end
        local block = state.block
        DyomAnimationBrowser.close()
        opts.onPick(block,clip.value)
    end
    local function button(text,x,width,fn)
        local control = guiCreateButton(x,h-46,width,28,text,false,win)
        addEventHandler("onClientGUIClick",control,function(btn) if btn == "left" then fn() end end,false)
        return control
    end
    local half = (w-34)/2
    button("Select",14,half,pick)
    button("Cancel",20+half,half,function() DyomAnimationBrowser.close() end)

    addEventHandler("onClientGUIChanged",search,fillBlocks,false)
    addEventHandler("onClientGUIClick",blockGrid,function()
        local row = guiGridListGetSelectedItem(blockGrid)
        local block = row and row >= 0 and state.visibleBlocks[row+1]
        if block and block ~= state.block then state.block = block; fillClips() end
    end,false)
    addEventHandler("onClientGUIClick",clipGrid,function()
        local clip = chosen()
        if clip and state.block then
            guiSetText(state.caption,(clip.block or state.block).." / "..tostring(clip.value))
            if opts.onSelect then opts.onSelect(clip.block or state.block,clip.value) end
        end
    end,false)
    addEventHandler("onClientGUIDoubleClick",clipGrid,function() pick() end,false)

    fillBlocks()
    guiBringToFront(win)
    guiFocus(search)
    return true
end

addEventHandler("onClientRender",root,function()
    local state = current
    if not state or not isElement(state.window) or not guiGetVisible(state.window) then return end
    local wx,wy = guiGetPosition(state.window,false)
    local p = state.preview
    local x,y = wx+p.x,wy+p.y
    dxDrawRectangle(x-1,y-1,p.size+2,p.size+2,tocolor(114,125,155),true)
    dxDrawRectangle(x,y,p.size,p.size,tocolor(42,48,62),true)
    DyomPlayerPreview.draw(x,y,p.size,true)
end)

function DyomAnimationBrowser.close()
    local state = current
    current = nil
    if state and isElement(state.window) then
        destroyElement(state.window)
        if state.opts.onClose then state.opts.onClose() end
    end
end

function DyomAnimationBrowser.isOpen() return current ~= nil and isElement(current.window) end
