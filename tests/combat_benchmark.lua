-- CPU time for the Lua loop only. Use /dyomcombatdebug for real frames, rays and bandwidth.
for _,n in ipairs({20,50,100}) do
    math.randomseed(97)
    local W=dofile("tests/support/combat_world.lua")
    for i=1,n do
        W.ped(i%2==0 and "enemy1" or "enemy2",math.random()*32,math.random()*32,31,"ASSAULT")
    end
    W.wall=function(x,y,z,a,b) return (x<16)~=(a<16) end
    local samples={}
    for i=1,110 do
        if i==11 then W.rays,W.events=0,0 end
        local start=os.clock()
        W.tick()
        if i>10 then samples[#samples+1]=(os.clock()-start)*1000 end
    end
    table.sort(samples)
    assert(W.rays>0)
    print(("%3d NPC  p95 %.3f ms  LOS/tick %.1f  server events %d"):format(n,samples[95],W.rays/100,W.events))
end
