-- Module-level fixtures run after authentication. tests/gamemode.lua exercises
-- the real account gate and session transitions with mocked MTA primitives.
local function noop() end
DyomGame = {
    on=addEventHandler, command=addCommandHandler,
    authorized=function() return true end,
    reserve=function() return 100 end,
    loading=noop,playing=noop,finished=noop,editor=noop
}
