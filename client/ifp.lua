-- Custom animations (.ifp files of the mission, folder animations/): every file is a new animation block called
-- "ifp:<file name>", chosen like any other in the animation browser. MTA knows such blocks only in the game that
-- loaded them, under a name of its own, so setPedAnimation and getPedAnimation translate here, and animations the
-- server puts on an actor or player ("dyom:anim") are played by every game itself (client/anim_sync.lua).
DyomIfp = {}
local I = DyomIfp
I.PREFIX = "ifp:"
local libraries = {}               -- [file token] = the block's name in MTA (kept for the session)
local editorFiles, runFiles = {}, {}   -- [id] = token: the edited mission's files / the running mission's
local playing = setmetatable({}, {__mode = "k"})   -- [ped] = {block, clip, native names}
local rawSet, rawGet = setPedAnimation, getPedAnimation

function I.custom(block)
    return type(block) == "string" and block:sub(1, 4) == I.PREFIX and block:sub(5):lower() or nil
end

-- the loaded block for "ifp:<id>", or nil while its file is not there
function I.block(block)
    local id = I.custom(block)
    local token = id and (runFiles[id] or editorFiles[id])
    return token and libraries[token] or nil
end

local function load(token, path)
    if libraries[token] then return true end
    local name = "dyom." .. token:sub(-16)
    if not engineLoadIFP(path, name) then return false end
    libraries[token] = name
    return true
end

function setPedAnimation(ped, block, clip, ...)
    if not I.custom(block) then
        if isElement(ped) then playing[ped] = nil end
        return rawSet(ped, block, clip, ...)
    end
    local name = I.block(block)
    if not name then return false end
    -- a custom clip does not replace one that is still blending in
    if rawGet(ped) then rawSet(ped) end
    if not rawSet(ped, name, clip, ...) then return false end
    playing[ped] = {block = block, clip = clip}
    return true
end

-- MTA reports a custom clip under other names: as long as those do not change, it is still ours
function getPedAnimation(ped, ...)
    local state = playing[ped]
    if not state then return rawGet(ped, ...) end
    local block, clip = rawGet(ped, ...)
    if not block then playing[ped] = nil; return block, clip end
    if not state.as then state.as, state.name = block, clip end
    if state.as ~= block or state.name ~= clip then playing[ped] = nil; return block, clip end
    return state.block, state.clip
end

-------------------------------------------------------------------------------
-- the edited mission: its files join the animation lists
-------------------------------------------------------------------------------
function I.catalog(rows)
    for block in pairs(DyomAnimations) do if I.custom(block) then DyomAnimations[block] = nil end end
    editorFiles = {}
    for _, row in ipairs(rows or {}) do
        if not row.error and type(row.clips) == "table" then
            editorFiles[row.id] = row.token
            DyomAnimations[I.PREFIX .. row.id] = row.clips
            DyomMissionAssets.fetch(row.token, function(path)
                if path and not load(row.token, path) then
                    outputChatBox("[DYOM] Could not load the animation file " .. row.name .. ".", 255, 190, 110)
                end
            end)
        end
    end
end

-------------------------------------------------------------------------------
-- the running mission (client/mission_models.lua, once its files are here)
-------------------------------------------------------------------------------
function I.startRun(rows)
    runFiles = {}
    for id, row in pairs(rows or {}) do
        local path = DyomMissionAssets.cached(row.token, "ifp")
        if path and load(row.token, path) then runFiles[id] = row.token
        else outputChatBox("[DYOM] Animation file unavailable: " .. tostring(row.name), 255, 190, 110) end
    end
end

for _, name in ipairs({"dyom:started", "dyom:ended"}) do
    addEvent(name, true)
    addEventHandler(name, resourceRoot, function() runFiles = {} end, true, "high")
end
