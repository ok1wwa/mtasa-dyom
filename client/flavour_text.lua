-- Flavour text: an actor's own dialogue box (Actors tab, "Dialogue box"), apart from the objectives. It fades in
-- over the actor's head when the player comes close and out again when they leave, and is gone for good once the
-- chosen objective has been completed.
DyomFlavour = {FADE_MS = 250, WIDTH = 240}
local F = DyomFlavour
local shown = setmetatable({}, {__mode = "k"})     -- [actor] = {alpha, layout}
local speaking = setmetatable({}, {__mode = "k"})  -- [actor] = tick until its Dialogue objective's line is shown
local active, objective, last = false, 0, 0

for _, name in ipairs({"dyom:started", "dyom:objective", "dyom:ended", "dyom:banner", "dyom:actorDialogue"}) do addEvent(name, true) end
addEventHandler("dyom:started", resourceRoot, function() active, objective = true, 0 end)
addEventHandler("dyom:objective", resourceRoot, function(_, _, index) active, objective = true, tonumber(index) or objective end)
for _, name in ipairs({"dyom:ended", "dyom:banner"}) do
    addEventHandler(name, resourceRoot, function()
        active = false
        shown = setmetatable({}, {__mode = "k"})
    end)
end
addEventHandler("dyom:actorDialogue", resourceRoot, function(actor, _, seconds)
    if isElement(actor) then speaking[actor] = getTickCount() + (tonumber(seconds) or 0) * 1000 end
end)

-- should this actor's box be up now?
function F.visible(ped, data, px, py, pz, now)
    if (data[3] or 0) > 0 and objective > data[3] then return false end
    if isPedDead(ped) or now < (speaking[ped] or 0) or dyomCutsceneActive then return false end
    local x, y, z = getElementPosition(ped)
    return getDistanceBetweenPoints3D(px, py, pz, x, y, z) <= (data[2] or 8)
end

addEventHandler("onClientRender", root, function()
    if not active then return end
    local now = getTickCount()
    local step = math.min(1, math.max(0, now - last) / F.FADE_MS)
    last = now
    local interior, dimension = getElementInterior(localPlayer), getElementDimension(localPlayer)
    local px, py, pz = getElementPosition(localPlayer)
    local cx, cy, cz = getCameraMatrix()
    for _, ped in ipairs(getElementsByType("ped", resourceRoot, true)) do
        local data = getElementData(ped, "dyom:flavour")
        if type(data) == "table" and type(data[1]) == "string"
            and getElementDimension(ped) == dimension and getElementInterior(ped) == interior then
            local state = shown[ped] or {alpha = 0}
            local wanted = F.visible(ped, data, px, py, pz, now)
            state.alpha = math.max(0, math.min(1, state.alpha + (wanted and step or -step)))
            shown[ped] = state
            if state.alpha > 0 then
                local hx, hy, hz = getPedBonePosition(ped, 8)
                if not hx then hx, hy, hz = getElementPosition(ped); hz = hz + 0.7 end
                local sx, sy = getScreenFromWorldPosition(hx, hy, hz + 0.35)
                -- not through walls
                if sx and isLineOfSightClear(cx, cy, cz, hx, hy, hz, true, false, false) then
                    local text = DyomText.clean(data[1])
                    state.layout = DyomText.captionLayout(text, state.layout, F.WIDTH, 130, 1)
                    local box = state.layout
                    local width, bottom = F.WIDTH + 14, sy - 8
                    dxDrawRectangle(sx - width / 2, bottom - box.h - 10, width, box.h + 10, tocolor(15, 13, 22, 215 * state.alpha))
                    DyomText.draw(box.body, sx - F.WIDTH / 2, bottom - box.h - 5, sx + F.WIDTH / 2, bottom - 5,
                        tocolor(255, 255, 255, 255 * state.alpha), box.scale, box.font, "center", "center")
                end
            end
        end
    end
end)
