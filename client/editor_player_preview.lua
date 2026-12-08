-- Capture a portrait on the catalogue stage only when the player's appearance changes.
-- While the camera is on the stage, retain the previous world view behind the editor.
DyomPlayerPreview = {}
local V = DyomPlayerPreview
local P,L,D = DyomAssetPreview,DyomLayout,DyomOptions
local sw,sh = guiGetScreenSize()
local feedWidth = math.min(sw,960)
local feedHeight = math.floor(feedWidth*sh/sw)
local crop = math.floor(math.min(feedWidth,feedHeight)*0.63)
local bg,feed
local backgroundWidth = math.min(sw,1280)
local backgroundHeight = math.floor(backgroundWidth*sh/sw)
local appearance,capture,status
local showBackground = false

function V.interrupt()
    if not capture then return end
    local previous = capture
    capture = nil
    P.releaseStage(previous)
end

function V.set(model,outfit,weapon)
    if appearance and appearance.model==model and appearance.outfit==outfit and appearance.weapon==weapon then return end
    V.interrupt()
    appearance = {model=model,outfit=outfit,weapon=weapon}
    status = nil
end

local function canCapture()
    return appearance and guiGetVisible(L.window) and L.selectedPage()==L.player and isCursorShowing()
        and not isMTAWindowActive() and not (L.blocked and L.blocked()) and not dyomCameraBusy()
end

local function startStage(portrait)
    local size = crop*sw/feedWidth
    -- Give the model breathing room for hand-held equipment of different lengths.
    P.prepareStage(portrait,{w=size*0.82,h=size*0.82+82},163,false)
    local ped = P.model(portrait,"ped",appearance.model)
    if not ped then return false end
    portrait.started = getTickCount()
    return true
end

addEventHandler("onClientPreRender",root,function(ms)
    showBackground = false
    if not canCapture() then
        V.interrupt()
        return
    end
    if status then return end
    if not capture then
        bg = isElement(bg) and bg or dxCreateScreenSource(backgroundWidth,backgroundHeight)
        feed = isElement(feed) and feed or dxCreateScreenSource(feedWidth,feedHeight)
        if not isElement(bg) or not isElement(feed) then
            status = "unavailable"
            return
        end
        capture = {frames=0}
        return
    end
    if capture.stage then
        local ped = capture.element
        if not capture.styledAt and isElementStreamedIn(ped) then
            if appearance.model==0 then
                for _,item in ipairs(D.clothing(appearance.outfit) or {}) do
                    addPedClothes(ped,item[2],item[3],item[1])
                end
            end
            if appearance.weapon>0 then givePedWeapon(ped,appearance.weapon,1,true) end
            capture.styledAt = capture.frames
        end
        P.drawStage(capture,ms)
        capture.frames = capture.frames+1
    end
end)

addEventHandler("onClientHUDRender",root,function()
    local portrait = capture
    if not portrait then return end
    if not portrait.stage then
        if not dxUpdateScreenSource(bg,true) or not startStage(portrait) then
            status = "unavailable"
            V.interrupt()
        end
        return
    end
    if portrait.frames == 0 then return end
    showBackground = true
    if portrait.styledAt and portrait.frames >= portrait.styledAt+3 and portrait.stage.distance then
        status = dxUpdateScreenSource(feed,true) and "ready" or "unavailable"
        V.interrupt()
    elseif getTickCount()-portrait.started > 450 then
        status = "unavailable"
        V.interrupt()
    end
end)

addEventHandler("onClientRender",root,function()
    if (showBackground or (capture and capture.stage)) and isElement(bg) then dxDrawImage(0,0,sw,sh,bg) end
end,true,"high+2")

function V.draw(x,y,size,postGUI)
    if status == "ready" then
        dxDrawImageSection(x,y,size,size,(feedWidth-crop)/2,(feedHeight-crop)/2,crop,crop,feed,0,0,0,
            tocolor(255,255,255),postGUI)
    else
        local text = status == "unavailable" and "Preview unavailable" or "Loading preview..."
        dxDrawText(text,x,y,x+size,y+size,tocolor(230,232,242),1,"default","center","center",false,false,postGUI)
    end
end

addEventHandler("onClientRestore",root,function(cleared)
    if not cleared then return end
    V.interrupt()
    status = nil
end)
addEventHandler("onClientResourceStop",resourceRoot,function()
    V.interrupt()
    if isElement(bg) then destroyElement(bg) end
    if isElement(feed) then destroyElement(feed) end
end)
