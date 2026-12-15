-- Drive the actual menu callbacks, including focus, masked fields and camera cleanup.
local function exercise(width,height,lang)
    root,resourceRoot,localPlayer={},{},{}
    DyomHome=nil
    local text,edits,events,files,sent={},{},{},{},{}
    local now,weather,hour,minute,duration=0,3,14,25,1000
    local camera,chat,mode,cursor=nil,true,"no_binds_when_editing",false
    local function noop() end
    addCommandHandler,cancelEvent=noop,noop
    local function no() return false end
    addEvent,guiEditSetMaxLength,guiFocus,setPlayerHudComponentVisible=noop,noop,noop,noop
    isPlayerHudComponentVisible,isMTAWindowActive,getCursorPosition=no,no,no
    getKeyState=no
    function addEventHandler(name,el,fn)
        local e=el==root or el==resourceRoot or el==localPlayer
        if not e then el[name]=fn; return end
        events[name]=events[name] or {}
        table.insert(events[name],fn)
    end
    local function emit(event,...)
        for _,fn in ipairs(events[event]) do fn(...) end
    end
    function guiGetScreenSize() return width,height end
    function getLocalization() return {code=lang} end
    function guiCreateEdit(x,y,w,h,t)
        assert(x>=0 and y>=0 and x+w<=width and y+h<=height)
        local e={text=t}
        edits[#edits+1]=e
        return e
    end
    local focused
    function guiFocus(e) focused=e; e.onClientGUIFocus() end
    function guiGetText(e) return e.text end
    function guiSetText(e,s) e.text=s end
    function guiSetVisible(e,b) e.visible=b end
    function guiEditSetMasked(e,b) e.masked=b end
    function destroyElement(e) e.destroyed=true end
    function guiGetInputMode() return mode end
    function guiSetInputMode(m) mode=m end
    function showChat(v) chat=v end
    function showCursor(v) cursor=v end
    function isChatVisible() return chat end
    function hash(_,key) return key end
    function fileExists(file) return files[file]~=nil end
    function fileDelete(file) files[file]=nil end
    function xmlCreateFile(path) files[path]={}; return files[path] end
    function xmlLoadFile(path) return files[path] end
    function xmlNodeSetAttribute(f,k,v) assert(k=="username" and v=="Karo"); f[k]=v end
    function xmlNodeGetAttribute(f,k) return f[k] end
    xmlSaveFile,xmlUnloadFile=noop,noop
    function triggerServerEvent(event,_,...) sent[event]={...}; return true end
    function getTime() return hour,minute end
    function setTime(h,m) hour,minute=h,m end
    function getWeather() return weather end
    function setWeather(v) weather=v end
    function getMinuteDuration() return duration end
    function setMinuteDuration(v) duration=v end
    function getTickCount() return now end
    function interpolateBetween(x,y,z) return x,y,z end
    function setCameraMatrix(x,y,z) camera=x end
    function setCameraTarget(target) assert(target==localPlayer); camera=nil end
    function isElement(e) return type(e)=="table" end
    function tocolor(r,g,b,a) return r end
    function dxDrawText(value,x,y,x2,y2)
        assert(x>=0 and x2<=width+1 and y>=0 and y2<=height+1,value)
        text[value]={x=(x+x2)/2,y=(y+y2)/2}
    end
    function dxDrawRectangle(x,y,w,h)
        assert(x>=0 and x+w<=width+1 and y>=0 and y+h<=height+1)
    end
    local function draw()
        text={}
        emit("onClientPreRender")
        emit("onClientRender")
    end
    local function click(en,pl)
        draw()
        local pos=assert(text[lang=="pl" and pl or en],en)
        emit("onClientClick","left","down",pos.x,pos.y)
    end
    DyomEditorApi={promptOpen=no,listOpen=no,resetAccount=noop}
    dofile("gamemode/config.lua")
    dofile("gamemode/panoramas.lua")
    dofile("client/legacy_ui.lua")
    dofile("gamemode/client.lua")
    emit("onClientResourceStart")
    assert(sent["dyom:ready"])
    emit("dyom:screen","login",nil,"Local",22003)
    assert(cursor and not chat and mode=="no_binds" and edits[2].masked and not edits[3].visible)
    emit("onClientKey","tab",true)
    assert(focused==edits[2])
    click("Pause","Pauza")
    local first=camera
    now=19000
    draw()
    assert(camera==first)
    click("Resume","Wznów")
    now=38000
    draw()
    assert(camera~=first)
    click("[  ]  Remember username","[  ]  Zapamiętaj nazwę konta")
    click("Create an account","Utwórz konto na tym serwerze")
    assert(edits[3].visible and edits[3].masked)
    edits[1].text,edits[2].text="Karo","dummy-test"
    edits[2].onClientGUIAccepted()
    assert(not sent["dyom:account"])
    edits[3].text="dummy-test"
    click("Register and enter","Utwórz konto i wejdź")
    assert(sent["dyom:account"][1]=="register" and edits[2].text=="" and edits[3].text=="")
    emit("dyom:screen","menu","Karo","Local",22003,{host="Host",remaining=600000})
    assert(edits[2].destroyed and chat and cursor and mode=="no_binds_when_editing")
    click("Rejoin · Host · 10:00","Wróć · Host · 10:00")
    assert(sent["dyom:resume"])
    emit("dyom:started")
    assert(not cursor and not camera and weather==3 and hour==14 and minute==25 and duration==1000)
    emit("dyom:screen","menu","Karo","Local",22003)
    click("Log out","Wyloguj się")
    assert(sent["dyom:account"][1]=="logout")
    emit("dyom:screen","login",nil,"Local",22003)
    assert(edits[4].text=="Karo" and edits[5].text=="")
    emit("onClientResourceStop")
    assert(not cursor and chat and mode=="no_binds_when_editing")
end
exercise(800,600,"pl")
exercise(1920,1080,"en")
print("Login panel, camera, menu and logout at 800x600 and 1920x1080 passed.")
