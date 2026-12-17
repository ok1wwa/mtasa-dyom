-- DYOM sample missions are not kept in the repository (the server loads every .dat in legacy/).
-- Tests that need one read it from DYOM_SAMPLES (a folder with DYOM1.dat ... DYOM5.dat) and are skipped without it.
local folder = os.getenv("DYOM_SAMPLES")
return function(name)
    if not folder then return nil end
    local f = io.open(folder .. "/" .. name, "rb")
    if not f then return nil end
    local bytes = f:read("*a")
    f:close()
    return bytes
end
