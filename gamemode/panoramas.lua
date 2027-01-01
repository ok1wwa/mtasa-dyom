-- Two camera locations and a common point of interest, all in exterior coordinates.
local shots = {
    {"Downtown", "Los Santos", 18,30, 0,  1180,-1480,158, 1330,-1575,148, 1530,-1340,83, skyline=true},
    {"Grove Street", "Los Santos", 16,0, 1,  2380,-1680,45, 2440,-1695,33, 2490,-1670,15},
    {"Grove Street cul-de-sac", "Los Santos", 7,15, 0,  2545,-1632,46, 2531,-1707,36, 2492,-1669,16},
    {"Pershing Square", "Los Santos", 17,45, 1,  1430,-1640,54, 1532,-1650,38, 1481,-1772,26},
    {"Santa Maria Beach", "Los Santos", 19,45, 0,  180,-1950,44, 245,-2020,36, 370,-2015,12},
    {"Financial", "San Fierro", 12,0, 1,  -2400,680,188, -2290,565,165, -1960,570,80, skyline=true},
    {"Downtown skyline", "San Fierro", 8,30, 1,  -1435,705,145, -1450,946,124, -1780,880,87, skyline=true},
    {"The Strip", "Las Venturas", 23,0, 10,  2012,995,75, 2012,1120,51, 2020,1470,26},
    {"Caligula's Casino", "Las Venturas", 22,30, 10,  2083,1615,51, 2130,1695,28, 2215,1677,25},
    {"Area 69", "Bone County", 6,30, 17,  155,2042,78, 333,2025,85, 219,1917,20},
    {"The Big Ear", "Bone County", 20,0, 17, -45,1360,146, -90,1430,152, -300,1550,92},
    {"Mount Chiliad", "Whetstone", 5,45, 0, -2350,-1850,603, -2470,-1990,579, -2320,-1550,435},
    {"Palomino Creek", "Red County", 14,0, 4, 2230,-145,95, 2310,-195,78, 2390,55,26},
    {"Verdant Meadows", "Bone County", 17,30, 1,  70,2410,87, 190,2440,68, 420,2520,23}
}
DyomPanorama = {}
local P,cfg = DyomPanorama,DyomConfig
local length = math.max(4000,cfg.panoramaSeconds*1000)
local fade = math.max(1,math.min(length/3,cfg.fadeSeconds*1000))
local saved,shot,started,music
local queue = {}
-- High city cameras can fly through a cloud. Keep the whole skyline (up to
-- 465 units away) in front of the fog, without locking the gameplay timecycle.
local function setSkyline(enabled)
    if enabled and saved.clouds==nil then
        saved.clouds=getCloudsEnabled()
        setCloudsEnabled(false)
        setFarClipDistance(1000)
        setFogDistance(550)
    elseif not enabled and saved.clouds~=nil then
        setCloudsEnabled(saved.clouds)
        saved.clouds=nil
        resetFogDistance()
        resetFarClipDistance()
    end
end

local function advance()
    if #queue==0 then
        for i=1,#shots do table.insert(queue,math.random(1,i),shots[i]) end
        if queue[#queue]==shot then queue[1],queue[#queue]=queue[#queue],queue[1] end
    end
    shot=table.remove(queue)
    started=getTickCount()
    setWeather(shot[5])
    setTime(shot[3],shot[4])
    setSkyline(shot.skyline)
end

function P.open()
    if saved then return end
    local h,m=getTime()
    if DyomView and DyomView.beforeHudSnapshot then DyomView.beforeHudSnapshot() end
    saved={weather=getWeather(),h=h,m=m,duration=getMinuteDuration(),hud={}}
    -- Login and home share one panorama session. Only restore chat on exit.
    saved.chat=isChatVisible()
    if isChatInputBlocked then saved.blocked=isChatInputBlocked() end
    showChat(false,true)
    for _,id in ipairs({"ammo","armour","breath","clock","health","money","weapon","wanted",
        "vehicle_name","area_name","radar","radio","crosshair","help_text","vital_stats"}) do
        saved.hud[id]=isPlayerHudComponentVisible(id)
        setPlayerHudComponentVisible(id,false)
    end
    setMinuteDuration(1000000)
    if cfg.music and fileExists(cfg.music) then
        music=playSound(cfg.music,true)
        if music then setSoundVolume(music,cfg.volume) end
    end
    advance()
end

function P.close()
    if not saved then return end
    for id,on in pairs(saved.hud) do setPlayerHudComponentVisible(id,on) end
    if saved.blocked==nil then showChat(saved.chat)
    else showChat(saved.chat,saved.blocked) end
    setSkyline(false)
    setTime(saved.h,saved.m)
    setWeather(saved.weather)
    setMinuteDuration(saved.duration)
    setCameraTarget(localPlayer)
    if isElement(music) then stopSound(music) end
    saved,music=nil,nil
end

addEventHandler("onClientPreRender",root,function()
    if not saved then return end
    if DyomCoop and DyomCoop.previewing() or DyomWardrobe and DyomWardrobe.active() then return end
    -- Playback owns the camera and environment until the viewer returns.
    if DyomReplay.playing then
        if not saved.suspended then
            setSkyline(false)
            saved.suspended=getTickCount()
            if isElement(music) then setSoundPaused(music,true) end
        end
        return
    elseif saved.suspended then
        started=(started+getTickCount()-saved.suspended)%4294967296
        saved.suspended=nil
        setSkyline(shot.skyline)
        if isElement(music) then setSoundPaused(music,false) end
    end
    local t=(getTickCount()-started)%4294967296
    if t>=length then advance(); t=0 end
    -- MTA's SineCurve returns to the start. A half cosine travels A to B once.
    local u=(1-math.cos(math.pi*t/length))/2
    local x=shot[6]+(shot[9]-shot[6])*u
    local y=shot[7]+(shot[10]-shot[7])*u
    local z=shot[8]+(shot[11]-shot[8])*u
    setCameraMatrix(x,y,z,shot[12],shot[13],shot[14],0,70)
    P.opacity=math.max(0,1-math.min(t,length-t)/fade)
end)

addEventHandler("onClientResourceStop",resourceRoot,P.close)
