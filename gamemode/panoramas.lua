-- Two camera locations and a common point of interest, all in exterior coordinates.
local shots = {
    {"Downtown", "Los Santos", 18,30, 0,  1180,-1480,158, 1330,-1575,148, 1530,-1340,83},
    {"Grove Street", "Los Santos", 16,0, 1,  2380,-1680,45, 2440,-1695,33, 2490,-1670,15},
    {"Santa Maria Beach", "Los Santos", 19,45, 0,  180,-1950,44, 245,-2020,36, 370,-2015,12},
    {"Gant Bridge", "San Fierro", 6,30, 9,  -2420,1340,142, -2490,1500,125, -2680,1630,70},
    {"Financial", "San Fierro", 12,0, 5,  -2400,680,188, -2290,565,165, -1960,570,80},
    {"The Strip", "Las Venturas", 23,0, 10,  2012,995,75, 2012,1120,51, 2020,1470,26},
    {"The Big Ear", "Bone County", 20,0, 17, -45,1360,146, -90,1430,152, -300,1550,92},
    {"Mount Chiliad", "Whetstone", 5,45, 0, -2350,-1850,603, -2470,-1990,579, -2320,-1550,435},
    {"Palomino Creek", "Red County", 14,0, 4, 2230,-145,95, 2310,-195,78, 2390,55,26},
    {"Verdant Meadows", "Bone County", 17,30, 1,  70,2410,87, 190,2440,68, 420,2520,23}
}
DyomPanorama = {}
local P,cfg = DyomPanorama,DyomConfig
local length = math.max(4000,cfg.panoramaSeconds*1000)
local fade = math.max(1,math.min(length/3,cfg.fadeSeconds*1000))
local saved,shot,started,paused,music
local queue = {}
local function advance()
    if #queue==0 then
        for i=1,#shots do table.insert(queue,math.random(1,i),shots[i]) end
        if queue[#queue]==shot then queue[1],queue[#queue]=queue[#queue],queue[1] end
    end
    shot=table.remove(queue)
    started=getTickCount()
    setWeather(shot[5])
    setTime(shot[3],shot[4])
end

function P.open()
    if saved then return end
    local h,m=getTime()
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
    setTime(saved.h,saved.m)
    setWeather(saved.weather)
    setMinuteDuration(saved.duration)
    setCameraTarget(localPlayer)
    if isElement(music) then stopSound(music) end
    saved,paused,music=nil,nil,nil
end

function P.pause()
    if paused then
        started=getTickCount()-paused
        paused=nil
    else
        paused=(getTickCount()-started)%4294967296
    end
end

addEventHandler("onClientPreRender",root,function()
    if not saved then return end
    local t=paused or (getTickCount()-started)%4294967296
    if t>=length then advance(); t=0 end
    -- MTA's SineCurve returns to the start. A half cosine travels A to B once.
    local u=(1-math.cos(math.pi*t/length))/2
    local x=shot[6]+(shot[9]-shot[6])*u
    local y=shot[7]+(shot[10]-shot[7])*u
    local z=shot[8]+(shot[11]-shot[8])*u
    setCameraMatrix(x,y,z,shot[12],shot[13],shot[14],0,70)
    P.opacity=paused and 0 or math.max(0,1-math.min(t,length-t)/fade)
end)

function P.caption()
    return shot[1],shot[2],paused~=nil
end
addEventHandler("onClientResourceStop",resourceRoot,P.close)
