-- The main menu for the separate test resource "dyom_tester": what is on the page, a click, typing in a field.
-- Answers that resource only, and it only asks for a player who typed /dyomtester on. Clicks go through the same
-- event as the mouse, so they do what a player's click does.
local ui,H = DyomMenuUI,DyomHome
local PAGES = {menu=true,missions=true,coop=true,legacy=true,replay=true,settings=true,sounds=true,cj=true}
-- an AI must not sign the player out, or change or remove what belongs to people
local BLOCKED = {logout=true,delete=true,publishNow=true,unpublish=true,post=true,submit=true,register=true,reveal=true}
local actions = {}

local function usable()
    local page = H.screen()
    if not page then return false,"The menu is not open." end
    if page == "login" then return false,"The test player has to sign in himself." end
    if isMTAWindowActive() then return false,"The MTA menu or console lies over the game. Close it first." end
    if DyomHelp and DyomHelp.isOpen() then return false,"The help window lies over the menu. Close it first (F9)." end
    return true
end

-- the clickable things of the last frame, with the words on them
local function items()
    local frame,out,taken = ui.watched,{},{}
    if not frame then return nil end
    for _,hit in ipairs(frame.hits) do
        local id = type(hit[1]) ~= "table" and tostring(hit[1]) or nil
        local words = {}
        for i,text in ipairs(frame.texts) do
            if not taken[i] and text[2] >= hit[2] and text[2] < hit[2]+hit[4] and text[3] >= hit[3] and text[3] < hit[3]+hit[5]
                and id ~= "close" and id ~= "scroll" then
                taken[i],words[#words+1] = true,text[1]
            end
        end
        out[#out+1] = {n=#out+1,id=id,text=table.concat(words,"  "),blocked=id and BLOCKED[id] or nil,x=hit[2]+hit[4]/2,y=hit[3]+hit[5]/2,words=words}
    end
    return out,frame,taken
end

function actions.open(page)
    page = tostring(page or "legacy")
    if not PAGES[page] then return false,"There is no page "..page.."." end
    if H.screen() == "login" then return usable() end
    if not H.inMenu() then
        -- never closes the editor: asking it twice within 8 s throws unsaved changes away
        if DyomEditorApi.active() and not DyomEditorApi.testing() then
            return false,"The mission editor is open. The person has to save and close it first."
        end
        return false,"waiting"
    end
    if H.screen() ~= page then H.showLibrary(page) end
    if H.screen() ~= page then return false,"The page cannot be opened now." end
    return true
end

function actions.read()
    if not ui.watching then ui.watching = true; return false,"waiting" end
    local ok,reason = usable()
    if not ok then return false,reason end
    local list,frame,taken = items()
    if not list then return false,"waiting" end
    local out = {page=H.screen(),style=ui.classic() and "classic" or "modern",items={},texts={},fields={}}
    for _,item in ipairs(list) do out.items[#out.items+1] = {n=item.n,id=item.id,text=item.text,blocked=item.blocked} end
    for i,text in ipairs(frame.texts) do if not taken[i] then out.texts[#out.texts+1] = text[1] end end
    for i,field in ipairs(frame.fields) do
        if isElement(field[1]) then out.fields[#out.fields+1] = {n=i,name=field[2],text=guiGetText(field[1])} end
    end
    return out
end

-- what: a number from read, an id, or the words on the thing
function actions.click(what)
    local ok,reason = usable()
    if not ok then return false,reason end
    local list = items()
    if not list then return false,"Read the menu first." end
    local wanted,found = utf8.lower(tostring(what or "")),nil
    if wanted == "" then return false,"Say what to click." end
    for pass = 1,4 do
        for _,item in ipairs(list) do
            local match = pass == 1 and type(what) == "number" and item.n == what or pass == 2 and item.id == tostring(what)
            if pass == 3 then
                match = utf8.lower(item.text) == wanted
                for _,word in ipairs(item.words) do match = match or utf8.lower(word) == wanted end
            elseif pass == 4 then match = utf8.lower(item.text):find(wanted,1,true) ~= nil end
            if match then found = item; break end
        end
        if found then break end
    end
    if not found then return false,"There is nothing called "..tostring(what).." on this page." end
    if found.blocked then return false,"The tester may not use this: it signs out, or changes what belongs to people." end
    triggerEvent("onClientClick",root,"left","down",found.x,found.y,0,0,0)
    triggerEvent("onClientClick",root,"left","up",found.x,found.y,0,0,0)
    return {clicked=found.text ~= "" and found.text or found.id,page=H.screen() or false}
end

function actions.type(what,text)
    local ok,reason = usable()
    if not ok then return false,reason end
    local fields = ui.watched and ui.watched.fields or {}
    local wanted = utf8.lower(tostring(what or ""))
    for i,field in ipairs(fields) do
        if isElement(field[1]) and (what == nil or what == i or utf8.lower(field[2] or ""):find(wanted,1,true)) then
            guiSetText(field[1],tostring(text or ""):sub(1,400))
            return {field=field[2],text=guiGetText(field[1])}
        end
    end
    return false,"There is no such field on this page."
end

function actions.off() ui.watching,ui.watched,ui.frame = nil,nil,nil; return true end

function dyomTesterMenu(action,...)
    if not sourceResource or getResourceName(sourceResource) ~= "dyom_tester" then return false,"Only dyom_tester may use this." end
    if not actions[action] then return false,"Unknown action." end
    return actions[action](...)
end
