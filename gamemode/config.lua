-- Installation-wide settings. This file is shared with clients. Never put secrets here.
DyomConfig = {
    registration = true,  -- false for a server with pre-created MTA accounts
    attempts = 5,
    cooldownSeconds = 30,
    editorSpawn = {2488.550, -1668.836, 13.344, 0}, -- Grove Street
    firstDimension = 100,
    -- Designers share this world: they see each other, not each other's missions. Anyone can switch to a private
    -- world. Keep it below firstDimension. false = everybody gets a private world.
    sharedEditor = 99,
    panoramaSeconds = 18,
    fadeSeconds = 1.5,
    language = "auto",    -- auto, en, pl
    music = false,        -- e.g. "gamemode/menu.ogg" (also list the file in meta.xml)
    volume = 0.25
}
