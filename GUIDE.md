# MTA:SA DYOM reference

[Project overview](README.md)

## Play a mission

1. Connect to a DYOM server. After the files download, sign in with your account on that server or register if the host allows it.
2. Open **Play missions** and search by title or author. **My missions** shows your own creations. If the library is empty, [create your first mission](#create-your-first-mission).
3. Select a mission and start it. Follow the on-screen objectives. To leave early, press **F1** twice within eight seconds.

In MTA:SA DYOM and DYOM Legacy, tap **Space** to skip one cutscene. When several play in a row, hold **Space** for one second until the ring fills to skip the rest of the sequence. Release it partway through the hold to cancel. The next objective starts normally.

### Play with friends

1. Have everyone join the same server and sign in.
2. Open **Co-op**, choose a saved mission, select a player and click **Invite**. Repeat for up to three guests.
3. Once at least one guest accepts, click **Start co-op**. The game downloads the required mission files for each player before play begins.

Only the host can skip a cutscene or sequence. Everyone sees the progress ring and resumes play together.

If the host leaves, the session ends. A disconnected guest has ten minutes to sign back in on the same device with the same account and select **Rejoin** or use `/dyomrejoin`.

## Create your first mission

Start with a short walk to a checkpoint. This example uses the Modern menu and default controls.

1. Open **Mission editor** from the main menu. You see the other players who are designing, but not what they build. Press **U** to hide or show the editor menu.
2. In **Mission**, enter a name such as *Across the street*.
3. Choose **Player → Starting point**. Aim at the pavement and left-click to place the player’s starting position.
4. Open **Objectives → Add objective** and choose **Checkpoint**. Left-click on the opposite side of the street. In the form that opens, enter an instruction such as *Cross the street* and confirm.
5. Press **F3** to test the draft. Walk to the marker and check that the mission ends. Press **F4** if you need to stop the test early and return to editing.
6. Press **Ctrl+S** to save to the server library. Press **F1** to return to the main menu, then open **Play missions** and check **My missions** to find your work.

To extend the route, add another checkpoint and use **Up** or **Down** to reorder objectives. Use **Play from selected objective** to test a later step. The test rebuilds persistent prerequisites, including mission items and vehicle locks. It skips earlier combat and animations.

### Editing lists and properties

In Modern, point at the list to move one row per wheel step. Point at the properties on the right to move the form in smaller steps. The form slows near the top and bottom. Drag the scrollbar for long jumps. When a drop-down is open, close it before scrolling the form. In Classic, the wheel moves the menu selection.

Opening a section keeps the header in view. **Apply changes** keeps your place in the form. Selecting a different entry takes you to the top. Opening a new or saved mission clears the search boxes. Undo and redo preserve the filters.

Use **Apply changes** or **Cancel** on the active panel before saving, testing or changing missions. While typing, Delete and clipboard shortcuts act on the text. To copy a row, leave the text field, hover over the list and press **Ctrl+C**. Point at the destination row and press **Ctrl+V** to paste below it. **Ctrl+Z** and **Ctrl+Y** undo and redo changes. Use `/dyomdraft` to list the five latest readable local drafts and `/dyomdraft 1` to restore the newest as a copy.

Dragging objectives and using **Up** or **Down** both update stage references and music timing. If a move would hide an actor before a sequence step or resume music before it stops, adjust the corresponding stages first.

### Customize the ending

In **Mission**, use **Mission Passed** and **Mission Failed** below the description. Each message can contain up to three lines and 180 characters, including colour codes. Try `#65DA86Cargo delivered~s~` or `~r~The convoy escaped`. Click **Preview** to check the title and message for three seconds. In the classic menu, open **Settings** and use `~n~` for line breaks.

The message appears above the actual reward, time or failure reason. Leave the field empty to keep the default display.

### Edit something you see

Turn the mouse on with **1** and click an actor, vehicle, pick-up or object beside the editor window: its settings open. **Ctrl + click** adds it to the selection. With the menu closed, look at something and press **E**.

### Edit several at once

Select rows with **Ctrl** or **Shift** (or **Ctrl + click** in the world) and choose **Edit selected** in the right-click menu or under the panel. In the classic menu use **Actors → Edit Several Actors**. Fill in only what should change, such as the weapon, health, group or melee difficulty. Everything else stays as it is, and **Ctrl+Z** undoes the whole edit.

### Add points to a route and check it

While drawing a vehicle or object route, aim at a line and press **T** to add a point between its two points. Each point shows its height above the ground and when it is reached. A vehicle route is tested for walls as you fly along it: the parts that go through one turn red, and saving repeats the warning. For waypoints of actors and the player, hold **Shift** while placing to put the point between the two nearest ones.

### Publish a mission

The publication page in **Play missions** lists what is missing: a description, at least one tag, and one run from the first objective to the end by the author. A run in which an objective was skipped does not count. Missions published earlier stay published.

### Pass a stuck objective

Hold **F6** for a second and a half when an objective cannot be finished, for example because an actor is stuck in a wall or a pick-up lies outside the map. Only the host can do it, from 5 seconds after the objective began. Stuck targets die, items and weapons are handed over, and the run pays no reward. Change the key in **Settings**.

### Give a vehicle several routes

Put an actor in the driver's seat and select the vehicle. Open **Vehicle route → Vehicle sequence** (classic menu: **Cars → Car Sequence**). **Add route** lays another route with the free camera or **Carrec Path**; it begins where the previous one ends. **Add stop** makes the vehicle stand for some seconds.

The sequence starts after the vehicle's own route, if it has one. Steps follow one another, or wait for the objective you choose in **Start at objective**. A looping route goes on until the next step is due, then finishes its lap, so the step after a loop needs an objective. The list shows a step that starts away from the end of the previous route: draw it again, or the vehicle jumps there. An actor with **Leave car after route finishes** gets out after the last step.

### Preview a recorded route

Choose **Ghost Preview** in the vehicle or Drive objective form to toggle translucent copies of saved routes. When recording starts, other recorded vehicles automatically follow their routes as collision-free ghosts. They pause and resume with **R**. During recording, press **G** to pause and preview the current take alongside other recorded vehicle routes, including Drive objectives. All tracks start together at their configured speeds. Press **G** again to stop the preview or **R** to resume recording. Ghosts do no damage.

### Record aircraft weapons

Use **Record route** with a Hydra, Hunter or Sea Sparrow. Fire normally. The Hydra records nozzle position and missiles, the Hunter records rockets and gunfire, and the Sea Sparrow records its fixed gun. Wait for missiles to explode before pausing or saving. The shot counter counts confirmed rocket impacts and gun rounds. Playback draws a straight trail between launch and impact, including for guided missiles. Rockets explode at the recorded location. Bullets are aimed at the recorded point and can hit intervening targets.

### Record a Rhino route

Select a Rhino (model 432) and choose **Record route**. Press **R** to start, aim and fire with the normal vehicle controls. The **Shots** counter increases when the game confirms each explosion. Wait for the counter before pressing **R** to pause or **Enter** to save. **Backspace** clears the recording, including the shots.

The ghost preview shows turret movement without explosions. During a mission, each shot explodes at the recorded world position, even if the original target has moved. Playback speed and looping apply to the shots too. Older recordings retain their driving path. Record a new route to include turret movement and shots.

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
- **Play missions** opens the local library. Search by mission, author or tag, choose **Sort** and **Tag**, or tick **My missions** to see only your work. Click a row: its description, buttons, your rating and the reviews appear on the right, and the mouse wheel scrolls them. In either view, right-click a mission you can remove and choose **Delete** to remove it immediately.
- **DYOM Legacy** lists original .dat missions. Select a partner before inviting them. With no mission selected, invitations use your current Legacy lobby or create a random online lobby. The lobby list shows the host, pending invitations and players who joined. In the editor, open **/dyomlegacy** to see the same list. You can accept invitations in a vehicle. Get out before starting from **Co-op** or with **/dyomstart**.
  Accounts in the MTA **Admin** group or a group with the **Admin** ACL can right-click a local mission in the Legacy main menu and choose **Delete** to remove it immediately. This removes it for everyone unless a lobby or active run uses it. Restore the original filename in `legacy/` (for example, rename `Race.dat.deleted` to `Race.dat`) and refresh to undo. Online downloads can return.
- **DYOM Legacy → Snow Mode** applies winter textures only while playing Legacy missions. The checkbox is remembered for this login. The host controls the checkbox in Legacy, in `/dyomlegacy` and in a Legacy co-op lobby. Original .dat files and random online missions use this setting. Guests keep their own preference when they leave.
- **Editor → Settings → World → Snow mode** is off by default. Turn it on to preview winter textures and save them for everyone playing the mission. In Classic, switch **Settings → Snow Mode** to **On**. The Legacy checkbox is independent. Weather and traction stay the same.
- In **Editor → Settings → World**, turn on **Show mission time on completion** between **Snow mode** and **Waypoint guides** to display the time under **Mission passed** for all players. In Classic, the option is below **Timed Mission**. It saves with the mission and defaults to off. Timing starts at the first objective. Resuming restores the checkpoint time and restarting resets it to zero.
- **Settings** opens your local preferences over the panorama. Adjust **Text size** from 80% to 140% with a live sample, switch **Menu style** between Modern and Classic, or rebind **Editor menu** (U), **Return to menu** (F1), **Developer tools** (F2), **Test mission** (F3) and **Exit mission** (F4). Click a key and press an unused replacement. Esc cancels key selection. The shortcut references below use the default keys. Changes save automatically on your computer. The gameplay **Field of view** (70–120°) and **Compact HUD** controls are in the main menu. **F2 → Camera tools** shares the FOV slider. New Freecam shots use the selected angle. Saved frames keep their own lens.
- **Settings → Sounds** has separate volume sliders for hover, click, checkpoint, opening the editor, saving a mission and passing a mission. Each slider ranges from 0% to 100% and starts at 50%. Muting an effect preserves its volume. These settings leave mission music and custom audio unchanged.
- **Replays** opens your local recordings without starting the editor. Choose a recording and select **Play**. Backspace takes you back to the list and F1 opens the main menu. **Playback controls** lists the camera and audio shortcuts.
- **Co-op** opens the lobby. Choose a saved mission and a player, then click **Invite**. You can invite up to three guests. Click **Start co-op** once someone accepts. **Back** keeps the lobby open. Use **Cancel lobby** as host or **Leave lobby** as guest to exit.
- **Mission editor** opens the editor. F7 or `/dyom` opens or closes the editor. Designers share one world. **Settings → Solo session** or `/dyomworld` gives you a world of your own. You come back to the same world after an F3 test. A session started from the editor returns there, a session started from the main menu returns to the menu. Use `/exitmission` to leave a mission.
- A disconnected guest can sign back into the same account on the same device within 10 minutes and select **Rejoin**, or use `/dyomrejoin`. Log out from the main menu.

## Design a mission together

Two players can build one mission in a world of their own.

1. Both players stay in the main menu. The host opens **Co-op**, picks a saved mission or **New mission** and invites the other player.
2. When the guest has accepted, the host clicks **Design together**. Both editors open with the mission.
3. Work on different things. Whoever opens a page (Objectives, Actors, Vehicles, Pick-ups, Objects) holds it. The other player reads **"... is designing objectives"**, cannot change anything there and can use every other page. The Player and Settings pages count as one. The page opens when the first player leaves it, hides the menu or does nothing for a minute.

What to know:

- Changes appear in the other editor at once, or as soon as the form or camera open there is closed.
- Deleting or moving rows can renumber things on other pages. If the other player has a form open there, your change is taken back and you can repeat it a moment later.
- **Undo** and **Redo** take back your own changes only, as long as the other player has not changed the same thing since.
- Each player can test the mission while the other one keeps building.
- The host is the author. Only the host's game saves. **Ctrl+S** of the guest asks the host's game to save.
- If the guest leaves, the host goes on alone. If the host leaves, the session ends for both. The host's computer keeps local drafts as usual.

## Starting points and skins for co-op missions

1. Set **Player → Starting point** for player 1, the host.
2. Click **Player → Co-op players** (classic: **Player → Co-op Players**). For players 2, 3 and 4, click **Set position**, click on the ground, turn with **Q / E** and save with **Enter**. Go into an interior first to place someone there.
3. **Select skin** gives a player a GTA skin or one from **Mission skins**. It is worn unless someone picks another one in the lobby or the host turns on random skins.

**Reset** goes back to the usual: beside player 1, and the skin from the lobby. The editor shows every place with the player's number.

**Teleport player** has the same window under **Co-op players...** in the objective's settings. There, a player without a skin of their own follows the objective's **Player skin**.

## Co-op player skins

Open **Player skins** in **Co-op**, **DYOM Legacy** or the editor’s `/dyomlegacy` window. The host keeps the mission character. You can set players 2–4 before sending invitations. Host settings follow the player numbers shown in the lobby.

- **Mission default** lets the guest choose their own skin after joining. Without a choice they use the mission skin. When the mission uses CJ, a guest with a different skin keeps it.
- **Random skin** draws a standard GTA skin at launch, excluding the host and skins already in use.
- **Select skin** opens the actor browser with search, rotation and a 3D preview. For **Mission skins**, use matching DFF and TXD files in the selected mission’s `actors/` folder. Legacy uses the server’s shared `legacy/actors/` folder, including for random online missions. For example, add `legacy/actors/Guard.dff` and `legacy/actors/Guard.txd` and click **Refresh**.
- A host assignment locks that player’s choice. **Random skins for guests** overrides all individual choices until you clear it. **Restore defaults** clears everyone’s choices.

The server sends the selected models to all participants. Retries and rejoining keep the assigned skins. Mission objectives can still change them during play. Lobby settings are never written to the mission file.

## Developer Tools

Press **F2** while editing or testing your draft. In either editor style, drag the panel by its title with the left mouse button. With F2 open, you can also drag the **Debug HUD** independently. Press Esc during a drag to cancel. Positions are saved locally for each account and server. Use **Mission debug → Reset panel positions** to return both panels to the left. Rebind it in **Settings → Developer tools**. U still toggles the editor. The panel is unavailable in saved missions, co-op and replays.

- **Movement** has Fly, No clip, Jetpack, Freecam, XYZ teleport, Go back and eight named locations. Press **2** on foot to toggle Fly mode in the world or from either F2 page showing **Fly mode [2]**. Fly automatically turns the character in the direction of travel and plays the skydive animation during movement. In Fly and No clip, W follows the camera up and down, S reverses and A/D strafe horizontally. Space/left Ctrl adjust altitude. Drag **Flight speed** to set 1–100 m/s (default 18). Release to save it locally for this account and server, or press Esc to cancel. Left Shift boosts speed up to 100 m/s and left Alt slows you down. Fly mode brakes near the ground. No clip passes through surfaces until you turn it off. Both modes soften the descent after you switch them off in midair. Fly and No clip automatically protect you from damage. If you switch off flight midair, fall protection lasts through landing. Your manual God mode setting stays unchanged. For map teleport, press F11 on foot, including with the editor menu or Developer Tools open, and click a spot. Esc or F11 cancels.
- **World** previews time, weather, clouds, fog, visibility, interiors and traffic. **Player & vehicles** provides God mode, health, skins and one temporary vehicle. The editor removes this vehicle before a test or when you leave.
- **Mission debug** shows IDs, routes, trigger radii and coordinates. During a test you can skip a step or rebuild the test from that objective. This uses the editor's Play from selected logic. The test restores active map objects, earlier vehicle modifications, weather, time of day, wanted settings, mission items and required pick-up progress. If a previous step allowed a choice, it takes the first available IDs in the list. You receive no health, weapons or money for skipped collections.
- In **Camera tools → Freecam**, press **H** to toggle the HUD, chat and camera guides until you exit. Scroll for FOV, click to teleport, press Enter to capture a frame or Backspace to cancel. F2 → Camera tools lets you save up to eight frames. Add cutscenes through **Objectives**. Named frames and locations stay on your computer, separated by account and server.

F3 suspends preview settings. Tools can be enabled separately during a draft test. F4 restores the editor settings. Neither Developer Tools nor the manual Jetpack switch requires Admin.

## Actor pick-up drops

Place a pick-up such as **Briefcase** or **Keycard** in **Pick-ups**. Select its ID under **Actors → General → Drop pick-up on death** or **Edit Actor** in Classic. Each pick-up can belong to one actor. It appears where the actor dies, and each co-op player can collect it. Use the same ID in **Collect pick-ups** or a checkpoint.

Leave the pick-up's spawn stage at 0 for an immediate drop. To require a photo first, set the spawn stage to the objective after **Photograph dead actor**. The pick-up keeps its hide and respawn settings.

## Key input objective

In **Add objective → Optional → Events → Key input**, choose **Press key** or **Type letters**. The second mode accepts 1–16 letters A–Z, without case sensitivity. An incorrect letter resets progress. Disable **Show letters on HUD** to give your own clue in the objective text. The usual time limit applies. One active player can complete the step for the team. Only the completed answer is submitted.

## Placing in the classic style

Actors, vehicles, pick-ups, objectives, starting points, waypoints and objects are placed and moved from the keyboard. New things appear in front of you, moved things start where they are.

- **Arrow keys** move, as seen from the camera. A tap is one small step; hold to glide. It follows the ground.
- **Q / E** rotate, **Page Up / Page Down** change the height.
- **Shift** is fast, **Alt** is exact.
- **Space** confirms and returns to the menu. **Shift + Space** places and keeps going. Waypoints always keep going, and **Backspace** removes the last one.
- **F** goes back without placing.

You can still walk with W A S D and look around with the mouse while placing. With objects, W A S D fly the camera, **T** puts the object on the ground and **G** makes it follow the crosshair.

**Objects/Effects → Add Object → Object By ID** takes any GTA object ID (321–19999), for objects that are not in the lists. Press **Space**, type the ID and press **Enter**.

## Objectives on the minimap

- A checkpoint is on the minimap even when its marker is invisible. Turn off **Show on minimap** in its options to hide it completely. Invisible checkpoints saved before this option stay hidden.
- When an objective is inside a building, a player outside sees the closest entrance. Inside, they see the objective.

## Player routes in interiors

The first point decides which interior a **Player route** or a walk of the player's sequence is in. Go to the interior (**Browse interiors**, or **Go to objective** on a Teleport player), then place the points. To move a route to another interior, remove its points with **Backspace** and start there. Put a Teleport player or a doorway before it in the mission, so that the player is inside when it starts.

## Choosing animations in the classic style

Open **Animation** in an actor's form, an action queue step or a step of the player's sequence. The animation under the cursor plays at once on the actor. If you can't see him, or he sits in a vehicle, a double with the same skin shows it beside you and disappears afterwards. **Space** chooses the animation, **F** goes back without changing it.

## Placing someone on a vehicle

**Glue position** for an actor and **Place visually (camera)** in Glue player to vehicle and Mounted gunner work the same way in both editor styles. The character moves with the gizmo as you place it. For the player it is a double with the mission's skin, which disappears when you finish.

- **Left mouse button:** put the character where you aim on the vehicle. Hold it to drag.
- **Arrow keys:** left and right along the red axis, forward and back along the green one. **R / F** or the wheel: up and down along the blue one.
- **Q / E** turn, **Z / X** and **C / V** tilt. **Alt** is exact, **Backspace** resets.
- **Enter** or the right mouse button saves, in the classic style **Space** too. **Delete** cancels.

## Lowrider challenge

In **Add objective → Optional → Vehicles → Lowrider challenge**, each player bounces a car in time with a song and has their own score to beat.

1. Choose a car under **Vehicle ID** and a **Song**: a track from the mission's `audio/` folder or a direct, Google Drive or Dropbox link. YouTube links cannot be used, because the game cannot read or time them.
2. Click **Make the moves from the song**. The song plays once at double speed while the editor listens for its beat. Or click **Record the moves by playing along** and tap the arrow keys or W A S D. **Enter** keeps the recording, **Backspace** cancels.
3. Click **Test** to play it. Set **Difficulty** (how exact the timing has to be, and how many moves the generator makes) and **Score to beat**. Make the moves again after changing the difficulty or the song.
4. In co-op, every guest gets a copy of the host's car with the same colours, tuning and model. **Player 1–4's car** sets where each one stands. Without a spot, a car stands 4 m beside the one before.

The server fits hydraulics to every car. **Rival opposite the host** adds an opponent who plays the same moves. Choose its gang, car, spot and **skill** (the score it usually makes). It has good and bad days and is never perfect. A player wins with at least the score to beat and at least the rival's score.

Won by: the player alone, 1 of 2, 2 of 3 or 3 of 4 players. Players who leave are not counted. If the song does not load for someone, the moves still come, in silence.

## Fist fights, dialogue boxes and riot mode

- **Actors → Combat and behaviour → Melee difficulty**: **Hard** makes an enemy or friend attack without pause, use special moves, block most hits from the front, hit harder and shove people away, who then stumble for 2 seconds. **Fighting style** chooses the special moves of a Hard actor. **Melee damage (%)** scales the blows of Regular and Hard actors (100 = the usual damage of that difficulty). Hold aim to guard against special moves.
- Hard actors do not wait for their turn while **Settings → Combat → Melee attackers** is on Auto. A fixed number still applies to them.
- **Actors → Dialogue box (optional)** shows a line above the actor's head when a player is within the distance you set. **Gone after objective** removes it for good once that objective is done.
- **Settings → World → Riot mode**, or the **Riot mode** objective: people on the street fight each other and the players, and drivers speed and ignore red lights. It needs traffic or pedestrians in the mission. There are no fires or other effects.

## Cutscene timing and copied frames

**Slow motion** in a cutscene plays the world slower during that shot (gentle, slow or very slow). The shot keeps its length. **Copy last frame and camera settings of the previous cutscene** starts the shot where the previous one ended, with its field of view and other camera settings.

## Server preferences

Edit [gamemode/config.lua](gamemode/config.lua) and restart DYOM. Set `registration = false` for a closed group. The panel limits attempts to five per 30 seconds by default. Menu language follows MTA, with `pl` and `en` overrides. Configure the editor spawn point, first dimension, panorama duration and fade there. For optional music, supply your own local file, add it as a `<file>` in `meta.xml` and set `music` to its path. No music is bundled for the menu. `sharedEditor` is the number of the world that designers share. Set it to `false` to give everybody a private world.

## Vehicles and retry points

In a Legacy mission, **Telecar** creates the objective car and puts the host in the seat saved in the DAT. **Enter car** and **Sit in car** use an existing car. A passenger riding with an NPC can complete a Legacy car objective. The host must take the assigned car through the following markers. [The Legacy feature map](LEGACY_DYOM81.md#vehicles-and-seats) explains the search radius, reservations and timing.

In an editor mission, **Enter vehicle** requires a confirmed driver. An actor assigned to enter a car walks to the door by default. Choose **instant** for immediate placement. When reordering objectives, the editor updates actor sequence and step numbers. An objective that depends on a group change may have to wait for the actor to finish preceding steps. A required pick-up that disappears must be guaranteed by earlier objectives. The validator considers all overlapping groups and ignores options that could not spawn in time.

Before replacing a vehicle with a smaller model, reassign any actors and co-op objectives using seats the new model lacks. Use **Glue position** to reposition an attached actor. **Go to** follows the current placement of a seated actor, hitched trailer or attached object. Turn off **Settings → World → Waypoint guides** to hide waypoint markers and recorded route lines.

Copy a towing vehicle and its trailers together to keep them attached to the copies. This also works for trains. If you duplicate a trailer alone while its hitch is occupied, the copy starts detached.

For a new race, finish recording the course to insert the objective. Cancelling the recorder leaves the list unchanged. To replace a recorded vehicle route with manual waypoints, clear the route in the objective details and apply the change first. For a train or tram, record a ride before choosing **Recorded ride**.

Race checkpoints follow the recorded route at the chosen spacing. The course can span up to 4,096 spacing intervals per lap. For a longer recording, increase the checkpoint spacing. Leave the finish area before crossing it again to complete another lap.

After a failure, the host presses **R** to resume from the last checkpoint, **T** to restart from the beginning or **N** to leave. Without a checkpoint, **R** restarts the mission. When payouts are enabled, each remaining participant receives the full approved reward.

## Verification

Run the Lua 5.1 tests from the project root with `for t in tests/*.lua; do lua5.1 "$t" || exit 1; done`. The tests simulate MTA. Before deploying, connect two real clients with `debugscript 3`, check registration and login, scroll a long actor form in both directions, open a drop-down, drag the scrollbar, switch panorama, test simultaneous editors at the same location, play and retry an F3 test, invite a partner and reconnect as the guest. Check camera, cursor, character visibility and return location after leaving each mode.

The binary fixtures in `tests/legacy_vehicles.lua` run without external missions. For the three sample-based tests, set `DYOM_SAMPLES` to a directory containing the original `DYOM1.dat`, `DYOM2.dat`, `DYOM3.dat` and `DYOM5.dat`. Run `tests/lua51_limits.lua` with Lua 5.3 to check the Lua 5.1 compiler limits.

## Mission assets

Imagine a mission where a detective hands you a photograph and asks you to find the car in the background. You can now give the detective a custom skin, show the photograph on screen and put that particular car on the street alongside ordinary GTA traffic. The mission folder keeps those files together with your dialogue, music and translations.

### Getting started

The server accepts a `mission.json` of up to 1 MiB. If a save or copy exceeds this limit, shorten recordings or reduce the mission size. The previous file stays intact.

Save your mission, then open its folder under `missions/` on the server. You'll find `mission.json` and a set of optional folders. Each folder contains a short `README.txt` with examples. The editor leaves your notes intact when you save again and keeps these guides out of the file pickers.

If you're updating an older mission, save it once to create the missing folders. You can keep playing existing missions without adding any files.

### Giving a character a new look

Place a matching pair of files, such as `detective.dff` and `detective.txd`, in `actors/`. Open **Browse skins** in the **Actors** or **Player** tab, choose **Mission skins** and click **Refresh**. Select the detective, rotate the preview to check the model and click **Use skin**.

The **Player** tab sets the starting skin. Random skins for co-op guests come from the standard GTA catalogue.

To change the whole team's appearance during a mission, open **Teleport player → Select skin**. Pick a GTA skin or choose **Mission skins**, select a model by name and click **Use skin**. Click **Reset** to leave each player's current skin unchanged. In the classic menu, highlight **Player skin** and press **Space** to browse or **Left** to reset. Confirm with **Apply changes**.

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

Place `24_Red.dff`, `24_Red.txd`, `24_Blue.dff` and `24_Blue.txd` in `weapons/`. Use the weapon ID (`24`) as the prefix. The model ID (`348`) is listed for reference. Click **Mission files → Check mission files**. In **Actors → Combat and behaviour → Weapon**, choose Red for one actor and Blue for another, then apply each change. In the classic menu press Space on **Weapon**. Select the ordinary entry to restore the GTA appearance.

**Player → Main weapon** and **Player → Select equipment** set the starting appearances for co-op players. Choose a variant in **Pick-ups → Contents → Weapon** or **Vehicles → Trunk**. The model appears in the open trunk and stays with the weapon when another player takes it. Placed pickups and weapons dropped by actors keep their selected appearance when collected. Actors with random weapons use the original models. The ZIP includes all pairs, while gameplay downloads only selected variants.

### Adding sound, pictures and translations

For recorded dialogue or music, place MP3, OGG or WAV files in `audio/`. Open **Mission files** and click **Refresh audio**. You can then use a track as background music, play it during an objective or cutscene, or attach it to a sound source in the world.

For a still image or animation, place a PNG, JPG, JPEG or GIF file in `images/`. In the **Show picture** objective, click **Files**, select the image and use **Preview picture** to check its position and size. You can choose how long it stays on screen and whether the objective waits for it to disappear. Existing web links still work.

For your own animations, place an IFP file in `animations/`. Its name becomes a new block in the animation browser with every animation in the file, for actors and for the player.

### Adding files from links

Files can also come from Google Drive or Dropbox. Open **Mission files → Files from links (Google Drive)...**, paste a link and add it. DFF and TXD files need the type chosen (actor, vehicle or weapon) and a link each. Animations (.ifp), pictures and audio are recognised by themselves. A file can have up to 2 MB; copy larger ones into the mission's folder. The server downloads the file once into the mission's folder and keeps the link in the mission, so a mission that arrives on another server as `mission.json` alone fetches its files when it is started. Pictures of **Show picture** objectives given as a link are downloaded at the same time, before the mission begins.

Share each file with **Anyone with the link**. Folder links and private files are refused. A mission can have up to 64 links. The server needs permission to download. Run this in the server console:

```text
aclrequest allow dyom_mta function.fetchRemote
```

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

If you disconnect, use `/dyomrejoin` to return. Your teammates can keep playing while your files load. You normally appear beside the host. During a cutscene you join the current shot. You keep checkpoint arrivals, individual pick-ups and their respawn timers. If the team completed a collection while you were away, you can still take your copy while it is available. The mission credits missing prerequisites once they disappear. Five minutes without download progress ends the rejoin attempt. A slow transfer can continue as long as it keeps making progress.

Recording is off by default. Enable **Auto-record** under **Replays** to record missions. Recording begins when you spawn, so loading time no longer counts towards the recording limit. Replays use the original GTA models.

### Sharing your mission

Run **Check mission files** before sharing. It can identify a missing texture, an invalid file header or a picture that has been moved. **Save copy** and **Export ZIP** also check whether the mission still has the models and pictures it refers to. The editor generates the model catalogues for you.

Models and pictures share a limit of 128 files and 64 MiB per mission. Each DFF or TXD can be up to 12 MiB, and each picture can be up to 4 MiB. Audio has its own allowance of 128 files and 64 MiB.

Use models from trusted sources and test them in game before sharing. File checks can't tell you whether a vehicle's seats line up or how it behaves when another player takes the wheel.

## Combat AI

In either editor open **Settings → Combat**. **Enhanced** is the default for new missions and older files without a mode. **Classic** restores the earlier timing and targeting rules, disables melee queues and ignores styles. Switch back to Enhanced to reuse the saved values. The choice of editor is independent of the combat mode.

**Melee attackers** applies separately to each target. **Auto (2-5)** allows two attackers. At six contenders it allows three for armed or mixed groups, four for unarmed groups and five for unarmed groups of twelve or more. Choose 1–6 for a fixed limit. Only one chainsaw can occupy a slot. Waiting actors spread out 4–6 m around the target where their post permits it. Unarmed groups of six or more shift within 2.5–4 m. Nearby waiters take turns after two confirmed hits, three seconds from the first swing or one chainsaw attack. Enhanced actors cannot hurt members of their own faction with melee attacks.

In Enhanced, Legacy actors who start with fists or a melee weapon can chase visible targets beyond 8 m from their starting point. The 8 m limit applies when a Legacy gunman runs out of ammunition. Guards can finish a swing near the post boundary and pursue a target back inside it.

Use **Actors → Combat and behaviour → Combat style** or **Edit Actor** in the classic menu. Leave **Behaviour** set to the actor's actual assignment.

| Style | What changes | Memory |
| --- | --- | --- |
| Balanced | Standard approach, melee timing and cover chances | 3 s |
| Aggressive | Sprints sooner, closes to a shorter distance and uses faster melee timing | 6 s |
| Defensive | Favours cover, keeps more space and uses slower melee timing | 4.5 s |
| Supportive | Favours cover and helps an Ally Hold protect the player during combat | 5 s |

Defensive and supportive tactical actors below 30% health seek cover when at least half the group has fallen. After six seconds without a threat they resume their task. Legacy behaviour and imported DYOM 8.1 actors do not use morale. Imports receive balanced defaults in memory and leave the source file untouched.

Enhanced shooters can open fire before reaching their preferred distance. Shotgun, Sawed-Off and Combat Shotgun have AI firing limits of 22, 16 and 25 m respectively. Pistols use 30 m, SMGs 35 m and assault rifles 45 m. Mobile enemies can adjust their position between bursts. Get out of a chainsaw's path as it winds up. A miss leaves a longer opening. Snipers hold position, so set **Attack radius** to cover the intended line of fire. Put mission-critical battles within 140 m of the host and keep the actors streamed in.

During play the host can toggle `/dyomcombatdebug`. Actor labels show the role, state, target, time until the next attack and occupied slots. The header samples frame and AI time, visibility checks, total client network traffic and accepted versus observed saw contacts. The overlay also shows friendly melee blocks, raw damage events, damage scaling for the host and the last NPC death. Imported Legacy missions scale enemy damage to 25%. Editor missions use 50% even for actors with Legacy behaviour. Use `/dyomsyncdebug` for ownership and remote movement.
