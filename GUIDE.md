# MTA:SA DYOM reference

[Project overview](README.md)

## Play a mission

1. Connect to a DYOM server. After the files download, sign in with your account on that server or register if the host allows it.
2. Open **Play missions** and search by title or author. **My missions** shows your own creations. If the library is empty, [create your first mission](#create-your-first-mission).
3. Select a mission and start it. Follow the on-screen objectives. To leave early, press **F1** twice within eight seconds.

### Play with friends

1. Have everyone join the same server and sign in.
2. Open **Co-op**, choose a saved mission, select a player and click **Invite**. Repeat for up to three guests.
3. Once at least one guest accepts, click **Start co-op**. The game downloads the required mission files for each player before play begins.

If the host leaves, the session ends. A disconnected guest has ten minutes to sign back in on the same device with the same account and select **Rejoin** or use `/dyomrejoin`.

## Create your first mission

Start with a short walk to a checkpoint. This example uses the Modern menu and default controls.

1. Open **Mission editor** from the main menu. You get a private workspace on the server. Press **U** to hide or show the editor menu.
2. In **Mission**, enter a name such as *Across the street*.
3. Choose **Player → Starting point**. Aim at the pavement and left-click to place the player’s starting position.
4. Open **Objectives → Add objective** and choose **Checkpoint**. Left-click on the opposite side of the street. In the form that opens, enter an instruction such as *Cross the street* and confirm.
5. Press **F3** to test the draft. Walk to the marker and check that the mission ends. Press **F4** if you need to stop the test early and return to editing.
6. Press **Ctrl+S** to save to the server library. Press **F1** to return to the main menu, then open **My missions** to find your work.

To extend the route, add another checkpoint and use **Up** or **Down** to reorder objectives. Use **Play from selected objective** to test a later step. Earlier actions and inventory changes are skipped.

### Add files and share your mission

After the first save, the server creates a folder under `missions/` containing `mission.json` and folders for optional assets. If you have server file access, follow the [mission assets guide](#mission-assets) to add your files.

Run **Mission files → Check mission files**, fix any reported problems, then choose **Export ZIP** to share the mission with another server.

## Install or update a server

If you are updating, back up `missions/`, `legacy/`, `index.json`, any custom `gamemode/config.lua` and all `mission_library_v2.json*` files first. Keep your MTA accounts and ACLs.

1. Extract the ZIP and open the folder containing `meta.xml`. Copy its contents into `mods/deathmatch/resources/dyom_mta/`, skipping `TRAFFIC/`, `tests/` and `index.json`. The standalone `dyom_mta.zip` already excludes these files.
2. Check that `dyom_mta/meta.xml` is directly inside the resource folder and that the server can write to it. Restore any custom settings and mission data.
3. Disable competing gamemodes, login screens, camera and spawn controllers, including the default `play` resource. Set their startup entries to 0 in `mtaserver.conf`.
4. Run the following in the **server console**. Skip the middle command if registration is disabled. For an update to a running resource, replace the last command with `restart dyom_mta`.

```text
refresh
aclrequest allow dyom_mta function.addAccount
start dyom_mta
```

To start DYOM on boot, add `<resource src="dyom_mta" startup="1" protected="0" />` to `mtaserver.conf`. If you renamed the resource, use that name throughout.

The resource does not need Admin membership. Explicit ACL restrictions still apply. Online random Legacy missions optionally use `function.fetchRemote`.

See [server preferences](#server-preferences) for registration, language and spawn settings. After starting the resource, connect with your client and [sign in](#play-a-mission).

## Menus and controls

- Sign in with an account on **this server** or create one. Use Tab to move between fields and Enter to submit. Only the username can be remembered. An existing MTA login survives a resource restart.
- Chat stays hidden in the login and main menus. Entering the editor or a mission restores your prior chat visibility.
- **F1** returns to the main menu from the editor, mission list or Legacy browser. During a mission or test, press F1 again within eight seconds to confirm. If the host leaves, the session ends for everyone. F4 ends a test and returns to the editor.
- Move the pointer over a main menu entry to highlight it in gold. Click to open it. Use **Back** or Esc to go up one level.
- **Play missions** opens the local library. **My missions** filters by the signed-in author. Search by mission name or author and use the arrows to change pages. Click a row to select it, then choose an action. Deleting a mission requires confirmation.
- **DYOM Legacy** lists original .dat missions. Select a partner before inviting them. With no mission selected, invitations use your current Legacy lobby or create a random online lobby. The lobby list shows the host, pending invitations and players who joined. In the editor, open **/dyomlegacy** to see the same list. You can accept invitations in a vehicle. Get out before starting from **Co-op** or with **/dyomstart**.
  Members of the MTA **Admin** group can select a local Legacy mission and choose **Delete**, then **Confirm**. This removes it for everyone unless a lobby or active run uses it. Restore the original filename in `legacy/` (for example, rename `Race.dat.deleted` to `Race.dat`) and refresh to undo. Online downloads can return.
- **DYOM Legacy → Snow Mode** switches the map to winter for this login. The host controls the checkbox in Legacy, in `/dyomlegacy` and in a Legacy co-op lobby. Original .dat files and random online missions use this setting. Guests keep their own preference when they leave.
- **Editor → Mission → Snow Mode** previews and saves the choice with the mission in both menu styles. **Default** follows the host's checkbox, including for older missions. **Always on** forces winter textures and **Always off** keeps the original map regardless of the host's checkbox. After a test you return to the editor preview. Snow Mode only changes textures. Weather and traction stay the same.
- **Editor → Mission → FPP Mode** offers **Player choice** and **Force FPP**. Force FPP requires first person for all players during the mission, including tests and co-op rejoins. In Classic, both mode settings are in **Mission Menu**. This setting does not affect DYOM Legacy.
- **Settings** opens your local preferences over the panorama. Adjust **Text size** from 80% to 140% with a live sample, switch **Menu style** between Modern and Classic, or rebind **Editor menu** (U), **Return to menu** (F1), **Developer tools** (F2), **Test mission** (F3) and **Exit mission** (F4). Click a key and press an unused replacement. Esc cancels key selection. The shortcut references below use the default keys. Changes save automatically on your computer. The gameplay **Field of view** (70–120°) and **Compact HUD** controls are available only in the main menu settings. The slider saves separate values for first and third person. **Field of view (FPP)** defaults to 120°.
- **Settings → First person** enables a local mission camera. Type `/fpp` to toggle it while playing. Move the mouse to look around on foot, in a car or on a motorcycle, bicycle or quad. The camera follows your head as you get in and out. After 1.5 seconds the driver's view starts to recenter. Passengers keep their chosen angle. Hold the right mouse button to aim and press the left to fire. Regular guns stay in first person even during hip fire and behind cover. Aiming zooms the scene 1.25× and centres the crosshair on GTA's aim ray. If the screen capture is unavailable, the crosshair follows the original aim point. Weapon spread still applies. A blue dot briefly marks the last shot endpoint reported by MTA. Two amber marks warn of a blocked muzzle or an unavailable aim point. The sniper rifle, rocket launchers, camera, drive-by and other vehicle types keep their GTA views.
- **Settings → Sounds** has separate volume sliders for hover, click, checkpoint, opening the editor, saving a mission and passing a mission. Each slider ranges from 0% to 100% and starts at 50%. Muting an effect preserves its volume. These settings leave mission music and custom audio unchanged.
- **Replays** opens your local recordings without starting the editor. Choose a recording and select **Play**. Backspace takes you back to the list and F1 opens the main menu. **Playback controls** lists the camera and audio shortcuts.
- **Co-op** opens the lobby. Choose a saved mission and a player, then click **Invite**. You can invite up to three guests. Click **Start co-op** once someone accepts. **Back** keeps the lobby open. Use **Cancel lobby** as host or **Leave lobby** as guest to exit.
- **Mission editor** opens the editor. F7 or `/dyom` opens or closes the editor. Its private dimension stays reserved during F3 tests. A session started from the editor returns there, a session started from the main menu returns to the menu. Use `/exitmission` to leave a mission.
- A disconnected guest can sign back into the same account on the same device within 10 minutes and select **Rejoin**, or use `/dyomrejoin`. Log out from the main menu.

## Developer Tools

Press **F2** while editing or testing your draft. In either editor style, drag the panel by its title with the left mouse button. With F2 open, you can also drag the **Debug HUD** independently. Press Esc during a drag to cancel. Positions are saved locally for each account and server. Use **Mission debug → Reset panel positions** to return both panels to the left. Rebind it in **Settings → Developer tools**. U still toggles the editor. The panel is unavailable in saved missions, co-op and replays.

- **Movement** has Fly, No clip, Jetpack, Freecam, XYZ teleport, Go back and eight named locations. Press **R** on foot to toggle Fly mode in the world or from either F2 page showing **Fly mode [R]**. Fly automatically turns the character in the direction of travel and plays the skydive animation during movement. In Fly and No clip, W follows the camera up and down, S reverses and A/D strafe horizontally. Space/left Ctrl adjust altitude. Drag **Flight speed** to set 1–100 m/s (default 18). Release to save it locally for this account and server, or press Esc to cancel. Left Shift boosts speed up to 100 m/s and left Alt slows you down. Fly mode brakes near the ground. No clip passes through surfaces until you turn it off. Both modes soften the descent after you switch them off in midair. Fly and No clip automatically protect you from damage. If you switch off flight midair, fall protection lasts through landing. Your manual God mode setting stays unchanged. For map teleport, press F11 while walking or with the panel open and click a spot. Esc or F11 cancels.
- **World** previews time, weather, clouds, fog, visibility, interiors and traffic. **Player & vehicles** provides God mode, health, skins and one temporary vehicle. The editor removes this vehicle before a test or when you leave.
- **Mission debug** shows IDs, routes, trigger radii and coordinates. During a test you can skip a step or rebuild the test from that objective. This uses the editor's Play from selected logic. Earlier actions and inventory changes are not replayed.
- In **Camera tools → Freecam**, press **H** to toggle the HUD, chat and camera guides until you exit. Scroll for FOV, click to teleport, press Enter to capture a frame or Backspace to cancel. F2 → Camera tools lets you save up to eight frames. Add cutscenes through **Objectives**. Named frames and locations stay on your computer, separated by account and server.

F3 suspends preview settings. Tools can be enabled separately during a draft test. F4 restores the editor settings. Neither Developer Tools nor the manual Jetpack switch requires Admin.

## Actor pick-up drops

Place a pick-up such as **Briefcase** or **Keycard** in **Pick-ups**. Select its ID under **Actors → General → Drop pick-up on death** or **Edit Actor** in Classic. Each pick-up can belong to one actor. It appears where the actor dies, and each co-op player can collect it. Use the same ID in **Collect pick-ups** or a checkpoint.

Leave the pick-up's spawn stage at 0 for an immediate drop. To require a photo first, set the spawn stage to the objective after **Photograph dead actor**. The pick-up keeps its hide and respawn settings.

## Key input objective

In **Add objective → Optional → Events → Key input**, choose **Press key** or **Type letters**. The second mode accepts 1–16 letters A–Z, without case sensitivity. An incorrect letter resets progress. Disable **Show letters on HUD** to give your own clue in the objective text. The usual time limit applies. One active player can complete the step for the team. Only the completed answer is submitted.

## Server preferences

Edit [gamemode/config.lua](gamemode/config.lua) and restart DYOM. Set `registration = false` for a closed group. The panel limits attempts to five per 30 seconds by default. Menu language follows MTA, with `pl` and `en` overrides. Configure the editor spawn point, first dimension, panorama duration and fade there. For optional music, supply your own local file, add it as a `<file>` in `meta.xml` and set `music` to its path. No music is bundled for the menu.

## Verification

Run the Lua 5.1 tests from the project root with `for t in tests/*.lua; do lua5.1 "$t" || exit 1; done`. The tests simulate MTA. Before deploying, connect two real clients with `debugscript 3`, check registration and login, switch panorama, test simultaneous editors at the same location, play and retry an F3 test, invite a partner and reconnect as the guest. Check camera, cursor, character visibility and return location after leaving each mode.

## Mission assets

Imagine a mission where a detective hands you a photograph and asks you to find the car in the background. You can now give the detective a custom skin, show the photograph on screen and put that particular car on the street alongside ordinary GTA traffic. The mission folder keeps those files together with your dialogue, music and translations.

### Getting started

Save your mission, then open its folder under `missions/` on the server. You'll find `mission.json` and a set of optional folders. Each folder contains a short `README.txt` with examples. The editor leaves your notes intact when you save again and keeps these guides out of the file pickers.

If you're updating an older mission, save it once to create the missing folders. You can keep playing existing missions without adding any files.

### Giving a character a new look

Place a matching pair of files, such as `detective.dff` and `detective.txd`, in `actors/`. Open **Browse skins** in the **Actors** or **Player** tab, choose **Mission skins** and click **Refresh**. Select the detective, rotate the preview to check the model and click **Use skin**.

The editor lists mission skins separately from the standard GTA skins. You can choose a skin by name without looking up an ID. The **Player** tab still defines one shared appearance for the mission. If you enable random skins for Co-op guests, they continue to use standard GTA skins.

### Using several versions of the same vehicle

Suppose you want two different cars that both drive like an Infernus. Place these four files in `vehicles/`.

```text
411_Red.dff
411_Red.txd
411_Blue.dff
411_Blue.txd
```

Open **Select vehicles**, choose **Mission vehicles** and click **Refresh**. The prefix `411` tells the editor to use the Infernus as the base for both cars. You can park them side by side with a standard Infernus and all three will keep their own appearance.

If you leave out the number, the editor tries to recognise the GTA model name. If it can't find a match, choose the base yourself. Pick a vehicle with the right body type and seating layout. The workshop disables upgrade parts and rims for custom vehicles. You can still adjust colours, paintjobs, plates, headlights and doors where the model supports them.

### Choosing weapon appearances per character

Save your mission to generate the ID lists in `actors/README.txt`, `vehicles/README.txt` and `weapons/README.txt`. Saving updates unchanged templates and preserves your own notes.

Place `24_Red.dff`, `24_Red.txd`, `24_Blue.dff` and `24_Blue.txd` in `weapons/`. Use the weapon ID (`24`) as the prefix. The model ID (`348`) is listed for reference. Click **Mission files → Check mission files**. In **Actors → Combat settings → Weapon**, choose Red for one actor and Blue for another, then apply each change. In the classic menu press Space on **Weapon**. Select the ordinary entry to restore the GTA appearance.

**Player → Primary weapon** and **Player → Select equipment** set the starting appearances for co-op players. Choose a variant in **Pick-ups → Contents → Weapon** or **Vehicles → Trunk**. The model appears in the open trunk and stays with the weapon when another player takes it. Placed pickups and weapons dropped by actors keep their selected appearance when collected. Actors with random weapons use the original models. The ZIP includes all pairs, while gameplay downloads only selected variants.

### Adding sound, pictures and translations

For recorded dialogue or music, place MP3, OGG or WAV files in `audio/`. Open **Mission files** and click **Refresh audio**. You can then use a track as background music, play it during an objective or cutscene, or attach it to a sound source in the world.

For a still image or animation, place a PNG, JPG, JPEG or GIF file in `images/`. In the **Show picture** objective, click **Files**, select the image and use **Preview picture** to check its position and size. You can choose how long it stays on screen and whether the objective waits for it to disappear. Existing web links still work.

To translate a line, give the objective a subtitle key such as `intro`. For a Polish translation, create `subtitles/pl.json` with the following content.

```json
{
  "intro": "Widzisz samochód na zdjęciu?"
}
```

Use `/dyomlanguage pl` to try it in game and `/dyomlanguage auto` to return to automatic language selection. The game checks `subtitles/` first, then looks for missing lines in the older `text/` folder. If neither file contains the key, players see the original objective text.

### What happens in Co-op

Before the mission starts, each player downloads the files the mission uses. The loading screen shows download progress and who is still getting ready. The game checks each file and caches it locally, so playing the same mission again usually takes less time.

If one player can't load a custom model, everyone sees the original GTA model for that variant. In the example above, a problem with the red car leaves the blue car unchanged.

If you disconnect, use `/dyomrejoin` to return. Your teammates can keep playing while your files load. You appear beside the host once you're ready. Five minutes without download progress ends the rejoin attempt. A slow transfer can continue as long as it keeps making progress.

Recording is off by default. Enable **Auto-record** under **Replays** to record missions. Recording begins when you spawn, so loading time no longer counts towards the recording limit. Replays use the original GTA models.

### Sharing your mission

Run **Check mission files** before sharing. It can identify a missing texture, an invalid file header or a picture that has been moved. **Save copy** and **Export ZIP** also check whether the mission still has the models and pictures it refers to. The editor generates the model catalogues for you.

Models and pictures share a limit of 128 files and 64 MiB per mission. Each DFF or TXD can be up to 12 MiB, and each picture can be up to 4 MiB. Audio has its own allowance of 128 files and 64 MiB.

Use models from trusted sources and test them in game before sharing. File checks can't tell you whether a vehicle's seats line up or how it behaves when another player takes the wheel.
