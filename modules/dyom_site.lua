-- Reading the mission list pages of the DYOM website (dyom.gtagames.nl), for the online browser of DYOM Legacy.
-- Shared: the server reads the pages itself; a server without internet access lets the player's game read them and
-- the same parser runs there.
--
-- The website's HTML is not documented and may change, so the parser only relies on what Rainbomizer's DYOM
-- randomizer relies on: every mission is linked as ".../show/<id>", and the list has numbered page links. The
-- format of those page links is learned from the first page (whatever the URL looks like, the page number is the
-- part that changes), so "list/2", "list?page=2" or "list_d/2/..." all work.
DyomSite = {}
local S = DyomSite

S.DOMAIN = "dyom.gtagames.nl"
S.LIST = "list"            -- the first page of the newest missions
S.MAX_NAME = 60

local entities = {amp="&", lt="<", gt=">", quot='"', apos="'", nbsp=" "}

local function decode(text)
    text = text:gsub("&#[xX](%x+);", function(h)
        local n = tonumber(h, 16)
        return n and n < 128 and string.char(n) or "?"
    end)
    text = text:gsub("&#(%d+);", function(d)
        local n = tonumber(d)
        return n and n < 128 and string.char(n) or "?"
    end)
    return (text:gsub("&(%a+);", function(name) return entities[name:lower()] or "" end))
end

-- the visible text of a piece of HTML, on one line
function S.text(html)
    local text = (html or ""):gsub("<[^>]*>", " ")
    text = decode(text):gsub("[%c]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$")
    if #text > S.MAX_NAME then text = text:sub(1, S.MAX_NAME - 3) .. "..." end
    return text
end

-- the missions linked on a list page, in page order: { {id=, name=}, ... }
function S.missions(html)
    local rows, byId = {}, {}
    if type(html) ~= "string" then return rows end
    for attrs, inner in html:gmatch("<[aA]%s([^>]-)>(.-)</[aA]>") do
        local id = attrs:match("href%s*=%s*[\"']?[^\"'>%s]-show/(%d+)")
        if id then
            local name = S.text(inner)
            if name == "" then name = S.text(attrs:match("title%s*=%s*\"([^\"]*)\"") or "") end
            local row = byId[id]
            if not row then
                row = {id = tonumber(id), name = name}
                byId[id] = row
                rows[#rows + 1] = row
            elseif #name > #row.name then
                row.name = name   -- an image link and a text link: keep the text
            end
        end
    end
    for _, row in ipairs(rows) do
        if row.name == "" then row.name = "Mission #" .. row.id end
    end
    return rows
end

-- the page links of a list page: returns the path template (with %d for the page number) and the last page
-- number, or nil when the page has no numbered page links. Pagination shows several page numbers with the same
-- link pattern, so the pattern seen with the most different numbers wins (not a lone "...2025" in some link).
function S.pages(html)
    if type(html) ~= "string" then return nil end
    local seen = {}   -- [template] = {count = distinct numbers, max = highest, numbers = {}}
    for href in html:gmatch("href%s*=%s*[\"']([^\"']+)[\"']") do
        href = decode(href)
        local path = href:gsub("^https?://[^/]+/", ""):gsub("^/", "")
        if path:find("list", 1, true) and not path:find("show/", 1, true) then
            local before, number, after = path:match("^(.*%D)(%d+)(%D*)$")
            number = tonumber(number)
            if number and number >= 1 and number < 100000 then
                local template = before:gsub("%%", "%%%%") .. "%d" .. after:gsub("%%", "%%%%")
                local entry = seen[template]
                if not entry then entry = {count = 0, max = 0, numbers = {}}; seen[template] = entry end
                if not entry.numbers[number] then
                    entry.numbers[number] = true
                    entry.count = entry.count + 1
                    entry.max = math.max(entry.max, number)
                end
            end
        end
    end
    local template, best
    for t, entry in pairs(seen) do
        if not best or entry.count > best.count or (entry.count == best.count and entry.max > best.max) then
            template, best = t, entry
        end
    end
    return template, best and best.max
end

-- The website's mission search, learned from the search form on a list page (its address, method and the name of
-- its text field), like the page links: { path=, field=, method="GET"/"POST", extra="a=b&..." } or nil.
local SEARCHY = {q=true, s=true, search=true, query=true, name=true, title=true, keyword=true, keywords=true, term=true}
local function attr(tag, name)
    return tag:match(name .. "%s*=%s*\"([^\"]*)\"") or tag:match(name .. "%s*=%s*'([^']*)'")
        or tag:match(name .. "%s*=%s*([^%s>]+)")
