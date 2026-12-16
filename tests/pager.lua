-- Lua 5.1. Drive the client clock without an MTA graphics device.
dofile("modules/options.lua")
dofile("client/textcolors.lua")
local D = DyomOptions
local row = {}
assert(D.apply(D.inspector("pager"),{text="Meet me",subtitleKey="meet"},row))
assert(row.pagerSkin=="Beeper 220" and row.seconds==5 and row.subtitleKey=="meet")
assert(not D.apply(D.objective("pager"),{pagerSkin="../file"},{}))

local events,now,device,line,screen = {},0
root,resourceRoot = {},{}
function addEvent() end
function addEventHandler(event,_,fn) events[event]=fn end
function getTickCount() return now end
function guiGetScreenSize() return 1280,800 end
function dxGetFontHeight() return 16 end
function dxGetTextWidth(text) return #text*12 end
function dxCreateRenderTarget(w,h) screen={w=w,h=h} return screen end
function destroyElement(target) target.destroyed=true end
function dxSetRenderTarget() return true end
function dxSetBlendMode() end
function tocolor(r,g,b,a) return a end
function dxDrawImage(x,y,w,h,image,_,_,_,alpha)
    if type(image)=="string" then device={x=x,alpha=alpha,path=image} end
end
function dxDrawText(text,x) line={text=text,x=x} end
DyomMissionAssets={translate=function(_,translations) return translations.pl end}
dofile("client/pager.lua")
local function frame(time)
    now,device,line=time,nil,nil
    events.onClientRender()
end
local data={duration=5000,text="Meet me",translations={pl="~y~Cześć~n~CJ"}}
for _,skin in ipairs({"Beeper 220","Blue","Sumo Wordman"}) do
    data.skin=skin
    now=0
    events["dyom:pager"](data,0)
    frame(200)
    assert(device.x<0 and device.alpha>0 and device.alpha<255 and not line)
    assert(io.open(device.path)):close()
    frame(600)
    assert(device.x>0 and device.alpha==255 and line.text=="Cześć CJ")
    local first=line.x
    frame(4200)
    assert(line.x<first and line.x<0)
    frame(4800)
    assert(device.x<0 and device.alpha<255)
    frame(5000)
    assert(not device and screen.destroyed)
    events["dyom:pager"](data,4200)
    frame(5000)
    assert(line.x<0)
    events["dyom:objective"]()
    frame(5001)
    assert(not device and screen.destroyed)
end
print("Pager tests passed")
