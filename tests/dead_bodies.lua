-- Run from the repository root. MTA builds a dead ped that comes back into view standing; it stays out of sight until it lies down.
local handlers,timers={},{}
root,resourceRoot,localPlayer={},{},{}
function addEvent() end
function addEventHandler(name,_,fn) handlers[name]=handlers[name] or {}; table.insert(handlers[name],fn) end
function setTimer(fn) local t={fn=fn}; timers[#timers+1]=t; return t end
function isTimer(t) return t~=nil and not t.gone end
function killTimer(t) t.gone=true end
function isElement(e) return not e.gone end
function getElementType() return "ped" end
function getElementDimension(e) return e.dim end
function getElementHealth(e) return e.health end
function isPedDead(e) return e.dead==true end
function getElementAlpha(e) return e.alpha end
function setElementAlpha(e,a) e.alpha=a end
function getElementData() return false end
dofile("client/anim_sync.lua")
local function streamIn(e) source=e; for _,fn in ipairs(handlers.onClientElementStreamIn) do fn() end; return timers[#timers] end
local alive,body,outside={dim=5,health=80,alpha=255},{dim=5,health=0,dead=true,alpha=200},{dim=0,health=0,dead=true,alpha=255}
streamIn(alive); assert(alive.alpha==255)
streamIn(outside); assert(outside.alpha==255)
local first=streamIn(body); assert(body.alpha==0)
local second=streamIn(body); assert(body.alpha==0 and first.gone,"streaming in twice keeps the real alpha")
second.fn(); assert(body.alpha==200)
print("Bodies that come back into view stay down passed.")
