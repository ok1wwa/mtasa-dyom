local R = DyomReplay
-- Joint rotations are local. Pelvis translation is recorded in world coordinates.
local joints={0,1,2,3,4,5,6,7,8,21,22,23,24,25,26,31,32,33,34,35,36,41,42,43,44,51,52,53,54,201,301,302}
local function pack(v)
    return math.max(0,math.min(254,math.floor(v*127+127.5)))
end

-- Store each joint relative to the pelvis in world axes. Separate positions
-- preserve the recorded lean even when GTA evaluates a different idle pose.
local function millimeters(v)
    local n=math.floor(v*1000+32768.5)
    return string.char(math.floor(n/256),n%256)
end

local function offsets(e,x,y,z)
    local result={}
    for i,bone in ipairs(joints) do
        local bx,by,bz=getElementBonePosition(e,bone)
        if bx and (bx-x)^2+(by-y)^2+(bz-z)^2<9 then
            result[i]=millimeters(bx-x)..millimeters(by-y)..millimeters(bz-z)
        else
            result[i]=string.rep(string.char(0),6)
        end
    end
    return table.concat(result)
end

local function read(data,i)
    local a,b,c,d,e,f=data:byte(i,i+5)
    if a==0 then return end
    return (256*a+b-32768)/1000,(256*c+d-32768)/1000,(256*e+f-32768)/1000
end

function R.skeleton(e,frame)
    if not (getElementBoneQuaternion and setElementBoneQuaternion and updateElementRpHAnim) then return false end
    if getElementBonePosition and setElementBonePosition then
        local x,y,z=getElementBonePosition(e,1)
        -- Ignore stale matrices on spawn or teleport.
        if x and (x-frame.x)^2+(y-frame.y)^2+(z-frame.z)^2<4 then
            frame.hipX,frame.hipY,frame.hipZ=x,y,z
            frame.offsets=offsets(e,x,y,z)
        else
            -- A streamed-in remote actor can still have last frame's skeleton.
            -- Use its named animation until the matrices agree with the new origin.
            return false
        end
    end
    local result={}
    for i,bone in ipairs(joints) do
        local x,y,z,w=getElementBoneQuaternion(e,bone)
        result[i]=x and string.char(pack(x),pack(y),pack(z),pack(w)) or string.char(255,0,0,0)
    end
    return table.concat(result)
end

-- Apply after GTA evaluates its base animations, including while paused.
local function apply(e,from,to,k)
    local a,b=from.pose,to.pose or from.pose
    for i,bone in ipairs(joints) do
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

    -- Position writes must follow the hierarchy rebuild. Never accumulate
    -- corrections from a previous crouch, seek, or paused frame.
    if not from.offsets then return end
    if not to.offsets then to=from end
    local x=from.hipX+(to.hipX-from.hipX)*k
    local y=from.hipY+(to.hipY-from.hipY)*k
    local z=from.hipZ+(to.hipZ-from.hipZ)*k
    for i,bone in ipairs(joints) do
        local pos=6*i-5
        local dx,dy,dz=read(from.offsets,pos)
        if dx then
            local tx,ty,tz=read(to.offsets,pos)
            if tx then
                dx,dy,dz=dx+(tx-dx)*k,dy+(ty-dy)*k,dz+(tz-dz)*k
            end
            setElementBonePosition(e,bone,x+dx,y+dy,z+dz)
        end
    end
end

function R.applySkeleton()
    local p=R.playing
    if not p then return end
    for id,pose in pairs(p.poses) do
        local e=p.elements[id]
        if isElement(e) then apply(e,pose.from,pose.to,pose.blend) end
    end
end
