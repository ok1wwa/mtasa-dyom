-- Run from the repository root with Lua 5.3 (texlua). MTA runs Lua 5.1, which refuses a whole script when one
-- function uses more than 60 upvalues (or a function holds more than 200 locals); Lua 5.3 allows 255 and loads it.
-- This reads the 5.3 bytecode of every script in meta.xml and fails on functions over the 5.1 limits.
if _VERSION ~= "Lua 5.3" then print("Lua 5.1 limit check skipped (needs Lua 5.3 bytecode).") return end
local meta = assert(io.open("meta.xml")):read("*a")
local problems = {}
local function check(path)
    local s = string.dump(assert(loadfile(path)))
    local pos = 1 + 4 + 1 + 1 + 6
    local function u(fmt) local v; v,pos = string.unpack(fmt,s,pos); return v end
    local _,_,_,sizeInteger,sizeNumber = u("B"),u("B"),u("B"),u("B"),u("B")
    pos = pos+sizeInteger+sizeNumber+1
    local function str()
        local n = u("B")
        if n == 0 then return nil end
        if n == 0xFF then n = u("T") end
        local v = s:sub(pos,pos+n-2); pos = pos+n-1; return v
    end
    local function proto()
        str()
        local line = u("i"); u("i"); u("B"); u("B"); u("B")
        local code = u("i"); pos = pos+code*4
        for _ = 1,u("i") do
            local t = u("B")
            if t == 1 then u("B") elseif t == 3 then u("n") elseif t == 0x13 then u("j")
            elseif t == 4 or t == 0x14 then str() end
        end
        local upvalues = u("i"); pos = pos+upvalues*2
        for _ = 1,u("i") do proto() end
        local lines = u("i"); pos = pos+lines*4
        local events = {}
        for _ = 1,u("i") do
            str()
            events[#events+1] = {u("i"),1}; events[#events+1] = {u("i"),-1}
        end
        table.sort(events,function(a,b) if a[1] == b[1] then return a[2] < b[2] end return a[1] < b[1] end)
        local active,most = 0,0
        for _,e in ipairs(events) do active = active+e[2]; most = math.max(most,active) end
        local names = {}
        for _ = 1,u("i") do names[#names+1] = str() end
        if names[1] == "_ENV" then upvalues = upvalues-1 end -- Lua 5.1 has no _ENV upvalue
        if upvalues >= 58 and upvalues <= 60 then
            print(("Note: %s line %d uses %d of 60 upvalues."):format(path,line,upvalues))
        end
        if upvalues > 60 or most > 200 then
            problems[#problems+1] = ("%s: function at line %d has %d upvalues (5.1 limit 60) and %d locals (limit 200)")
                :format(path,line,upvalues,most)
        end
    end
    proto()
end
local count = 0
for path in meta:gmatch('<script src="([^"]+%.lua)"') do
    local ok,err = pcall(check,path)
    if not ok then error(path..": "..tostring(err)) end
    count = count+1
end
assert(#problems == 0,table.concat(problems,"\n"))
print(("Lua 5.1 upvalue and local limits hold in %d scripts."):format(count))
