-- Run from the repository root. Route editing uses the same draft as the inspector.
dofile("modules/options.lua")
local function noop() end
local function element() return {} end
local buttons,frame,model,status
local visible,cursor=true,true
guiGetScreenSize=function() return 1280,720 end
guiCreateScrollPane=element
guiLabelSetVerticalAlign=noop
guiSetFont,guiLabelSetColor,guiLabelSetHorizontalAlign,guiSetSize,guiBringToFront,guiEditSetMaxLength=noop,noop,noop,noop,noop,noop
function guiCreateWindow() frame={visible=true}; return frame end
function guiCreateButton(x,y,w,h,title) buttons[title]={}; return buttons[title] end
function guiCreateEdit(x,y,w,h,text) model={text=text}; return model end
function guiCreateLabel(x,y,w,h,text)
    if text=="" then status={}; return status end
    return {}
end
function guiGetText(e) return e.text end
function guiSetText(e,text) e.text=text end
function guiSetVisible(e,v) e.visible=v end
function getElementType() return "gui-edit" end
function isElement(e) return e and not e.destroyed end
function destroyElement(e) e.destroyed=true end
function addEventHandler(event,e,fn) e[event]=fn end
function showCursor(v) cursor=v end
DyomLayout={styleWindow=noop,setVisible=function(v) visible=v end}
DyomCarrec={
    info=function(raw)
        assert(raw~="course","Race courses are not generic Carrec recordings")
        return {shots=0,duration=5,frames=20,distance=80}
    end,
    canRecordModel=function(id) return id==411 end,
    summaryWaypoints=function(raw) return "summary-"..raw end
}
local row,changed,added,removed,finished,cancelled,rejected,busy,done
function dyomGhostIsOn() return false end
function dyomRemoveCarrecPreview(key) assert(key==row); removed=removed+1 end
function dyomAddCarrecPreview(key,raw) assert(key==row and row.routeRec==raw); added=added+1 end
function dyomStartVehicleRecord(spec,options,callback)
    assert(spec.model==411 and options.owner==row)
    if busy then return false end
    done=callback
    return true
end
dofile("client/inspector.lua")
local function unchanged()
    assert(row.routeRec=="old" and row.drivePath=="old path" and row.routePoints=="old points")
    assert(added==0 and removed==0 and finished==0)
end
local function apply(values)
    unchanged()
    changed=values
    if rejected then return false,"Bad trailer" end
    for key,value in pairs(values) do row[key]=value end
    return true,nil,function()
        assert(not dyomInspectorOpen(),"Finish runs after closing the form")
        finished=finished+1
    end
end
local function open(move)
    row={model=400,routeRec="old",drivePath="old path",routePoints="old points"}
    added,removed,finished,cancelled=0,0,0,0
    buttons,changed,rejected,busy,done={},nil,false,false,nil
    local fields={{key="model",label="Model",default=400,min=400,max=611},{key="routeRec",hidden=true}}
    dyomOpenInspector("Vehicle",fields,row,apply,nil,function() cancelled=cancelled+1 end,nil,nil,move)
    model.text="411"
end
local function click(name,button) buttons[name].onClientGUIClick(button or "left","up") end
open()
click("Clear")
click("Cancel")
unchanged()
assert(not changed and cancelled==1)
open()
click("Clear","right")
click("Apply changes")
assert(changed.routeRec==nil and removed==0 and row.routeRec=="old")
open()
click("Clear")
rejected=true
click("Apply changes")
unchanged()
assert(changed.routeRec=="" and changed.routePoints=="" and changed.drivePath=="" and dyomInspectorOpen())
rejected=false
click("Apply changes")
assert(row.routeRec=="" and removed==1 and finished==1 and cancelled==0)

-- Move and Workshop both commit the same pending Clear action.
local workshopApply,workshopClose
function dyomOpenVehicleWorkshop(draft,_,submit,close)
    assert(draft.routeRec=="")
    workshopApply,workshopClose=submit,close
    return true
end
open()
click("Clear")
click("Workshop")
workshopClose(false)
unchanged()
assert(frame.visible)
click("Workshop")
rejected=true
assert(not workshopApply({paintjob=1}))
unchanged()
rejected=false
assert(workshopApply({paintjob=1}))
workshopClose(true)
assert(row.routeRec=="" and row.paintjob==1 and removed==1 and finished==1)
local moveDone
open(function(draft,complete)
    assert(draft.routeRec=="")
    moveDone=complete
    return true
end)
click("Clear")
click("Move vehicle")
moveDone(nil)
unchanged()
click("Move vehicle")
moveDone({x=50})
assert(row.routeRec=="" and row.x==50 and removed==1 and finished==1)

open()
click("Record route","right")
assert(not done)
busy=true
click("Record route")
assert(not done and dyomInspectorOpen() and visible and cursor and frame.visible)
busy=false
click("Record route")
assert(not visible and not cursor and not frame.visible)
done(nil)
unchanged()
assert(not changed and visible and cursor and frame.visible and model.text=="411")
rejected=true
click("Record route")
done("take")
unchanged()
assert(changed.routeRec=="take" and status.text=="Bad trailer" and frame.visible and dyomInspectorOpen())
click("Cancel")
assert(cancelled==1)
open()
click("Record route")
done("saved")
assert(row.model==411 and row.routeRec=="saved" and row.drivePath=="summary-saved" and row.routePoints=="")
assert(finished==1 and added==1 and removed==0 and cancelled==0 and visible and cursor)
open()
click("Record route")
dyomCloseInspector()
buttons={}
dyomOpenInspector("Race",{{key="routeRec",hidden=true}},{type="race",routeRec="course"},noop)
assert(not buttons["Record route"] and not buttons.Clear and not buttons["Ghost Preview"])
done("stale")
unchanged()
assert(not changed and dyomInspectorOpen() and cancelled==1)
dyomCloseInspector()
print("Inspector route drafts, recording rollback and race controls passed.")
