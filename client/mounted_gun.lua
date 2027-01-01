-- Mounted gunner: the server glues the (invisible) player to the vehicle. The camera is the normal game camera, the
-- player always aims so the game's crosshair is shown, and the weapon model is hidden. Movement and weapon
-- switching are blocked.
local state
dyomGunnerActive = false
local HUD = {"ammo","armour","breath","clock","health","money","radar","vehicle_name","area_name","weapon","wanted"}
local BLOCKED = {"forwards","backwards","left","right","jump","sprint","enter_exit","crouch","walk","next_weapon","previous_weapon","change_camera"}

-- weapon id -> model id of the weapon the character holds
local WEAPON_MODELS = {[1]=331,[2]=333,[3]=334,[4]=335,[5]=336,[6]=337,[7]=338,[8]=339,[9]=341,[22]=346,[23]=347,[24]=348,
    [25]=349,[26]=350,[27]=351,[28]=352,[29]=353,[31]=356,[32]=372,[33]=357,[34]=358,[35]=359,[36]=360,[37]=361,
    [38]=362,[16]=342,[17]=343,[18]=344,[39]=363,[41]=365,[42]=366,[43]=367}

-- AK (355) stays visible, including the hand prop in mission_weapons.lua.
-- The held weapon is hidden by replacing its model with an empty one (client/invisible.dff) while mounted.
-- Other weapons of the same model look empty too during that time.
local function restoreWeaponModel(model)
    if model then pcall(engineRestoreModel,model) end
end

local function hideWeaponModel()
    local model = WEAPON_MODELS[getPedWeapon(localPlayer)]
    if model == state.triedModel then return end
    state.triedModel = model
    restoreWeaponModel(state.hiddenModel)
    state.hiddenModel = nil
    if not model then return end
    if not isElement(state.dff) then state.dff = engineLoadDFF("client/invisible.dff") end
    if isElement(state.dff) and engineReplaceModel(state.dff,model) then state.hiddenModel = model end
end

local function stop()
    if not state then return end
    local previous = state
    state = nil
    dyomGunnerActive = false
    for component,visible in pairs(previous.hud or {}) do setPlayerHudComponentVisible(component,visible) end
    restoreWeaponModel(previous.hiddenModel)
    if isElement(previous.dff) then destroyElement(previous.dff) end
    for _,control in ipairs(BLOCKED) do toggleControl(control,true) end
    setPedControlState(localPlayer,"aim_weapon",false)
    setPedControlState(localPlayer,"fire",false)
    setCameraTarget(localPlayer)
end

local function start(vehicle)
    stop()
    if not isElement(vehicle) then return end
    if DyomView and DyomView.beforeHudSnapshot then DyomView.beforeHudSnapshot() end
    state = {vehicle=vehicle,hud={}}
    -- the game's HUD and the mission HUD are hidden while mounted; the crosshair stays
    dyomGunnerActive = true
    for _,component in ipairs(HUD) do
        state.hud[component] = isPlayerHudComponentVisible(component)
        setPlayerHudComponentVisible(component,false)
    end
    for _,control in ipairs(BLOCKED) do toggleControl(control,false) end
    setCameraTarget(localPlayer)
    setPlayerHudComponentVisible("crosshair",true)
end

addEvent("dyom:gunner",true)
addEventHandler("dyom:gunner",resourceRoot,function(...)
    local ok,err = pcall(start,...)
    if not ok then
        stop()
        outputChatBox("[Mounted gunner] could not start: "..tostring(err),255,120,120)
    end
end)

addEvent("dyom:gunnerEnd",true)
addEventHandler("dyom:gunnerEnd",resourceRoot,stop)
for _,name in ipairs({"dyom:ended","dyom:banner"}) do addEventHandler(name,resourceRoot,stop) end

local reported
addEventHandler("onClientPreRender",root,function()
    if not state then return end
    local ok,err = pcall(function()
        if not isElement(state.vehicle) or isPedDead(localPlayer) then return stop() end
        setPedControlState(localPlayer,"aim_weapon",true)
        hideWeaponModel()
    end)
    if not ok and not reported then
        reported = true
        outputChatBox("[Mounted gunner] "..tostring(err),255,120,120)
    end
end)

addEventHandler("onClientResourceStop",resourceRoot,stop)
