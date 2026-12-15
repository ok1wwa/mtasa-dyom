DyomMissionPackageEditor = {}
local E = DyomMissionPackageEditor
local missionKey,folder,catalog,window = nil,nil,{},nil

addEvent("dyom:missionAudioStatsChanged",false)

function E.close()
    if not window then return end
    local old = window
    window = nil
    if not old.images then DyomMusic.stop() end
    destroyElement(old.frame)
    if old.onClose then old.onClose() end
end

function E.setMission(key,path)
    E.close()
    missionKey,folder,catalog = key,path,{}
    if DyomMissionModels then DyomMissionModels.setMission(path and key or nil) end
    triggerEvent("dyom:missionAudioStatsChanged",resourceRoot)
end

function E.audioUsage()
    local bytes = 0
    for _,entry in ipairs(catalog) do bytes = bytes + entry.size end
    return #catalog,bytes
end

function E.token(source)
    local id = DyomOptions.audioFileId(source)
    for _,entry in ipairs(catalog) do
        if entry.id == id then return entry.token end
    end
end

function E.isOpen()
    return window ~= nil
end

function E.open(draft,choose,onClose,soundSource)
    if not missionKey or (not folder and not draft) then
        outputChatBox("[DYOM] Save the mission in a folder before adding local audio.",255,190,110)
        return false
    end
    E.close()
    local sw,sh = guiGetScreenSize()
    local w,h = math.min(540,sw-16),math.min(395,sh-16)
    local frame = guiCreateWindow((sw-w)/2,(sh-h)/2,w,h,"Mission files",false)
    DyomLayout.styleWindow(frame)
    local path = guiCreateEdit(12,33,w-24,24,folder and "missions/" .. folder .. "/audio/" or "Save this mission in a folder to use local audio.",false,frame)
    guiEditSetReadOnly(path,true)
    local grid = guiCreateGridList(12,64,w-24,h-191,false,frame)
    guiGridListSetSortingEnabled(grid,false)
    guiGridListAddColumn(grid,"Audio file",0.73)
    guiGridListAddColumn(grid,"KiB",0.20)
    local status = guiCreateMemo(12,h-119,w-24,52,"Reading audio catalog…",false,frame)
    guiMemoSetReadOnly(status,true)
    local progress = guiCreateProgressBar(12,h-81,w-24,12,false,frame)
    guiSetVisible(progress,false)
    window = {frame=frame,grid=grid,status=status,onClose=onClose,draft=draft,selectedId=DyomOptions.audioFileId(soundSource)}
    local function button(label,x,y,width,fn)
        local control = guiCreateButton(x,y,width,23,label,false,frame)
        addEventHandler("onClientGUIClick",control,function(button)
            if button == "left" then fn() end
        end,false)
        return control
    end
    local function selected(fn)
        return function()
            local row = catalog[guiGridListGetSelectedItem(grid)+1]
            if not row then return guiSetText(status,"Select an audio file.") end
            fn(row)
        end
    end
    local function request(action)
        local data = draft and action == "check" and draft()
        if action == "check" then
            if not data then return end
            DyomMissionModels.scan(true)
        end
        triggerServerEvent("dyom:missionPackageFiles",resourceRoot,missionKey,action,data or nil)
    end
    local col = (w-30)/3
    if folder then
        button("Refresh audio",12,h-61,col,function() request("refresh") end)
        local function previewStatus(message,loading)
            if not window or window.frame ~= frame then return end
            window.downloading = loading
            guiSetText(status,message)
            guiSetSize(status,w-24,loading and 34 or 52,false)
            guiSetVisible(progress,loading)
        end
        local startPreview = selected(function(row)
            guiProgressBarSetProgress(progress,0)
            DyomMusic.preview(row.token,70,previewStatus,function(received,total)
                if isElement(progress) then guiProgressBarSetProgress(progress,100*received/total) end
            end)
        end)
        button("Preview / stop",15+col,h-61,col,function()
            if DyomMusic.isPreviewing() then DyomMusic.preview(nil,nil,previewStatus)
            else startPreview() end
        end)
    end
    if choose then
        button("Use selected",18+col*2,h-61,col,selected(function(row)
            choose("audio:" .. row.id)
            E.close()
        end))
        if soundSource and soundSource ~= "" then
            button("Clear selection",12,h-34,col,function()
                choose("")
                E.close()
            end)
        end
    elseif draft then
        if folder then
            button("Check mission files",18+col*2,h-61,col,function() request("check") end)
            button("Export ZIP",12,h-34,col,function()
                triggerServerEvent("dyom:exportMissionPackage",resourceRoot)
            end)
        end
        button("Save copy",15+col,h-34,col,function()
            local data = draft()
            if data then triggerServerEvent("dyom:copyMissionPackage",resourceRoot,data,DyomDrafts.request(data)) end
        end)
    end
    button("Close",18+col*2,h-34,col,E.close)
    guiBringToFront(frame)
    if folder then request("list")
    else guiSetText(status,"Save to convert your mission, or choose Save copy. Give the copy a new title if its folder already exists.") end
    return true
