-- A small JSON reader and writer for tests, in the shape MTA's toJSON / fromJSON use ("[ {...} ]" around tables).
local J = {}
local function quote(s)
    return '"'..s:gsub('[%c"\\]',function(c) return ("\\u%04x"):format(c:byte()) end)..'"'
end
local function encode(v)
    if type(v) == "string" then return quote(v) end
    if type(v) == "number" then return v == math.floor(v) and ("%d"):format(v) or ("%.10g"):format(v) end
    if type(v) ~= "table" then return tostring(v) end
    local parts = {}
    if #v > 0 or next(v) == nil then
        for i,item in ipairs(v) do parts[i] = encode(item) end
        return "["..table.concat(parts,",").."]"
    end
    for key,item in pairs(v) do
        if type(item) ~= "function" then parts[#parts+1] = quote(tostring(key))..":"..encode(item) end
    end
    return "{"..table.concat(parts,",").."}"
end
function J.encode(v) return "["..encode(v).."]" end
local escapes = {b="\b",f="\f",n="\n",r="\r",t="\t"}
function J.decode(s)
    local pos = 1
    local value
    local function skip() pos = s:find("%S",pos) or #s+1 end
    local function text()
        local out = {}
        pos = pos+1
        while true do
            local c = s:sub(pos,pos)
            if c == "" then error("string") elseif c == '"' then pos = pos+1; return table.concat(out) end
            if c == "\\" then
                local e = s:sub(pos+1,pos+1)
                if e == "u" then out[#out+1] = utf8.char and utf8.char(tonumber(s:sub(pos+2,pos+5),16)) or "?"; pos = pos+6
                else out[#out+1] = escapes[e] or e; pos = pos+2 end
            else out[#out+1] = c; pos = pos+1 end
        end
    end
    function value()
        skip()
        local c = s:sub(pos,pos)
        if c == '"' then return text() end
        if c == "{" or c == "[" then
            local out,close,i = {},c == "{" and "}" or "]",0
            pos = pos+1; skip()
            if s:sub(pos,pos) == close then pos = pos+1; return out end
            while true do
                local key
                if close == "}" then skip(); key = text(); skip(); assert(s:sub(pos,pos) == ":"); pos = pos+1 else i = i+1; key = i end
                out[key] = value()
                skip()
                local d = s:sub(pos,pos); pos = pos+1
                if d == close then return out end
                assert(d == ",")
            end
        end
        for word,v in pairs({["true"]=true,["false"]=false}) do if s:sub(pos,pos+#word-1) == word then pos = pos+#word; return v end end
        if s:sub(pos,pos+3) == "null" then pos = pos+4; return nil end
        local from,to = s:find("^-?[%d%.eE%+%-]+",pos)
        assert(from,"json"); pos = to+1
        return tonumber(s:sub(from,to))
    end
    local ok,result = pcall(value)
    if not ok then return nil end
    return type(result) == "table" and #result == 1 and s:match("^%s*%[") and result[1] or result
end
return J
