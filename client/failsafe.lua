-- The failsafe key: hold it to pass an objective that cannot be finished (server/server_failsafe.lua). Holding it is the
-- question "are you sure": letting go early does nothing. The key is in Settings with the other shortcuts.
DyomFailsafe = {HOLD_MS=1500}
local F = DyomFailsafe
local hold,notice,index
local function tr(en,pl) return DyomMenuUI and DyomMenuUI.tr and DyomMenuUI.tr(en,pl) or en end

local texts = {
    passed={"Objective passed. This run pays no reward.","Cel zaliczony. Ta próba nie daje nagrody."},
    host={"Only the host can pass an objective.","Tylko gospodarz może zaliczyć cel."},
    cutscene={"Skip a cutscene with Space.","Scenę pominiesz Spacją."},
    early={"Wait a few seconds before passing this objective.","Odczekaj kilka sekund, zanim zaliczysz ten cel."},
}

for _,name in ipairs({"dyom:failsafe","dyom:objective","dyom:started","dyom:ended","dyom:banner"}) do addEvent(name,true) end
addEventHandler("dyom:objective",resourceRoot,function(_,_,idx) index,hold = tonumber(idx),nil end)
for _,name in ipairs({"dyom:started","dyom:ended","dyom:banner"}) do
    addEventHandler(name,resourceRoot,function() index,hold = nil,nil end)
end
addEventHandler("dyom:failsafe",resourceRoot,function(code)
    if texts[code] then notice = {text=tr(unpack(texts[code])),at=getTickCount()} end
end)

-- called by the shortcut (client/editor.lua)
function F.press(key)
    if not index or dyomCutsceneActive then return end
    hold = {key=key:lower(),at=getTickCount(),index=index}
end

local sw,sh = guiGetScreenSize()
local function box(text,part)
    local scale = math.max(0.8,math.min(sh/1080,2))*1.2
    local w,h = math.max(260,dxGetTextWidth(text,scale,"default-bold")+36),34*scale
    local x,y = (sw-w)/2,sh*0.72
    dxDrawRectangle(x,y,w,h,tocolor(12,15,23,215))
    if part then dxDrawRectangle(x,y+h-4,w*part,4,tocolor(91,130,255)) end
    dxDrawText(text,x,y,x+w,y+h,tocolor(236,240,250),scale,"default-bold","center","center")
end
addEventHandler("onClientRender",root,function()
    local now = getTickCount()
    if hold then
        if not getKeyState(hold.key) or hold.index ~= index or isMTAWindowActive() or isChatBoxInputActive() then hold = nil
        else
            local part = (now-hold.at)/F.HOLD_MS
            if part >= 1 then
                triggerServerEvent("dyom:failsafe",resourceRoot,hold.index)
                hold = nil
            else return box(tr("Hold to pass this objective","Przytrzymaj, aby zaliczyć ten cel"),part) end
        end
    end
    if notice then
        if now-notice.at > 3500 then notice = nil else box(notice.text) end
    end
end)