end
function S.searchForm(html)
    if type(html) ~= "string" then return nil end
    local best, bestScore
    for open, body in html:gmatch("<[fF][oO][rR][mM]([^>]*)>(.-)</[fF][oO][rR][mM]>") do
        local action = decode(attr(open, "action") or "")
        local method = (attr(open, "method") or "get"):upper()
        local field, extra, score = nil, {}, 0
        for input in body:gmatch("<[iI][nN][pP][uU][tT]([^>]*)>") do
            local kind = (attr(input, "type") or "text"):lower()
            local name = attr(input, "name")
            if name and (kind == "text" or kind == "search") and not field then
                field = name
                if SEARCHY[name:lower()] then score = score + 2 end
            elseif name and kind == "hidden" then
                extra[#extra + 1] = name .. "=" .. (attr(input, "value") or "")
            elseif kind == "password" then
                score = score - 10   -- a login form
            end
        end
        if field then
            local host = action:match("^%a+://([^/:]+)") or action:match("^//([^/:]+)")
            local path = action:gsub("^https?://[^/]+/?", ""):gsub("^//[^/]+/?", ""):gsub("^/", "")
            if path == "" then path = S.LIST end   -- no action: the list page itself
            if host and host:lower() ~= S.DOMAIN and host:lower() ~= "www." .. S.DOMAIN then path = nil end   -- another website
            if path and path:find("^%a+:") then path = nil end
            if path then
                if path:lower():find("search", 1, true) or open:lower():find("search", 1, true) then score = score + 3 end
                if not bestScore or score > bestScore then
                    best, bestScore = {path = path, field = field, method = method == "POST" and "POST" or "GET",
                        extra = table.concat(extra, "&")}, score
                end
            end
        end
    end
    if best and bestScore >= 0 then return best end
end

local function encode(text)
    return (tostring(text):gsub("[^%w%-_%.~ ]", function(c) return ("%%%02X"):format(c:byte()) end):gsub(" ", "+"))
end

-- the request for a search: path (with the query for GET) and the body for POST
function S.searchRequest(form, query)
    local params = form.field .. "=" .. encode(query)
    if form.extra and form.extra ~= "" then params = form.extra .. "&" .. params end
    if form.method == "POST" then return form.path, params end
    return form.path .. (form.path:find("?", 1, true) and "&" or "?") .. params, nil
end

-- the missions of loaded pages whose names contain every word of the query (when the website has no search)
function S.filter(pages, query)
    local words = {}
    for word in tostring(query):lower():gmatch("%S+") do words[#words + 1] = word end
    local out, seen = {}, {}
    for _, rows in ipairs(pages) do
        for _, row in ipairs(rows) do
            local name = row.name:lower()
            local ok = not seen[row.id]
            for _, word in ipairs(words) do
                if not name:find(word, 1, true) then ok = false; break end
            end
            if ok then seen[row.id] = true; out[#out + 1] = row end
        end
    end
    return out
end

-- a search as sent: one line, trimmed, at most 40 bytes; and the key its results come back under
function S.searchKey(query)
    if type(query) ~= "string" then return nil end
    query = query:gsub("%c", " "):match("^%s*(.-)%s*$"):sub(1, 40)
    if query == "" then return nil end
    return query, "s:" .. query:lower()
end

-- the path of list page n (1 = the first page, whatever the template)
function S.pagePath(template, n)
    n = math.max(1, math.floor(tonumber(n) or 1))
    if n == 1 or not template then return S.LIST end
    return template:format(n)
end

-- a downloaded file is a DYOM mission, not a web page (deleted missions answer with a page)
function S.isMissionFile(data)
    return type(data) == "string" and #data >= 64 and #data <= 2 * 1024 * 1024 and data:sub(1, 1) ~= "<"
        and not data:find("<html", 1, true)
end
