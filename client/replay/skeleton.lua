local R = DyomReplay
-- Torso, neck, head, arms and legs. Leave root translation to the position track.
local bones={1,2,3,4,5,21,22,23,24,31,32,33,34,41,42,43,44,51,52,53,54}
local function pack(v)
    return math.max(0,math.min(254,math.floor(v*127+127.5)))
end

function R.skeleton(e)
    if not (getElementBoneQuaternion and setElementBoneQuaternion and updateElementRpHAnim) then return false end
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
end
