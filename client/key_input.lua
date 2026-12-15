-- Mission input is scoped to the current objective. Only a correct, complete
-- response can leave the client. Never forward text from chat, menus or edits.
local input
local sw,sh=guiGetScreenSize()
local function clear() input=nil end
for _,event in ipairs({"dyom:started","dyom:objective","dyom:ended","dyom:banner"}) do
    addEventHandler(event,resourceRoot,clear)
end
addEvent("dyom:keyInput",true)
addEventHandler("dyom:keyInput",resourceRoot,function(challenge)
    input=challenge
    input.count=0
    input.held={}
end)

local function blocked()
    return isChatBoxInputActive() or isMTAWindowActive() or guiGetInputEnabled()
        or isCursorShowing() or isPlayerMapVisible() or isPedDead(localPlayer)
        or getElementData(localPlayer,"dyom:incapacitated") or dyomCameraBusy()
        or (DyomTools and DyomTools.isOpen())
        or (dyomTrunkCapturesInteract and dyomTrunkCapturesInteract())
end
function dyomInputUses(key)
    return input and not blocked() and
        (input.letters and key:match("^[a-zA-Z]$")~=nil or key==input.value)
end
addEventHandler("onClientKey",root,function(key,down)
    if not input then return end
    if not down then input.held[key]=nil; return end
    if not dyomInputUses(key) then return end
    cancelEvent()
    if input.held[key] then return end
    input.held[key]=true
    local now=getTickCount()
    if input.sent then
        if (now-input.sent)%4294967296<1500 then return end
        input.sent,input.count=nil,0
    end
    if input.letters then
        local nextIndex=input.count+1
        if key:upper()~=input.value:sub(nextIndex,nextIndex) then
            input.count=0
            input.errorAt=now
            return
        end
        input.errorAt=nil
        input.count=nextIndex
        if input.count<#input.value then return end
    end
    input.sent=now
    triggerServerEvent("dyom:keyInputDone",resourceRoot,input.ticket,input.value)
end,true,"high+100")

addEventHandler("onClientRender",root,function()
    if not input or blocked() or (DyomTools and DyomTools.cleanView()) then return end
    local scale=math.min(sw/900,sh/740,1.4)*(DyomTextScale or 1)
    local tr=DyomMenuUI.tr
    local wrong=input.errorAt and (getTickCount()-input.errorAt)%4294967296<500
    local title=input.letters and tr("Type","Wpisz") or tr("Press","Naciśnij")
    if wrong then title=tr("Try again","Spróbuj ponownie") end
    local count=input.letters and #input.value or 1
    local cell=(input.letters and 27 or 112)*scale
    local label=135*scale
    local w,h=label+cell*count+12*scale,44*scale
    local x,y=(sw-w)/2,sh*0.68-h/2
    local gold,cream=tocolor(255,199,46),tocolor(255,239,210)
    dxDrawRectangle(x,y,w,h,tocolor(12,12,12,227))
    dxDrawText(title,x,y,x+label,y+h,wrong and tocolor(255,122,98) or cream,1.05*scale,"default-bold","center","center")
    for i=1,count do
        local done=input.sent or i<=input.count
        local k=input.letters and (input.reveal and input.value:sub(i,i) or "•") or DyomOptions.keyLabel(input.value)
        local l=x+label+(i-1)*cell
        dxDrawRectangle(l,y+6*scale,cell-3*scale,h-12*scale,done and gold or tocolor(63,59,53,235))
        dxDrawText(k,l,y,l+cell-3*scale,y+h,done and tocolor(12,12,12) or cream,1.18*scale,"default-bold","center","center")
    end
end)
