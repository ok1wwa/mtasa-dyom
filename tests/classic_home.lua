-- Lua 5.1. The classic DYOM look of the main menu and developer tools (gamemode/theme.lua).
local sw,sh=1920,1080
function guiGetScreenSize() return sw,sh end
function tocolor(r,g,b,a) return {r,g,b,a or 255} end
function getCursorPosition() return nil end
function dyomHover() end
function getTickCount() return 0 end
local rects,images,texts={},{},{}
function dxDrawRectangle(x,y,w,h,c) rects[#rects+1]={x=x,y=y,w=w,h=h,c=c} end
function dxDrawImage(...) images[#images+1]={...} end
function dxDrawText(t,x1,y1,x2,y2,c,size,font) texts[#texts+1]={t=t,x1=x1,y1=y1,x2=x2,c=c,font=font} end
function dxDrawLine() end
function dxDrawPrimitive() end
function dxGetTextWidth(t,s) return #t*8*(s or 1) end
function dxGetFontHeight(s) return 16*(s or 1) end
function dxCreateTexture() return nil end
function dxCreateFont() return nil end
function isElement() return false end
function destroyElement() end
utf8=utf8 or {}
utf8.len=utf8.len or string.len
utf8.sub=utf8.sub or string.sub
utf8.upper=utf8.upper or string.upper
local style="modern"
DyomEditorApi={style=function() return style end}
root={}
function addEventHandler() end
dofile("gamemode/theme.lua")
local ui=DyomMenuUI
ui.tr=function(en) return en end
ui.open()
local function reset() rects,images,texts={},{},{} end
local function last(t) for i=#texts,1,-1 do if texts[i].t==t then return texts[i] end end end
local function same(a,b) return a[1]==b[1] and a[2]==b[2] and a[3]==b[3] end
local C=ui.classicColors

-- modern: centred panel
local buttons={}
ui.begin(buttons)
local left=ui.panel(332,300)
assert(math.abs(left-(ui.screenWidth-332)/2)<0.01,"modern panels are centred")
assert(not ui.classic())

-- classic: DYOM's box at the left, the gothic title over it, no textures
style="classic"
reset()
ui.begin(buttons)
left=ui.panel(332,300)
assert(left < ui.screenWidth*0.1,"classic panels sit at the left")
assert(#images==0,"no logo or textures")
local box=rects[1]
assert(box and same(box.c,C.box),"the translucent black box")
local title=last("Dyom")
assert(title and title.font=="diploma","the gothic Dyom title")
-- header: plain white bold
reset(); ui.title("Main Menu",left,100,332)
assert(same(last("Main Menu").c,C.header) and #rects==0,"a white header, no rule")
-- an item is blue text, no bar; under the cursor or selected it is light blue
reset(); ui.button("missions","Play missions",left,150,320,36,"nav")
assert(#rects==0 and #images==0,"no bar behind an item")
assert(same(last("Play missions").c,C.item),"DYOM blue")
reset(); ui.button("missions","Play missions",left,150,320,36,"selectedNav")
assert(same(last("Play missions").c,C.selected),"selected: light blue")
assert(buttons[#buttons][1]=="missions","still clickable")
-- outlined text: four black copies behind it
local copies=0
for _,t in ipairs(texts) do if t.t=="Play missions" then copies=copies+1 end end
assert(copies==5,"outlined text")
-- modern colours stand for classic ones (no dark text on a missing gold bar)
assert(same(ui.color(ui.ink),C.selected) and same(ui.color(ui.gold),C.notice))
assert(same(ui.itemColor(),C.item))
-- check boxes are written out
reset(); ui.checkbox("snow","Snow Mode",left,200,200,34,true,true)
assert(last("[x]  Snow Mode"),"a written check box")
-- the help box, top left
reset(); ui.classicHelp({"Use the mouse to select.","ESC Back"})
assert(rects[1] and rects[1].x < sw*0.1 and rects[1].y < sh*0.1 and last("ESC Back"),"help box at the top left")
-- back follows the box
reset(); ui.begin(buttons); left=ui.panel(332,300); ui.back(400)
local back=last("Back")
assert(back and math.abs((back.x1+back.x2)/2/ui.scale-(left+166)) < 2,"Back sits under the box")
-- and back to modern
style="modern"
reset(); ui.begin(buttons); ui.button("missions","Play missions",10,150,320,36,"selectedNav")
assert(#rects+#images > 0 and last("Play missions"),"modern: button with the original title case")
print("Classic look: left box, gothic title, blue items, outlined text, help box; modern controls restored.")
