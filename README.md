# MTA DYOM Project

Build and play your own missions in Multi Theft Auto: San Andreas, on your own or with up to three friends. The editor and server require MTA 1.6.0 build 22864 or later.

[Polska instrukcja](README_PL.txt) · [Full changelog](CHANGELOG.md)

## 0.9.5 — Gamemode Foundation

Host DYOM on your own MTA server. Each installation uses its existing MTA accounts, permissions and mission library. You can play with friends without a central service. Copy mission ZIPs between servers to share your work.

[Download 0.9.5 (Source code ZIP)](https://github.com/ok1wwa/mtasa-dyom/archive/refs/tags/v0.9.5.zip) · [Changes in 0.9.5](CHANGELOG.md#095---gamemode-foundation)

### Install or update

For the GitHub **Source code (zip)** archive, open the folder containing `meta.xml`. Copy its contents as described below, skipping `TRAFFIC/`, `tests/` and `index.json`. The standalone `dyom_mta.zip` package already omits these files.

1. Back up `missions/`, `legacy/`, `index.json`, any custom `gamemode/config.lua` and all `mission_library_v2.json*` files before updating. Keep your MTA accounts and ACLs. Extract the resource into `mods/deathmatch/resources/dyom_mta/` with `meta.xml` at its root. Keep the directory writable for the editor.
2. Disable competing gamemodes, login screens, camera and spawn controllers, including the default `play` resource. Set their startup entries to 0 in `mtaserver.conf`. To start DYOM on boot, add `<resource src="dyom_mta" startup="1" protected="0" />` inside the server configuration.
3. In the **server console** run the following commands. The permission is only needed to register new accounts. Use your actual resource name if different.

```text
refresh
aclrequest allow dyom_mta function.addAccount
start dyom_mta
```

For an existing installation, replace `meta.xml` along with the scripts and assets, restore your custom settings, then run `refresh` and `restart dyom_mta`. Explicit server ACL restrictions still apply. No Admin group membership is needed for the resource. The separate `function.fetchRemote` permission is optional for online Legacy random missions.

### Sign in and play

- Sign in with an account on **this server** or create one. Use Tab to move between fields and Enter to submit. Only the username can be remembered. An existing MTA login survives a resource restart.
- Chat stays hidden in the login and main menus. Entering the editor or a mission restores your prior chat visibility.
- **F1** returns to the main menu from the editor, mission list or Legacy browser. During a mission or test, press F1 again within eight seconds to confirm. If the host leaves, the session ends for everyone. F4 ends a test and returns to the editor.
- Move the pointer over a main menu entry to highlight it in gold. Click to open it. Use **Back** or Esc to go up one level.
- **Play missions** opens the local library. **My missions** filters by the signed-in author. Search by mission name or author and use the arrows to change pages. Click a row to select it, then choose an action. Deleting a mission requires confirmation.
- **DYOM Legacy** lists original .dat missions. Select a partner before inviting them. Leave the mission unselected for a random online invitation. Start the session from **Co-op**.
- **Settings** opens your local preferences over the panorama. Adjust **Text size** from 80% to 140% with a live sample, switch **Menu style** between Modern and Classic, or rebind **Editor menu** (U), **Return to menu** (F1), **Developer tools** (F2), **Test mission** (F3) and **Exit mission** (F4). Click a key and press an unused replacement. Esc cancels key selection. The shortcut references below use the default keys. Changes save automatically on your computer. The gameplay **Field of view** (70–120°) and **Compact HUD** controls are available only in the main menu settings.
- **Settings → Sounds** has separate volume sliders for hover, click, checkpoint, opening the editor, saving a mission and passing a mission. Each slider ranges from 0% to 100% and starts at 50%. Muting an effect preserves its volume. These settings leave mission music and custom audio unchanged.
- **Replays** opens your local recordings without starting the editor. Choose a recording and select **Play**. Backspace takes you back to the list and F1 opens the main menu. **Playback controls** lists the camera and audio shortcuts.
- **Co-op** opens the lobby. Choose a saved mission and a player, then click **Invite**. You can invite up to three guests. Click **Start co-op** once someone accepts. **Back** keeps the lobby open. Use **Cancel lobby** as host or **Leave lobby** as guest to exit.
- **Mission editor** opens the editor. F7 or `/dyom` opens or closes the editor. Its private dimension stays reserved during F3 tests. A session started from the editor returns there, a session started from the main menu returns to the menu. Use `/exitmission` to leave a mission.
- A disconnected guest can sign back into the same account on the same device within 10 minutes and select **Rejoin**, or use `/dyomrejoin`. Log out from the main menu.

### Developer Tools

Press **F2** while editing or testing your draft. In either editor style, drag the panel by its title with the left mouse button. With F2 open, you can also drag the **Debug HUD** independently. Press Esc during a drag to cancel. Positions are saved locally for each account and server. Use **Mission debug → Reset panel positions** to return both panels to the left. Rebind it in **Settings → Developer tools**. U still toggles the editor. The panel is unavailable in saved missions, co-op and replays.

- **Movement** has Fly, No clip, Jetpack, Freecam, XYZ teleport, Go back and eight named locations. Press **R** on foot to toggle Fly mode in the world or from either F2 page showing **Fly mode [R]**. In Fly and No clip, W follows the camera up and down, S reverses and A/D strafe horizontally. Space/left Ctrl adjust altitude. Drag **Flight speed** to set 1–100 m/s (default 18). Release to save it locally for this account and server, or press Esc to cancel. Left Shift boosts speed up to 100 m/s and left Alt slows you down. Fly mode brakes near the ground. No clip passes through surfaces until you turn it off. Both modes soften the descent after you switch them off in midair. Fly and No clip automatically protect you from damage. If you switch off flight midair, fall protection lasts through landing. Your manual God mode setting stays unchanged. For map teleport, press F11 with the panel open and click a spot. Esc cancels.
- **World** previews time, weather, clouds, fog, visibility, interiors and traffic. **Player & vehicles** provides God mode, health, skins and one temporary vehicle. The editor removes this vehicle before a test or when you leave.
- **Mission debug** shows IDs, routes, trigger radii and coordinates. During a test you can skip a step or rebuild the test from that objective. This uses the editor's Play from selected logic. Earlier actions and inventory changes are not replayed.
- **Camera tools** includes a clean cinematic view. In Freecam, scroll for FOV, click to teleport, press Enter to capture a frame or Backspace to cancel. F2 → Camera tools lets you save up to eight frames or explicitly add a cutscene. Named frames and locations stay on your computer, separated by account and server.

F3 suspends preview settings. Tools can be enabled separately during a draft test. F4 restores the editor settings. Neither Developer Tools nor the manual Jetpack switch requires Admin.

### Actor pick-up drops

Place a pick-up such as **Briefcase** or **Keycard** in **Pick-ups**. Select its ID under **Actors → General → Drop pick-up on death** or **Edit Actor** in Classic. Each pick-up can belong to one actor. It appears where the actor dies, and each co-op player can collect it. Use the same ID in **Collect pick-ups** or a checkpoint.

Leave the pick-up's spawn stage at 0 for an immediate drop. To require a photo first, set the spawn stage to the objective after **Photograph dead actor**. The pick-up keeps its hide and respawn settings.

### Key input objective

In **Add objective → Optional → Events → Key input**, choose **Press key** or **Type letters**. The second mode accepts 1–16 letters A–Z, without case sensitivity. An incorrect letter resets progress. Disable **Show letters on HUD** to give your own clue in the objective text. The usual time limit applies. One active player can complete the step for the team. Only the completed answer is submitted.

### Server preferences

Edit [gamemode/config.lua](gamemode/config.lua) and restart DYOM. Set `registration = false` for a closed group. The panel limits attempts to five per 30 seconds by default. Menu language follows MTA, with `pl` and `en` overrides. Configure the editor spawn point, first dimension, panorama duration and fade there. For optional music, supply your own local file, add it as a `<file>` in `meta.xml` and set `music` to its path. No music is bundled for the menu.

### Verification

Run the Lua 5.1 tests from the project root with `for t in tests/*.lua; do lua5.1 "$t" || exit 1; done`. The tests simulate MTA. Before deploying, connect two real clients with `debugscript 3`, check registration and login, switch panorama, test simultaneous editors at the same location, play and retry an F3 test, invite a partner and reconnect as the guest. Check camera, cursor, character visibility and return location after leaving each mode.

## 0.9.4 — Mission Assets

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

Replay recording begins when you spawn, so loading time no longer counts towards the recording limit. Replays use the original GTA models.

### Sharing your mission

Run **Check mission files** before sharing. It can identify a missing texture, an invalid file header or a picture that has been moved. **Save copy** and **Export ZIP** also check whether the mission still has the models and pictures it refers to. The editor generates the model catalogues for you.

Models and pictures share a limit of 128 files and 64 MiB per mission. Each DFF or TXD can be up to 12 MiB, and each picture can be up to 4 MiB. Audio has its own allowance of 128 files and 64 MiB.

Use models from trusted sources and test them in game before sharing. File checks can't tell you whether a vehicle's seats line up or how it behaves when another player takes the wheel.

The gamemode menu uses [Bungee](https://github.com/djrrb/Bungee) under the [SIL Open Font License 1.1](client/ui/Bungee-OFL.txt).
