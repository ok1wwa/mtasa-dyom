-- Lua 5.1. DYOM Legacy online browser: the website's list pages (names only) and downloading a chosen mission,
-- by the server and (no internet on the server) by the player's game. No live website: pages are made up.
dofile("modules/dyom_site.lua")
local S=DyomSite

-- 1. the parser: mission links, names (text over an image link), entities, page links
local html=[[
<html><body><a href="https://dyom.gtagames.nl/">Home</a> <a href="/list?sort=year&amp;y=2025">2025</a>
<table>
<tr><td><a href="https://dyom.gtagames.nl/show/89378"><img src="t.png"></a></td>
    <td><a href="https://dyom.gtagames.nl/show/89378"><b>Grove &amp; Street</b> Story</a></td><td>by X</td></tr>
<tr><td><a href='/show/89377' title="Heist"><img src="u.png"></a></td></tr>
<tr><td><a class="m" href="show/89376">  Tom&#39;s   Revenge
</a></td></tr>
</table>
<a href="https://dyom.gtagames.nl/list/2">2</a> <a href="https://dyom.gtagames.nl/list/3">3</a>
<a href="https://dyom.gtagames.nl/list/1520">1520</a> <a href="https://dyom.gtagames.nl/list/2">Next</a>
</body></html>]]
local rows=S.missions(html)
assert(#rows==3,"three missions, each once")
assert(rows[1].id==89378 and rows[1].name=="Grove & Street Story","text link wins over the image link: "..rows[1].name)
assert(rows[2].id==89377 and rows[2].name=="Heist","the title of an image-only link")
assert(rows[3].name=="Tom's Revenge")
local template,pages=S.pages(html)
assert(template=="list/%d" and pages==1520,"page links: "..tostring(template).." "..tostring(pages))
assert(S.pagePath(template,1)=="list" and S.pagePath(template,7)=="list/7")
local q=S.pages('<a href="list?page=2&amp;s=d">2</a><a href="list?page=3&amp;s=d">3</a><a href="list?page=99&amp;s=d">99</a>')
assert(q=="list?page=%d&s=d" and S.pagePath(q,5)=="list?page=5&s=d")
assert(not S.pages("<p>no links</p>"))
assert(S.missions("<a href='show/5'></a>")[1].name=="Mission #5","a link without any text")
assert(S.isMissionFile(string.rep("x",100)) and not S.isMissionFile("<html>"..string.rep("x",100)))

-- search forms: the site's own search is learned from its form (not a login form)
local form=S.searchForm([[<form action="/login" method="post"><input name="user"><input type="password" name="pw"></form>
<form action="https://dyom.gtagames.nl/search" method="get"><input type="hidden" name="t" value="m"><input type="text" name="q"></form>]])
assert(form and form.path=="search" and form.field=="q" and form.method=="GET" and form.extra=="t=m")
assert(S.searchRequest(form,"Grove & co")=="search?t=m&q=Grove+%26+co")
local post=S.searchForm('<form method="POST" action="list"><input name="name"></form>')
local path,body=S.searchRequest(post,"heist")
assert(path=="list" and body=="name=heist")
assert(not S.searchForm('<form action="/login"><input name="u"><input type="password" name="p"></form>'),"no login forms")
assert(not S.searchForm('<form action="https://google.com/search"><input name="q"></form>'),"no other websites")
assert(S.searchForm('<form><input name="q"></form>').path=="list","no action: the list page")
assert(S.searchForm('<form action="//dyom.gtagames.nl/search"><input name="q"></form>').path=="search")
assert(#S.filter({{{id=1,name="Grove Street"},{id=2,name="Heist"}},{{id=1,name="Grove Street"},{id=3,name="grove park"}}},"grove")==2)
assert(select(2,S.searchKey("  Grove\n  ")) =="s:grove" and not S.searchKey("   "))

-- 2. the server reads the pages and plays the chosen mission
local events,_,timers=dofile("tests/support/coop_server.lua")
localPlayer,source={name="Host"},resourceRoot
client=localPlayer
local serverDownload,allowed=true,true
local fetches,upload={},nil
local got
function pathListDir() return {} end
function hasObjectPermissionTo() return serverDownload end
function outputServerLog() end
function isBrowserDomainBlocked() return not allowed end
function requestBrowserDomains(_,_,cb) cb(true) end
function fetchRemote(url,options,callback) fetches[#fetches+1]={url=url,queue=options.queueName,cb=callback}; return true end
function encodeString(_,b) return b end
function decodeString(_,b) return b end
function triggerLatentServerEvent(name,_,_,_,id,data) upload=function() events[name](id,data) end; return true end
function triggerServerEvent(name,_,...) events[name](...); return true end
function triggerClientEvent(target,name,_,...)
    if name~="dyom:legacyRandomStatus" then assert(target==client) end
    events[name](...)
    return true
end
function triggerEvent(name,_,...) events[name](...) end
DyomMenuUI={tr=function(en) return en end}
function DyomLegacy.inUse() return false end
local convertible=true
function DyomLegacy.convert(data,key) if not convertible then return nil,"bad" end return {name="Chosen "..key},nil,{skipped={}} end
function DyomLegacy.remember() end
function DyomLegacy.forget() end
function DyomPackages.write() return true end
function DyomCore.startForLobby(p,m) DyomCore.running[p]=m; events["dyom:started"]() end
dofile("server/server_data.lua")
dofile("server/server_legacy_random.lua")
dofile("client/legacy_random.lua")
addEventHandler("dyom:legacyOnlineRows",resourceRoot,function(page,list,count,err) got={page=page,rows=list,pages=count,err=err} end)
local function take(queue)
    for i,f in ipairs(fetches) do if f.queue==queue then return table.remove(fetches,i) end end
end
local ok={success=true}

events["dyom:legacyOnlineList"](1)
local f=take("dyomOnlineList")
assert(f and f.url=="https://dyom.gtagames.nl/list")
f.cb(html,ok)
assert(got.page==1 and #got.rows==3 and got.pages==1520 and not got.err)
-- page 2 uses the learned link pattern; page 1 comes from the cache
events["dyom:legacyOnlineList"](2)
f=take("dyomOnlineList")
assert(f.url=="https://dyom.gtagames.nl/list/2")
f.cb('<a href="show/100">Second page</a>',ok)
assert(got.page==2 and got.rows[1].name=="Second page")
got=nil
events["dyom:legacyOnlineList"](1)
assert(got and got.page==1 and #fetches==0,"cached")

-- choose a mission: the server downloads exactly that one and plays it
events["dyom:legacyOnlinePlay"](89377)
f=take("dyomRandom")
assert(f.url:find("download/89377?slot=1",1,true))
assert(DyomRandom.loading)
f.cb(string.rep("x",100),ok)
assert(DyomCore.running[client].name=="Chosen random_89377" and not DyomRandom.loading)
DyomCore.running[client]=nil
-- a deleted one: a message, and no random mission instead
events["dyom:legacyOnlinePlay"](5)
take("dyomRandom").cb("<html>gone</html>",ok)
assert(not DyomCore.running[client] and DyomRandom.message:find("could not be loaded"))

-- 3. no internet on the server: the player's game reads the page and downloads the mission
serverDownload=false
got=nil
events["dyom:legacyOnlineList"](3)
f=take("dyomOnlineListClient")
assert(f and f.url=="https://dyom.gtagames.nl/list/3")
f.cb('<a href="show/42">From your game</a>',ok)
assert(got.page==3 and got.rows[1].id==42)
events["dyom:legacyOnlinePlay"](42)
f=take("dyomRandomClient")
assert(f.url:find("download/42?slot=1",1,true))
f.cb(string.rep("y",100),ok)
upload()
assert(DyomCore.running[client].name=="Chosen random_42")
DyomCore.running[client]=nil
-- the game cannot download it: a message, no random mission instead
events["dyom:legacyOnlinePlay"](43)
take("dyomRandomClient").cb("<html>",ok)
assert(not DyomCore.running[client] and DyomRandom.message:find("could not be loaded"))
-- not convertible: also a message
events["dyom:legacyOnlinePlay"](44)
convertible=false
take("dyomRandomClient").cb(string.rep("z",100),ok)
upload()
assert(not DyomCore.running[client] and DyomRandom.message:find("could not be loaded"))
-- 4. search by name. The website's page 1 had no search form: the names read so far are searched
serverDownload=true
got=nil
events["dyom:legacyOnlineSearch"]("  second ")
assert(got.page=="s:second" and #got.rows==1 and got.rows[1].name=="Second page" and got.err=="local")
-- with a search form on the website, the website searches
DyomLegacy._readList(1,html..'<form action="/search"><input name="q"></form>')
events["dyom:legacyOnlineSearch"]("Grove")
f=take("dyomOnlineSearch")
assert(f and f.url=="https://dyom.gtagames.nl/search?q=Grove")
f.cb('<a href="show/77">Grove Street Kings</a>',ok)
assert(got.page=="s:grove" and got.rows[1].id==77 and not got.err)
got=nil
events["dyom:legacyOnlineSearch"]("grove")
assert(got and got.rows[1].id==77 and #fetches==0,"cached")
-- no internet on the server: the player's game searches (a POST form is posted)
DyomLegacy._readList(1,html..'<form method="post" action="find"><input name="title"></form>')
serverDownload=false
events["dyom:legacyOnlineSearch"]("Heist")
f=take("dyomOnlineListClient")
assert(f and f.url=="https://dyom.gtagames.nl/find")
f.cb('<a href="show/88">Big Heist</a>',ok)
assert(got.page=="s:heist" and got.rows[1].name=="Big Heist")
print("Online browser: names from the website pages, page links learned, chosen missions downloaded and played.")
