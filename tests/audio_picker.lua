-- Exercise the shared audio picker with the real URL normalizer.
resourceRoot={}
local function noop() end
addEvent,triggerEvent,triggerServerEvent=noop,noop,noop
function addEventHandler(name,target,fn) target[name]=fn end
DyomLayout={styleWindow=noop}
local buttons,edit,status
function guiGetScreenSize() return 1280,720 end
function guiCreateWindow() buttons={}; return {} end
function guiCreateButton(_,_,_,_,text)
    local b={text=text}
    buttons[text]=b
    return b
end
function guiCreateEdit(_,_,_,_,text) edit={text=text}; return edit end
function guiCreateMemo() status={}; return status end
function guiCreateLabel() return {} end
guiCreateProgressBar,guiCreateGridList=guiCreateLabel,guiCreateLabel
guiGridListSetSortingEnabled,guiGridListAddColumn,guiMemoSetReadOnly=noop,noop,noop
guiGridListClear,guiGridListSetItemText,guiGridListSetSelectedItem=noop,noop,noop
function guiGridListAddRow() return 0 end
function guiGridListGetSelectedItem() return 0 end
guiSetPosition,guiSetSize,guiSetEnabled,guiBringToFront=noop,noop,noop,noop
guiEditSetReadOnly,guiEditSetMaxLength,destroyElement=noop,noop,noop
function guiSetVisible(control,value) control.visible=value end
function guiSetText(control,value) control.text=value end
function guiGetText(control) return control.text end
local playing,selected
DyomMusic={stop=function() playing=nil end,isPreviewing=function() return playing~=nil end,
    preview=function(url,_,report) playing=url; report(url and "playing" or "stopped") end}
dofile("modules/options.lua")
dofile("client/mission_package_editor.lua")
local E=DyomMissionPackageEditor
local function choose(url) selected=url end
local function click(name) buttons[name].onClientGUIClick("left") end
assert(E.open(nil,choose) and edit.visible)
for _,value in ipairs({"","audio:test.wav","file:///bad","https://youtube.com/playlist?list=x"}) do
    edit.text=value
    click("Preview / stop")
    click("Use selected")
    assert(not playing and not selected and E.isOpen())
end
edit.text=" https://www.dropbox.com/s/test/song.mp3?dl=0&key=test "
click("Preview / stop")
local url="https://www.dropbox.com/s/test/song.mp3?key=test&dl=1"
assert(playing==url and DyomOptions.musicUrl(url)==url)
click("Preview / stop")
assert(not playing)
click("Use selected")
assert(selected==url and not E.isOpen())
E.setMission("m","m")
assert(E.open(nil,choose,nil,selected) and edit.visible and edit.text==url)
click("Preview / stop")
resourceRoot["dyom:missionPackageCatalog"]("m",{{id="a.ogg",name="A",size=500}},{})
assert(status.text=="playing")
edit.onClientGUIChanged()
assert(not playing)
click("Mission files")
assert(not edit.visible)
click("Use selected")
assert(selected=="audio:a.ogg")
assert(E.open(nil,choose,nil,selected) and not edit.visible)
click("From URL")
edit.text="https://example.org/dialogue.ogg"
click("Preview / stop")
click("Close")
assert(not playing and selected=="audio:a.ogg")
print("Audio picker passed.")
