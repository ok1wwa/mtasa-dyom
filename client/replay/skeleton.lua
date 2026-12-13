local R = DyomReplay
-- Joint rotations are local. Pelvis translation is recorded in world coordinates.
local bones={1,2,3,4,5,21,22,23,24,31,32,33,34,41,42,43,44,51,52,53,54}
-- Position writes affect individual matrices, including the small child bones.
local joints={0,1,2,3,4,5,6,7,8,21,22,23,24,25,26,31,32,33,34,35,36,41,42,43,44,51,52,53,54,201,301,302}
local function pack(v)
    return math.max(0,math.min(254,math.floor(v*127+127.5)))
end

function R.skeleton(e,frame)
    if not (getElementBoneQuaternion and setElementBoneQuaternion and updateElementRpHAnim) then return false end
    if getElementBonePosition and setElementBonePosition then
        local x,y,z=getElementBonePosition(e,1)
        -- Ignore stale matrices on spawn or teleport.
        if x and (x-frame.x)^2+(y-frame.y)^2+(z-frame.z)^2<4 then
            frame.hipX,frame.hipY,frame.hipZ=x,y,z
        end
    end
    local result={}
    for i,bone in ipairs(bones) do
        local x,y,z,w=getElementBoneQuaternion(e,bone)
        result[i]=x and string.char(pack(x),pack(y),pack(z),pack(w)) or string.char(255,0,0,0)
    end
    return table.concat(result)
end

-- Apply after GTA evaluates its base animations, including while paused.
function R.applySkeleton()
    local p=R.playing
    local e=p.elements[1]
    if not isElement(e) or not p.fromPose then return end
    local a,b,k=p.fromPose,p.toPose,p.blend
    for i,bone in ipairs(bones) do
        local pos=4*i-3
        local x,y,z,w=a:byte(pos,pos+3)
        if x~=255 then
            x,y,z,w=x-127,y-127,z-127,w-127
            local u,v,s,t=b:byte(pos,pos+3)
            if u~=255 then
                u,v,s,t=u-127,v-127,s-127,t-127
                -- q and -q represent the same orientation.
                local f=(x*u+y*v+z*s+w*t<0) and -k or k
                x,y,z,w=x*(1-k)+u*f,y*(1-k)+v*f,z*(1-k)+s*f,w*(1-k)+t*f
            end
            local n=math.sqrt(x*x+y*y+z*z+w*w)
            if n>0 then setElementBoneQuaternion(e,bone,x/n,y/n,z/n,w/n) end
        end
    end
    updateElementRpHAnim(e)

    -- Rebuilding the hierarchy discards position edits. Translate the entire
    -- rendered skeleton afterwards, leaving the ped and camera path untouched.
    local from,to=p.fromFrame,p.toFrame
    if not from.hipX then return end
    if not to.hipX then to=from end
    local x,y,z=getElementBonePosition(e,1)
    if not x then return end
    local dx=from.hipX+(to.hipX-from.hipX)*k-x
    local dy=from.hipY+(to.hipY-from.hipY)*k-y
    local dz=from.hipZ+(to.hipZ-from.hipZ)*k-z
    for _,bone in ipairs(joints) do
        local bx,by,bz=getElementBonePosition(e,bone)
        if bx then setElementBonePosition(e,bone,bx+dx,by+dy,bz+dz) end
    end
end
