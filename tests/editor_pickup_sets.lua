-- Lua 5.1. Later stages must work for every legal choice of earlier pick-ups.
dofile("modules/options.lua")
local D=DyomOptions
local function collect(ids,n)
    return {type="collectSet",pickups=ids,needed=n}
end
local m={vehicles={},peds={},pickups={},objectives={
    collect("1,2",1),collect("2,3",1),collect("3,1",1),collect("1,2,3",2)
}}
for i=1,3 do m.pickups[i]={spawn=0,hide=3} end
assert(D.checkMission(m),"each pair collected implies at least two of the three")
m.objectives[4].needed=3
assert(not D.checkMission(m))
m.objectives[4]={type="checkpoint",pickups="1,2"}
assert(not D.checkMission(m))
m.objectives[3]=collect("1,2",2)
assert(D.checkMission(m))

-- A future spawn or a protected actor cannot satisfy the first choice.
m.pickups={{spawn=0,hide=1},{spawn=2,hide=0}}
m.objectives={collect("1,2",1),collect("1",1)}
assert(D.checkMission(m))
m.objectives[1].needed=2
assert(not D.checkMission(m))
m.objectives[1].needed=1
m.pickups[2].spawn=0
assert(not D.checkMission(m))
m.peds[1]={group="enemy",behaviour="ASSAULT",vehicle=0,spawn=0,hide=0,survive=1,dropPickup=2}
assert(D.checkMission(m))
m.objectives[1].needed=2
assert(not D.checkMission(m))
print("Overlapping, hidden and delayed pick-up sets passed.")

-- Independent oracle for every pair of earlier requirements on three IDs.
-- All pickups vanish at stage 2, so the last stage depends only on the
-- items the player chose to collect before then.
local choices={}
for _,ids in ipairs({"1","2","3","1,2","1,3","2,3","1,2,3"}) do
    local items=D.ids(ids,3)
    for count=1,#items do
        local choice=collect(ids,count)
        choice.satisfied={}
        for mask=0,7 do
            local total=0
            for _,id in ipairs(items) do total=total+math.floor(mask/2^(id-1))%2 end
            choice.satisfied[mask]=total>=count
        end
        choices[#choices+1]=choice
    end
end
m.peds,m.pickups={},{}
for i=1,3 do m.pickups[i]={spawn=0,hide=2} end
for _,a in ipairs(choices) do
    for _,b in ipairs(choices) do
        for _,c in ipairs(choices) do
            local guaranteed=true
            for mask=0,7 do
                if a.satisfied[mask] and b.satisfied[mask] and not c.satisfied[mask] then guaranteed=false end
            end
            m.objectives={a,b,c}
            assert(D.checkMission(m)==guaranteed)
        end
    end
end
print("All 1,728 three-stage pick-up combinations passed.")
