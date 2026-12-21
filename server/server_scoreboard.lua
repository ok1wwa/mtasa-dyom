-- DYOM uses TAB for weapon pickups. Cover both server startup orders.
addEventHandler("onResourceStart",root,function(started)
    if getResourceName(started) == "scoreboard" then
        cancelEvent(true,"DYOM uses TAB for weapon pickups")
        return
    end
    if started ~= getThisResource() then return end
    local board = getResourceFromName("scoreboard")
    if board and getResourceState(board) == "running" then
        if not hasObjectPermissionTo(started,"function.stopResource",false) or not stopResource(board) then
            outputServerLog('[DYOM] Could not stop scoreboard. Set startup="0" for scoreboard in mtaserver.conf and run: stop scoreboard')
        end
    end
end)
