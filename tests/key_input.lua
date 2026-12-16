-- Only a complete, matching answer is sent, and only during the challenge.
dofile("modules/options.lua")
local D=DyomOptions
local row={}
assert(D.apply(D.objective("keyInput"),{inputMode="Type letters",inputLetters="gRoVe"},row))
assert(row.inputLetters=="GROVE" and row.inputKey=="e" and row.showLetters)
for _,bad in ipairs({"","a b","a1","abc!","ABCDEFGHIJKLMNOPQ"}) do
    assert(not D.apply(D.objective("keyInput"),{inputMode="Type letters",inputLetters=bad},{}))
end
assert(not D.apply(D.objective("keyInput"),{inputKey="f5"},{}))
root,resourceRoot,localPlayer={},{},{}
local events,sent,shown={},{}
local blocked=false
local function no() return false end
function addEvent() end
function addEventHandler(event,_,fn) events[event]=fn end
function guiGetScreenSize() return 800,600 end
function getTickCount() return 500 end
function triggerServerEvent(event,_,ticket,value)
    assert(event=="dyom:keyInputDone")
    sent[#sent+1]={ticket,value}
end
function cancelEvent() end
function isChatBoxInputActive() return blocked end
isMTAWindowActive,guiGetInputEnabled,isCursorShowing,isPlayerMapVisible,isPedDead,getElementData,dyomCameraBusy=no,no,no,no,no,no,no
function dxDrawText(text) shown[text]=true end
function tocolor(r) return r end
function dxDrawRectangle(x,y,w,h) assert(x>=0 and y>=0 and x+w<=800 and y+h<=600) end
DyomMenuUI={tr=function(en) return en end}
dofile("client/key_input.lua")
local function press(key)
    events.onClientKey(key,true)
    events.onClientKey(key,false)
end
local function draw() shown={}; events.onClientRender() end
local function challenge(value,letters,reveal)
    events["dyom:keyInput"]({ticket=13,letters=letters,value=value,reveal=reveal})
end
challenge("space")
draw(); assert(shown.SPACE)
press("e"); assert(#sent==0)
blocked=true
press("space"); assert(#sent==0)
blocked=false
press("space"); press("space")
assert(#sent==1 and sent[1][2]=="space")
events["dyom:objective"]()
draw(); assert(not next(shown))
challenge("BOOT",true,true)
draw(); assert(shown.B and shown.O and shown.T)
press("b"); press("x")
draw(); assert(shown["Try again"])
press("b")
events.onClientKey("o",true); events.onClientKey("o",true); events.onClientKey("o",false)
press("t"); assert(#sent==1)
press("b"); press("o"); press("o"); press("t")
assert(#sent==2 and sent[2][2]=="BOOT")
challenge("ABCDEFGHIJKLMNOP",true,false)
draw(); assert(shown["•"] and not shown.A)
for _,name in ipairs({"dyom:objective","dyom:started","dyom:ended","dyom:banner"}) do
    challenge("e"); events[name](); press("e")
    assert(#sent==2)
end
print("Single key, letter sequence, HUD hints, repeat presses, chat and cleanup passed.")
