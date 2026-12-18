-- Lua 5.1. Exercise both picture delivery paths without MTA.
dofile("modules/options.lua")
local events,now,browser={},0
local data="GIF89a\4\0\3\0\240\0\0\255\0\0\0\0\0!\255\11NETSCAPE2.0\3\1\0\0\0"
    .."!\249\4\0\20\0\0\0,\0\0\0\0\4\0\3\0\0\2\3\132\143V\0"
    .."!\249\4\0\20\0\0\0,\0\0\0\0\4\0\3\0\128\0\0\255\0\0\0\2\3\132\143V\0;"
local encoded="R0lGODlhBAADAPAAAP8AAAAAACH/C05FVFNDQVBFMi4wAwEAAAAh+QQAFAAAACwAAAAABAADAAACA4SPVgAh+QQAFAAAACwAAAAABAADAIAAAP8AAAACA4SPVgA7"
function addEvent() end
function addEventHandler(name,element,fn) events[name]=fn end
function addCommandHandler() end
function guiGetScreenSize() return 800,600 end
function getTickCount() return now end
function encodeString(fmt,bytes) assert(fmt=="base64" and bytes==data); return encoded end
function decodeString(fmt,bytes) assert(bytes==encoded); return data end
function isElement(e) return e and not e.dead end
function destroyElement(e) assert(isElement(e)); e.dead=true end
function createBrowser(w,h,localOnly,transparent)
    assert(w==4 and h==3 and localOnly and transparent)
    browser={}
    return browser
end
function loadBrowserURL(b,url) assert(b==browser and url=="http://mta/local/client/ui/gif.html") end
function executeBrowserJavascript(b,js)
    assert(b==browser and js=="document.images[0].src='data:image/gif;base64,"..encoded.."'")
end
function triggerServerEvent(name) assert(name=="dyom:pictureReady") end
function tocolor() end
function dxDrawImage(x,y,w,h,texture) assert(texture==browser and w==400 and h==300) end
dofile("tests/support/session.lua")
dofile("server/server_data.lua")
dofile("server/server_pictures.lua")
assert(DyomPictures.isPicture(data) and DyomPictures.isPicture(data:gsub("89a","87a")))
assert(not DyomPictures.isPicture("GIF89a") and not DyomPictures.isPicture("GIF89a\0\0"..data))
dofile("client/pictures.lua")
events["dyom:picture"]("url","sending",{size=50,seconds=1})
assert(not browser)
events["dyom:picturePreload"]("url",encoded)
events.onClientBrowserCreated()
events.onClientBrowserDocumentReady()
events.onClientRender()
now=1000
events.onClientRender()
assert(browser.dead)
DyomMissionAssets={fetch=function(token,cb) cb("cache.gif") end}
function fileOpen(path) assert(path=="cache.gif"); return {} end
function fileGetSize() return #data end
function fileRead() return data end
function fileClose() end
events["dyom:picture"]("token","local",{size=50})
assert(isElement(browser))
events.onClientRender()
events["dyom:ended"]()
assert(browser.dead)
print("GIF validation, preload, display, local assets and cleanup passed.")
