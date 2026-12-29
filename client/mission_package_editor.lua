DyomMissionPackageEditor = {}
local E = DyomMissionPackageEditor
local missionKey,folder,catalog,window = nil,nil,{},nil

addEvent("dyom:missionAudioStatsChanged",false)

function E.close()
    if not window then
        if DyomMissionLinks then DyomMissionLinks.close() end
        return
    end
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
    return window ~= nil or (DyomMissionLinks and DyomMissionLinks.isOpen() or false)
end

function E.open(draft,choose,onClose,soundSource)
    if not choose and (not missionKey or (not folder and not draft)) then
        outputChatBox("[DYOM] Save the mission in a folder before adding local audio.",255,190,110)
        return false
    end
    E.close()
    local sw,sh = guiGetScreenSize()
    local w,h = math.min(540,sw-16),math.min(395,sh-16)
    local linkRow = draft and folder and 28 or 0      -- one more button above the usual two rows
    local frame = guiCreateWindow((sw-w)/2,(sh-h)/2,w,h,choose and "Choose audio" or "Mission files",false)
    DyomLayout.styleWindow(frame)
    local top = choose and 64 or 33
    local path = guiCreateEdit(12,top,w-24,24,folder and "missions/" .. folder .. "/audio/" or "Save this mission in a folder to use local audio.",false,frame)
    guiEditSetReadOnly(path,true)
    local grid = guiCreateGridList(12,top+31,w-24,h-top-158-linkRow,false,frame)
    guiGridListSetSortingEnabled(grid,false)
    guiGridListAddColumn(grid,"Audio file",0.73)
    guiGridListAddColumn(grid,"KiB",0.20)
    local status = guiCreateMemo(12,h-119-linkRow,w-24,52,"Reading audio catalog…",false,frame)
    guiMemoSetReadOnly(status,true)
    local progress = guiCreateProgressBar(12,h-81-linkRow,w-24,12,false,frame)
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
    local urlEdit,refresh,apply,preview,clear,close
    local function previewStatus(message,loading)
        if not window or window.frame ~= frame then return end
        window.downloading = loading
        guiSetText(status,message)
        guiSetSize(status,w-24,loading and 34 or 52,false)
        guiSetVisible(progress,loading)
    end
    local function readUrl()
        local url,reason = DyomOptions.musicUrl(guiGetText(urlEdit))
        if not url or url=="" or DyomOptions.audioFileId(url) then
            previewStatus(reason or "Enter an HTTP or HTTPS audio link.")
            return
        end
        if #url>400 then previewStatus("The audio link is too long."); return end
        return url
    end
    if folder then
        refresh = button("Refresh audio",12,h-61,col,function() request("refresh") end)
    end
    if folder or choose then
        local localPreview = selected(function(row)
            guiProgressBarSetProgress(progress,0)
            DyomMusic.preview(row.token,70,previewStatus,function(received,total)
                if isElement(progress) then guiProgressBarSetProgress(progress,100*received/total) end
            end)
        end)
        preview = button("Preview / stop",15+col,h-61,col,function()
            if DyomMusic.isPreviewing() then DyomMusic.preview(nil,nil,previewStatus)
            elseif window.fromUrl then
                local url = readUrl()
                if url then DyomMusic.preview(url,70,previewStatus) end
            else localPreview() end
        end)
    end
    if choose then
        local existing = soundSource and soundSource:match("^https?://") and soundSource
        local hint = guiCreateLabel(12,top,w-24,24,"Paste a direct audio link, YouTube video, Google Drive or Dropbox link.",false,frame)
        urlEdit = guiCreateEdit(12,top+31,w-24,26,existing or "",false,frame)
        guiEditSetMaxLength(urlEdit,401)
        local useFile = selected(function(row)
            choose("audio:" .. row.id)
            E.close()
        end)
        apply = button("Use selected",18+col*2,h-61,col,function()
            if not window.fromUrl then return useFile() end
            local url = readUrl()
            if url then choose(url); E.close() end
        end)
        local half = (w-28)/2
        close = button("Close",18+col*2,h-34,col,E.close)
        if soundSource and soundSource ~= "" then
            clear = button("Clear selection",12,h-34,col,function()
                choose("")
                E.close()
            end)
        end
        local function switch(fromUrl)
            if window.fromUrl==fromUrl then return end
            if DyomMusic.isPreviewing() then DyomMusic.preview(nil,nil,previewStatus) end
            window.fromUrl = fromUrl
            guiSetVisible(path,not fromUrl)
            guiSetVisible(grid,not fromUrl)
            guiSetVisible(hint,fromUrl)
            guiSetVisible(urlEdit,fromUrl)
            if refresh then guiSetVisible(refresh,not fromUrl) end
            local height = fromUrl and 250 or h
            guiSetSize(frame,w,height,false)
            guiSetPosition(status,12,height-119,false)
            guiSetPosition(close,clear and 16+half or 12,height-34,false)
            guiSetSize(close,clear and half or w-24,23,false)
            if clear then
                guiSetPosition(clear,12,height-34,false)
                guiSetSize(clear,half,23,false)
            end
            guiSetPosition(preview,fromUrl and 12 or 15+col,height-61,false)
            guiSetPosition(apply,fromUrl and 16+half or 18+col*2,height-61,false)
            guiSetSize(preview,fromUrl and half or col,23,false)
            guiSetSize(apply,fromUrl and half or col,23,false)
            guiSetText(apply,fromUrl and "Use URL" or "Use selected")
            previewStatus(fromUrl and "Preview the link or use it for this sound." or (window.summary or "Reading audio catalog…"))
            if fromUrl then guiBringToFront(urlEdit) end
        end
        local files = button("Mission files",12,33,half,function() switch(false) end)
        guiSetEnabled(files,not not folder)
        button("From URL",16+half,33,half,function() switch(true) end)
        switch(not folder or existing~=nil)
        if not folder then previewStatus("Save the mission in a folder to enable local files.") end
        addEventHandler("onClientGUIChanged",urlEdit,function()
            if DyomMusic.isPreviewing() then DyomMusic.preview(nil,nil,previewStatus) end
        end,false)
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
    if not choose then button("Close",18+col*2,h-34,col,E.close) end
    if draft and folder then
        button("Files from links (Google Drive)...",12,h-88,w-24,function()
            local key=missionKey
            E.close()
            DyomMissionLinks.open(key,DyomEditorApi.links)
        end)
    end
    guiBringToFront(frame)
    if folder then request("list")
    elseif not choose then guiSetText(status,"Save to convert your mission, or choose Save copy. Give the copy a new title if its folder already exists.") end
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
    window.summary = summary .. (#issues > 0 and "\n" .. table.concat(issues,"\n") or "")
    if not window.downloading and not window.fromUrl then
        guiSetText(window.status,window.summary)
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