end

addEvent("dyom:missionPackageCatalog",true)
addEventHandler("dyom:missionPackageCatalog",resourceRoot,function(key,rows,issues,action)
    if key ~= missionKey then return end
    catalog = rows
    triggerEvent("dyom:missionAudioStatsChanged",resourceRoot)
    if not window or window.images then return end
    local grid = window.grid
    guiGridListClear(grid)
    for _,entry in ipairs(rows) do
        local index = guiGridListAddRow(grid)
        guiGridListSetItemText(grid,index,1,entry.name,false,false)
        guiGridListSetItemText(grid,index,2,("%.1f"):format(entry.size/1024),false,true)
        if entry.id == window.selectedId then guiGridListSetSelectedItem(grid,index,1) end
    end
    local summary = ("%d audio files in the catalog."):format(#rows)
    if action == "refresh" then
        summary = "Audio refreshed. " .. summary
    elseif action == "check" then
        summary = #issues == 0 and "All referenced files are available." or "Mission file check:"
    end
    if not window.downloading then
        guiSetText(window.status,summary .. (#issues > 0 and "\n" .. table.concat(issues,"\n") or ""))
    end
end)

addEvent("dyom:missionPackageError",true)
addEventHandler("dyom:missionPackageError",resourceRoot,function(key,reason)
    if key == missionKey and window and not window.images then guiSetText(window.status,tostring(reason)) end
end)

function E.images(choose,onClose,source)
    if not folder or not missionKey then
        outputChatBox("[DYOM] Save this mission in a folder before adding pictures.",255,190,110)
        return false
    end
    E.close()
    local sw,sh=guiGetScreenSize()
    local w,h=math.min(480,sw-16),math.min(380,sh-16)
    local frame=guiCreateWindow((sw-w)/2,(sh-h)/2,w,h,"Mission images",false)
    DyomLayout.styleWindow(frame)
    local grid=guiCreateGridList(12,34,w-24,h-112,false,frame)
    guiGridListSetSortingEnabled(grid,false)
    guiGridListAddColumn(grid,"Image",0.73)
    guiGridListAddColumn(grid,"KiB",0.20)
    local status=guiCreateLabel(12,h-72,w-24,28,"",false,frame)
    local list={}
    local function fill(reason)
        local rows,hint=DyomMissionModels.rows("images")
        list=rows
        guiGridListClear(grid)
        for _,entry in ipairs(rows) do
            local index=guiGridListAddRow(grid)
            guiGridListSetItemText(grid,index,1,entry.name,false,false)
            guiGridListSetItemText(grid,index,2,entry.error and "!" or ("%.1f"):format(entry.size/1024),false,false)
            if entry.id==DyomOptions.imageId(source) then guiGridListSetSelectedItem(grid,index,1) end
        end
        guiSetText(status,reason or hint or ("missions/"..folder.."/images/"))
    end
    window={frame=frame,onClose=onClose,images=fill}
    local function button(i,label,action)
        local width=(w-32)/3
        local control=guiCreateButton(12+i*(width+4),h-39,width,26,label,false,frame)
        addEventHandler("onClientGUIClick",control,function(b) if b=="left" then action() end end,false)
    end
    button(0,"Refresh",function() DyomMissionModels.scan(true) end)
    button(1,"Use image",function()
        local row=list[guiGridListGetSelectedItem(grid)+1]
        if not row or row.error then return guiSetText(status,row and row.error or "Select an image.") end
        choose("image:"..row.id)
        E.close()
    end)
    button(2,"Close",E.close)
    fill()
    DyomMissionModels.scan(false)
    return true
end

addEventHandler("dyom:visualsChanged",resourceRoot,function(reason)
    if window and window.images then window.images(reason) end
end)

function E.previewPicture(source,settings)
    local id=DyomOptions.imageId(source)
    if not id then return triggerServerEvent("dyom:picturePreview",resourceRoot,source,settings) end
    for _,row in ipairs(DyomMissionModels.rows("images")) do
        if row.id==id and row.token then
            settings.preview=true
            settings.seconds=math.min(10,tonumber(settings.seconds) or 5)
            triggerEvent("dyom:picture",resourceRoot,row.token,"local",settings)
            return true
        end
    end
    return false,"Missing mission picture. Refresh the image list."
end
