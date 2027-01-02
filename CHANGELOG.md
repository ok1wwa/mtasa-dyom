# Changelog

All notable changes to the DYOM-style mission creator for MTA:SA.
Versions match `meta.xml`. Changes below are untested in MTA unless stated otherwise.

## Unreleased

### Added

- Edit several selected actors, vehicles or pick-ups in one form: weapon, ammo, health, group, behaviour, accuracy, melee difficulty and more. Fields left alone stay as they are in each row, nothing changes if one row would become invalid, and it is one undo step. Right-click menu, side panel button, and "Edit Several Actors / Cars" in the classic menu.
- Click an actor, vehicle, pick-up or object in the world to open its settings (Ctrl + click selects several). With the menu closed, E edits what is in the middle of the screen, up to 45 m away.
- Route drawing: T over a line adds a point between its two points; points show their height above the ground and travel time; parts of a vehicle route that go through a wall, the ground or a mission object are drawn in red and named when saving. Shift places a waypoint of an actor or the player between the two nearest ones.
- Publish checklist: a description, at least one tag and one complete run by the author. The server checks it too. Missions published before keep their status.
- Failsafe key (F6, can be changed in Settings): hold it to pass an objective that is stuck. Host only, not in cutscenes, from 5 s after the objective began; the run pays no reward and does not count as the author's own run.
- Teleport player now uses the Player start skin browser in both editor styles. Select a GTA or mission skin for the whole team, or leave each player's skin unchanged.
- Tap Space to skip one cutscene or hold it for one second to skip consecutive cutscenes in MTA:SA DYOM and DYOM Legacy. In co-op only the host can skip. During a hold, everyone sees “Skip cutscene” and a progress ring centered together at the bottom of the screen. The ring fills clockwise from the left.
- New actors, vehicles, pick-ups and objects spawn at the objective placed last (the last objective after loading a mission, the mission start when there is none). Spawn at objective can still be changed before or after placing; a default that would come after the row's hide or protection objective falls back to the mission start.
- F9 help window with tabs: Welcome (what MTA DYOM is, the Discord link discord.gg/HWQC9KeG9D and how to report bugs), Editor (current shortcut keys and the basics), Events, Player, Actors, Vehicles, Pick-ups & objects, Police & traffic and Playing. Each feature and every objective is explained in one or two sentences; the objective lists come from the editor, so new objectives appear by themselves.
- The help opens on the first menu after signing in until "Don’t show this on startup" is ticked (saved in the private interface settings). F9 or /dyomhelp opens it any time; Escape or Close shuts it, and "Copy Discord link" copies the invite. If an editor shortcut is moved to F9, F9 stays with the editor and /dyomhelp still works.
- Walking routes (actors and the player's own route): walkers hop over low obstacles, go round walls and parked cars, and sidestep when stuck. Tight indoor points still walk straight to the point. Ledges and water are unchanged.
- Robotic waypoint routes and robotic chases lie on the ground: the car pitches and rolls with slopes (up to about 35°), boats stay upright on water and aircraft level out.
- Robotic route cars give way to cars and people in front: they brake, pass beside them after 3 s and push through after 15 s. Carrec cars still push through as before.
- Burst tyres slow route cars down (carrec and robotic): one tyre 75%, two 55%, and so on. A burning wreck stops.
- Police rebuild:
  - Killing mission actors gives stars again, but mildly: about 8 enemy kills for the first star, and enemy kills alone never go past 2 stars. Killing friends costs more; bystanders a little.
  - Police cars are driven every frame by the same pursuit driver as the mission's chasing cars (road routes out of sight, feelers for walls, grip-limited turns), instead of the old whisker driver that often ran into walls.
  - Up to 4 stars, officers on foot walk to the driver's door of a car that stands still and pull the driver out. The server checks the officer, the distance and the speed.
  - Police helicopters fire at players above 3 stars: each player's own game fires a gun under the helicopter at them, in bursts, when it can see them.
- Player sequence (Player tab, "Sequence" in both editor styles): animations, walks along waypoints and jumps for the player. Each step is tied to an objective ("Play at objective", the one placed last by default) and plays once that objective has begun; steps of the same objective follow one another, and a step still playing when its objective ends finishes before the next objective's steps. In co-op every player does the step; the host's walk decides when a walk ends. The steps follow their objectives when objectives are moved or removed.
- Dialogue, message, wait, pager, phone call, cutscene and animation durations take fractions of a second (2.35 s), so a line can end exactly with its audio. Legacy DYOM keeps the lengths in milliseconds as DYOM stores them (they were rounded to whole seconds). Countdowns stay in whole seconds.
- The music preview in Mission audio follows the volume field: pressing Preview again with another volume changes the volume of the playing preview instead of stopping it.
- The player animation objective is no longer in the editor's objective lists (both editor styles and the F9 help): the Player tab's sequence takes its place. Missions that already have one, and DYOM Legacy missions, still play it.
- Lowrider challenge (Optional: Vehicles): bounce a car in time with a song from the audio folder or a link. The moves are made from the song (the editor plays it once at double speed and listens for the beat) or recorded by playing along, and can be tested in the editor. Every co-op player gets a copy of the host's car with hydraulics, on a spot of their own, and plays for a score of their own; 1 of 1, 1 of 2, 2 of 3 or 3 of 4 players have to win. A rival (its gang, car, spot and skill can be chosen) stands opposite the host and plays the same moves, with good and bad days: a player wins with the score to beat and at least the rival's score.
- Melee difficulty for actors (Regular / Hard). A Hard enemy or friend attacks without pause and without waiting for its turn, uses the special moves of the chosen fighting style, parries most hits from the front, hits harder and shoves people away, who stumble back for 2 seconds. Melee damage (%) can be set for Regular and Hard actors.
- Files from links (Mission files): the server downloads skins, vehicles, weapons, pictures, sounds and animations from Google Drive or Dropbox links into the mission's folder (up to 2 MB per file). A mission that arrives without its files fetches them when it is started. Needs the ACL right function.fetchRemote. Pictures of Show picture objectives given as a link are now downloaded in the loading phase, like the other files.
- Own animations: an .ifp file in the mission's animations folder (or from a link) is a new block in the animation browser, for actors and the player.
- Cutscenes: "Copy last frame and camera settings of the previous cutscene", and Slow motion (gentle, slow, very slow). DYOM Legacy missions play their own slow motion bit.
- Dialogue box above an actor's head (flavour text): shown when a player is close, and gone for good after a chosen objective.
- Riot mode, as a mission setting and as an objective: pedestrians fight each other and the players, drivers speed and ignore red lights, without fires or other effects. DYOM Legacy missions with the riot setting or objective use it.
- The objective number (3/12) is no longer on screen during a mission. Settings: "Objective counter" turns it back on.
- Objective list: all object objectives, Damage vehicle, Photograph vehicle, Phone call, Player route and Mission timer are now under Original. Drive route, Sequence and Animation (actors) are no longer in the list; missions that have them still play and can be edited.
- Actor window: Combat and Behaviour are one section, patrol options have their own "Patrol settings" section, the skin is below the name, Spawn at / Hide after are above Must survive, and Drop weapon and the random skin and weapon are at the end of General. The dialogue box is marked optional.
- Vehicle window: "Vehicle route" and "Train route" are always both there, one below the other. The one that does not fit the chosen vehicle is grey.
- F9 help: a new window with a list of topics, headings, and names and descriptions in two columns, in larger letters that follow the screen size and the text size setting.
- Classic menu: Edit Actor, Edit Car, pickups, objects and long objectives open on a short list of groups, with the options inside each. The groups are the ones of the normal editor, option names are shorter, and 0 is shown as what it means (mission start, never, none). Settings is grouped the same way.
- Co-op players at the start (Player tab and the classic Player page): players 2 to 4 can each get a starting point, facing and interior of their own, and a skin of their own, GTA or from the mission's folder. A skin picked in the lobby still comes first.
- Teleport player: the same for one teleport. Players without a place of their own stand beside player 1, and those without a skin of their own follow the objective's Player skin. Retries and rejoining players keep the skins.
- Classic style: placing and moving works from the keyboard. Arrow keys move, Q / E rotate, Page Up / Down change the height, Space confirms and F goes back, for actors, vehicles, pick-ups, objectives, starting points, waypoints and objects. Shift is fast, Alt exact. The keys are shown on the screen. Spots chosen with the free camera (co-op players, gunner, lowrider cars) can be moved with the arrow keys in both styles.
- Classic style: the animation under the cursor plays at once in the animation lists, on the actor being edited. If he is out of sight, in a vehicle or behind the menu, a double with the same skin shows it beside you. The chosen animation keeps playing on the actor, and Cancel brings the old one back. The list opens at the chosen animation. Works for actors, their action queue and the player's sequence.
- Everybody in the editor shares one world: designers see each other, but not what the others build, and cannot push or hurt each other. Settings > Private world or /dyomworld gives a world of one's own. The traffic preview moves to a private world while it is on.
- Design together: two players build one mission in a world of their own. Choose a mission or New mission in Co-op, invite a player and click Design together. Whoever opens a page (objectives, actors, vehicles, pick-ups, objects, or player and settings) works on it; the other one reads who is designing it and can use the other pages until it is free. Changes appear in the other editor at once. Undo takes back one's own changes only. The host is the author, and the guest's Ctrl+S asks the host's game to save.
- Classic style: Add Object has "Object By ID". Type any GTA object ID (321-19999) to place objects that are not in the lists; an ID that is not an object is refused.
- Checkpoint: "Show on minimap". An invisible marker used to be left off the minimap as well; the two are now separate. Missions saved before keep their invisible markers off the minimap.
- An objective inside a building: a player who is outside sees the closest entrance on the minimap, because interiors lie at unrelated places on the map. Inside, the objective itself is shown. Editor and Legacy missions.
- Objects are double-sided by default, in the editor and in Legacy missions, also those saved before. Double-sided rendering can be switched off for an object.
- DYOM tester (`tools/dyom_tester`), a separate resource for test servers: an AI (Claude, Gemini CLI or any program that can use files) plays missions in the game, walks, aims and shoots, checks map points, takes pictures and collects script errors. `/dyomtester play <mission>` plays a whole mission by itself and writes a report. It needs an admin's `/dyomtester on`, and DYOM answers to that resource only. It gets the published missions and the drafts of the test player only. It also lists and plays DYOM Legacy missions, tests several random ones from the DYOM website in a row with a summary, and can read and use the main menu (not to sign out, delete, publish or post).

### Menus
- Modern style of the main menu, sign in, Play missions, co-op lobby, DYOM Legacy, CJ appearance, replays, settings and developer tools: larger, sharper text (16 px at 1080p, before about 10) and one window layout with the player and server in the title. Every text size has a font of its own; one font stretched to all sizes was blurry. Classic style keeps its size.
- Bold text could come out thin: both Poppins files share one family name, and MTA always asks for its normal weight. The menus use two small fonts (Inter) with names of their own.
- Play missions: a table of nine missions with a fixed number, the count of objectives, the rating, the genre and "Draft". Sort and Tag open in place. The chosen mission shows everything on one panel that scrolls (mouse wheel or bar): description, publishing, Play, Edit, your own rating and the reviews, new ones with their date.
- A review being written stays when the list of missions refreshes.
- Long texts are cut at a readable size; they used to shrink to 74%.
- Removed the Bungee font and two menu pictures nothing used any more.

### Fixed

- Actors that were already dead stood up and died again when the player came back from an interior (or from far away). MTA rebuilds the body standing; it now stays hidden until it lies on the ground. Seen in MTA; the fix itself is not tested there yet.
- A plane or helicopter can fly a second route. It is held where a route ended, and only a player getting in let go of it; now the next route, a Legacy chase, a retry and placing a player at the controls do too.
- Helicopter routes straight up or down: a point above or below the last one was dropped, so a landing at the end of a route stopped in the air.
- "Wait for route completion" with the player far away: a car on a drawn route never moved and the mission hung. The server now moves it there unseen, as it does with aircraft. A route with one point finishes unseen too.
- Melee actors no longer fill the log with "Expected state boolean at argument 3" (setPedControlState).
- Mission planes and helicopters on a route or chase stay loaded in every player's game, with their pilots, while the route lasts (as GTA's own flyovers already did). A plane 250-300 m from the camera, such as the Ballas bomber over the airport in DYOM2's opening cutscenes, was not loaded there, so it was not drawn and could not move.
- Legacy DYOM: an objective's target that "sits in car" or "enters car" (DYOM2's Ballas bomber pilot) gets its car, its seat and the car's route or chase like any other actor. It used to stand on foot where the car was, in mid-air for a plane, with the plane left without a pilot. A seat another actor has at the same time makes the target take a free one ("Two actors share the same starting seat" no longer rejects the mission).
- Legacy DYOM missions no longer fail to load over one value the editor does not allow ("Objective #35. Invalid Radius (m)."): before the check, every such value is brought into range (numbers clamped, texts cut, unknown choices set to the default) and noted for /dyomlegacycheck. DYOM checkpoints and delivery points keep their size up to 60 m (the editor's limit is 20 m).
- Legacy DYOM objective types MTA DYOM does not know (an empty slot, a newer type) are skipped without taking an objective number: every later spawn and hide stage pointed one objective too far ("Invalid spawn/hide/protect stage on Actor ...", "Vehicle is unavailable on this stage").
- Legacy DYOM: a weather change to a weather that does not exist uses weather 0, a car to destroy or damage that was invulnerable can be destroyed, and object objectives or placed objects whose model is not an object (a ped or car ID) are skipped instead of rejecting the mission. The chat says how many features are missing and how many values were brought into range.
- Mission actors (enemies, friends, bystanders; editor and Legacy missions) get out of a burning car (under 250 health, a few seconds before it blows up) by their own doors, beside the car where it is now, and fight or flee on foot; they used to stay in until it exploded. A route the driver was on ends, followers do not climb back into a burning car, and nobody jumps out of a plane or helicopter in the air.
- A rider shot dead falls beside the bike where it is, not wherever the server last had the rider.
- Traffic only spawns on roads GTA itself puts traffic on: dirt tracks, forest and mountain roads and abandoned towns (GTA's path density about 0.003 there) get none, and Las Brujas and Aldea Malvada are off limits like the airports. In missions and in Legacy DYOM missions alike.
- Traffic peds are put on the pavement found under or over the path node, with head room above it; a spot with no ground (they dropped into it) or under a slab is skipped. Walking beside the path's line, a ped that would walk into a wall, fence or lamp post keeps to the line.
- Traffic cars watch for walls: a wall ahead of the bumper (a steep surface of the map; a road going uphill is not one) slows the car and tightens its steering onto the lane. A car pushing against something that does not give for 1.5 s backs off in sight, or is put back on its lane a few metres on out of sight.
- Plane and helicopter routes (drawn waypoints and Legacy DYOM routes) and helicopter chases no longer stop in mid-air when they fly out of the host's draw distance or the host goes far away or indoors: the server flies them on along the route at the route's speed (10 times a second while a partner is near, 4 otherwise), finishing the route or counting a lap as the host's game would, and the host's game carries on from where the aircraft is when it streams in again.
- Enemies move to cover quickly, in editor and Legacy missions: they sprint from more than 6 m, run, and walk only the last step (they used to walk the last 4 m, and guards the whole way). The last 2.5 m go straight to the spot without probing, detours, hops or sidesteps; probing the cover right beside the spot sent them round it and back, the shuffle before they took it. Once in cover, a drift of up to 1.6 m no longer sends them back to the spot.
- Legacy driven cars on their roof stay that way while an enemy is inside. Friendly followers flip back upright once out of everyone's sight and carry on.
- Pursuit and escort cars that end up on their roof, or far behind for 8 s, flip back, or are placed on the road behind the player out of sight. Police cars only flip back.
- The police only track their own officers (no scan of every ped five times a second), the wanted state is only sent when it changes, and police units that never got close in 45 s make room for new ones.
- Removed the unused legacy waypoint fallback from the vehicle route player and the old police whisker driver.
- Actor sequences: an animation after a walk waits until the actor has stopped (at most 0.8 s) instead of starting while it still runs, so the actor no longer walks on under the animation, and partners' copies no longer keep the walking gait during it.
- Actor sequences: an animation that GTA dropped (the actor streamed in late, or the clip did not start) is played again by the actor's game; a loop for as long as the step lasts, a one-shot in its first second.
- Actor sequences: an enemy that notices a player keeps the steps scheduled for an objective still to come, and the steps after them. It used to drop the whole sequence, so a step without an objective after an objective-tied one played only when no player had come near.
- An objective's sound that plays once is no longer cut off when the objective ends: it plays to its end, into the objectives that follow, as sound objects do (a new objective sound does not cut it either; at most three play at once). A looping sound still stops with its objective. A finished sound is let go at once.
- Actors getting into a car (objectives, followers, Legacy DYOM) are no longer left in the sitting pose on the road when the car moves off: once an actor has begun to open the door or climb in, the entry plays out and the actor is put in the seat, also in a car that is moving. If the car drives off while the door is opening, the actor goes straight into the seat without climbing in on the road.
- Player sequence: a walk or jump during a cutscene no longer walks on the spot. The cutscene froze the player (and could park the host hidden at the camera); a cutscene with a sequence walk or jump playing or waiting now leaves the player free, and keeps the host where they are while any sequence step is due. A walk that begins in the middle of a cutscene lets the player go first.
- Player sequence: the waypoints of its walks are drawn in the world in the editor (labelled "Player · Step n"), like the actors' sequence steps, and counted in the mission statistics.
- Classic style: after loading a mission, restoring a draft or Undo, Edit Actor and the other actions said "Not available right now." because nothing was selected. They now ask which one you mean (or take the only one there is), for actors, cars, pick-ups, objects and objectives. An empty list says so.
- Glue position (actors, Glue player to vehicle, mounted gunner), both editor styles: the character moves live with the gizmo. Before, only the marker moved. The player is shown as a double with the mission's skin, clothes and animation, which is gone when the tool closes. The gizmo has coloured X / Y / Z axes, holding the left mouse button drags the character over the vehicle, the vehicle keeps its paint and parts, and Space also saves in the classic style. Glued actors also stand on their vehicle in the editor.
- Player route and the walks of the player's sequence can be placed in interiors. They only took points in the interior of the mission start; now the first point decides, so a route can follow a teleport or a doorway. The interior is saved with the route.
- Doorways and teleports into another interior hold the player on the spot until the floor has loaded (at most 2.5 s). A movement key held through the door could walk them out of the room or through its floor. A player route that starts there waits as well.
- Editor map: GTA draws 175 blips at most and dropped the mission start and the newest items first. The start and the objectives now always have their blip, above the others; objects give theirs up first.
- Sign-in and registration: Tab goes to the next box. It skipped one, because MTA's own GUI moved on as well. Shift + Tab goes back.
- While the F9 help window is open, the menu under it no longer lights up or reacts to the keyboard.

### Tests
- air_hold: second aircraft routes, landings and cars that are waited for; air_routes: take-offs, single points and cars moved unseen.
- ai_tester: Legacy files, random missions from a stand-in website, a website that cannot be used, and drafts of other accounts. gamemode_menu: the tester reads, clicks and types on the real pages, and what it may not press.
- gamemode_menu: the lists of Sort and Tag, turning pages, scrolling to the reviews, the review field following the page, and a review kept through a refresh.

- legacy_target_vehicle: a kill target in a plane pilots it and flies its route; a taken seat gives it another. air_streaming: route aircraft and their pilots stay loaded while the route lasts.
- cutscene_skip and legacy_vehicles cover tap and hold timing, cancellation, guest permissions, rejoining, stage changes and Legacy boarding during a skip.
- legacy_known_errors: big checkpoints, unknown objective types, an unknown weather, an invulnerable car to destroy, a model that is not an object, values out of range. A run of 7,500 random DYOM files leaves only files with no usable objective.
- vehicle_bailout: actors leave a burning car beside it, by their own doors; not out of a blown car or an aircraft in the air.
- enemy_ai: sprinting, running and the last step to cover, and staying in cover after a small drift.
- route_obstacles, robot_tilt, legacy_flip, route_damage, police_rules, police_client, help_menu, traffic_walls and air_routes; pursuit_drive covers the flip and escort recovery.
- actor_sequence_settle: an animation after a walk waits for the actor to stop (and at most 0.8 s), a dropped clip is played again, and an alerted enemy keeps the steps of later objectives. actor_queue gets velocity doubles.
- player_sequence: steps at their objectives one after another, a walk that waits for the player's report or times out, a retry, a player in a vehicle, and the steps the player sequence refuses.
- objective_audio: one-shot sounds play to their end, loops stop with their objective, the music volume and mute window apply, and the preview follows the volume field. legacy_vehicles: a Legacy cutscene keeps its milliseconds.
- host_sync and follower_vehicles: an actor that has begun to get in ends up in the seat when the car moves off.
- player_sequence: a sequence walk frees a frozen or parked host; a cutscene may only hold the player still for animations. help_menu: the player animation objective is left out.
- lowrider: the moves' format, moves made from a song at three tempos, scoring, who has to win, car spots, the objective for one to four players and the player's game. riot_mode, melee_hard, flavour_text and mission_links; cutscene_skip and carrec_aircraft cover slow motion and copying the previous shot.
- coop_players: starting points, teleports and skins of players 2 to 4, their lobby order, rejoin, retry and the window; classic_menu covers the classic page.
- classic_placement: steps, gliding, ground, height and rotation, and the editor's real handlers for objectives, the start, moving and waypoints; object_editing covers objects.
- classic_animation: the actor, the double, restoring and rebuilt actors; classic_menu and editor_actor_copy cover the lists and the actor form.
- glue_editor: live movement, dragging, tilt, saving and cleaning up in both styles; objective_cancel covers the player's double.
- codesign: the real accounts, lobby and design server with two players: worlds, the queue, renumbering, changes at the same moment, undo, saving, leaving and 400 random steps. codesign_editor: the editor's hooks and the co-op menu; classic_menu and editor_layout cover the blocked page.
- minimap_blips: invisible markers, building entrances for two players, and the interior saved with a player's walk. door_landing: a held key at a doorway. classic_placement: routes in interiors. classic_menu: Object By ID. gamemode_menu: Tab as MTA's GUI handles it, and the menu under the help window. object_editing: double-sided objects.
- ai_tester: the test resource against the mission server: requests, steps, autoplay, reports, script errors, pictures and what it refuses.

## 0.9.8 - Legacy vehicles and mission fixes

### DYOM 8.1 vehicles and player actions

- Telecar (type 9) reads the seat from the DAT ammo field. Seat 0 is the driver and positive values select passengers. The objective creates its own car even when a placed car has the same model and position.
- A driver or passenger assigned to the first objective can spawn with its vehicle, keeping the route or chase. Actors at later stages can find the active car at its current position. Vehicle assignments and any redirected routes stay local to each run.
- Enter car and Sit in car (type 22) look for an existing car within 999 m of the character. Placed cars use their saved coordinates. The active mission car uses its live coordinates. The search excludes stale objective vehicles, destroyed cars and other interiors or dimensions.
- Enter car (-4) pauses for a second and approaches the correct door for up to ten seconds. Sit in car (-6) seats the host immediately. A following camera shot starts the action and a short shot finishes boarding before play resumes. Leave car (-5) affects only the host. Guests can return to their own seats after a camera move.
- Telecar and seat actions wait for a downed host, respect NPC reservations and verify the actual vehicle and seat before advancing. An unavailable seat can fall back to another passenger seat in that car. Missing cars and failed placement or exit attempts now give a failure reason. Transient failures are retried for up to 2.5 seconds.
- A confirmed passenger counts for Legacy Car (type 1). The editor's Enter vehicle objective still requires a confirmed driver. A Legacy drive-by blocks manual exit and survives objective changes and temporary camera parking.
- Subsequent markers keep the mission car assignment until the script changes or clears it. The host can ride with an NPC driver. Leaving prompts a return to the car and losing it during the marker fails the mission. Guests can share the ride.
- Marker model 5 hides the world marker. Colour −1 suppresses the radar blip. Teleporting on foot updates both health and the maximum health stat.
- Health, armour, jetpack and bribe objectives now apply their effects for each collecting player in co-op as they do in solo play.
- DAT import skips seat reservations and routes for actors that never appear. This fixes a conversion error when a hidden actor and a visible actor share a seat.
- Each driver keeps their own route or chase when several actors use the same car in sequence. A Leave car passenger never takes the wheel. A delayed exit affects only that actor.
- Telecar waits for confirmation when a door is still opening. Approaching players change doors if the selected seat changes. A failed NPC placement keeps its reservation for up to one second with retries every 250 ms. Pending boarding stops when the mission ends or fails.

### Mission files, editor and validation

- Save and Save copy check the final JSON byte count against the same 1 MiB limit used for loading. Oversized files are rejected before replacing the previous mission or copying assets.
- Reordering or deleting vehicles updates the serialized map objects, preserving the vehicle attached to each object on reload.
- Inserting, moving or removing objectives updates actor sequence starts and individual step references. Zero keeps its special meaning. The editor blocks removal of referenced stages, and validation flags steps outside the actor's available stages.
- Enter vehicle and parallel entry tasks use the lock state established by earlier Modify vehicle objectives.
- Validation checks how many hidden pick-ups earlier objectives actually guaranteed. An optional choice no longer makes every alternative count as collected.
- Kill all enemies accounts for scheduled group changes and waits for pending changes on the current stage. Actors can change groups while seated and continue to the exit step. Temporary damage protection expires with Protect through objective, including after a retry.
- Train links follow vehicle ID changes. Copying or cutting a group preserves the links between its trucks, trailers and rail vehicles. A separate duplicate detaches if the hitch is in use. Changing to a non-rail model clears the old train link.
- The editor rejects train loops, overlapping attachments to one hitch and links between rail vehicles that cannot meet in the same interior and stage.
- Validation considers overlapping pick-up choices together. Future spawns and items held by protected actors cannot satisfy a requirement too early.
- Play from selected rebuilds persistent vehicle modifications, time of day, weather, police settings, active map objects, mission item ownership and prior required pick-ups. When several choices were possible, the test uses the first eligible IDs in the list. Skipped actions grant no pick-up effects or payouts.

### Mission progress, retries and co-op

- Police, traffic and map objects use the running host's mission. These objectives advance on the server without a client round trip or temporarily changing a shared objective into a cutscene.
- Carrec playback is bound directly to the routed vehicle. Retry restores the recording, elapsed playback time, speed, loop and recorded shot progress. Pending boarding orders retain the assigned driver and any deferred route.
- Actor walks resume with their passed waypoint count and a fresh movement ID. Checkpoints restore wanted stars, heat, limits, lock, police status and pursuit timing. Bribes and Pay ’n’ Spray preserve the mission's star ceiling.
- Rejoining after a completed player route leaves guest controls and visibility intact. Returning guests receive current parallel tasks, interaction prompts, object targets, inventory, waiting status, race progress and wanted state.
- Vehicle placement skips a guest whose rescue window has expired. A pending rescue still waits. Restarting with a disconnected guest preserves individual pick-ups. A delayed teleport correction cannot undo a later vehicle placement.
- A route ending near its start waits for intermediate waypoints. Race checkpoints and finish lines use the segment travelled between samples for players and rivals, with the same time and speed bounds as ordinary checkpoints.
- Updated the Legacy feature map, English guide and Polish instructions, including boarding defaults, stage references, retry keys and payouts.
- Scripted placements verify the actual occupant, car and seat without waiting for a second entry event. Retry restores confirmed seats and guest car assignments. Late route or camera messages from an earlier attempt no longer advance the current one.
- Guests keep their arrival at the current checkpoint, one-time objective pick-ups and personal respawn timers when reconnecting. A player absent or downed during a collection receives credit for missing prerequisites once those items disappear, without another reward.
- Returning guests join the current cutscene at its elapsed time and receive remaining subtitles, dialogue, the music mute setting and looping objective audio. Old speech bubbles clear when the objective changes.

### Routes and races

- A temporary delay loading the NPC driver no longer stops Carrec for the whole mission. Returning to the mission dimension restores the full playback timeline, including loops.
- Checkpoint samples belong to one run and reset on scripted teleports. The server checks crossings through the sides, top and bottom of the marker, including sloped roads. Travel over 90 m/s or gaps over one second only test the new position.
- Race gates follow the recorded 3D path at the chosen spacing, including around bends. Recordings longer than 4,096 spacing intervals per lap are rejected to bound the number of generated markers.
- Finish order within a single server update uses estimated entry times. Remaining parked at the finish cannot earn repeated laps. Standings use the distance to the next gate as soon as a gate is passed.
- Rivals must stay in the driver's seat. Race checks respect interiors and differences in height. Rival IDs above 100 and recorded routes without a separate waypoint list are supported.

### Mission editor

- In Modern, the right-hand properties pane scrolls 14 pixels per step before interface scaling, down from 26. The step drops to 9 pixels near either end. A single target per frame prevents the native pane and the editor from adding their movements together. Dragging the scrollbar still works, and an open combo box keeps the wheel.
- Modern lists and Classic move one row at a time. Both menus ignore repeat wheel events in the same direction for 60 ms and allow an immediate reversal. Classic keeps the keyboard or wheel selection under a stationary mouse pointer.
- Up, Down and dragging now use the same objective order. Stage references, music mute and resume points, attached objects and clipboard references follow their targets. The editor rejects incomplete orders, reversed stage ranges, sequences after an actor disappears and ID lists that would exceed their field length.
- Text fields keep Delete, navigation and clipboard shortcuts. Row shortcuts support both Ctrl keys and leave AltGr available for typing. A blocked row change preserves the start of the next Shift selection. Unapplied changes to actors, vehicles, pick-ups and objects are protected when testing, saving, undoing or switching missions. Finish placement before starting a test.
- Undo and redo tolerate the GUI restoring defaults or changing JSON key order. New and recovered missions clear the old selection, placement and clipboard. A delayed save response cannot switch a new document back to the previous package.
- Local recovery verifies a temporary file before rotating the five newest drafts. It checks the newest copy on disk before skipping a duplicate write. Interrupted writes, damaged files and failed cleanup no longer displace the last good drafts. Automatic snapshots skip open inspector forms.
- Creating a race waits for a successful course recording. Cancelling leaves the objective list alone. Race courses use their own recorder. Clear route in either inspector takes effect on Apply. A refused, cancelled or invalid vehicle recording preserves the previous route and form. Manual waypoints require clearing the active recording first.
- A leading train or tram set to Recorded ride requires valid frames. Attached trains and carriages follow their leader. Train recording blocks conflicting editor tools, and clearing a ride updates the displayed train mode.
- Changing a vehicle model checks its existing route, recorded ride and workshop parts. Actor changes check group, behaviour and action timing. Late catalogue and animation callbacks cannot edit a different selection. Animation previews recover when the game window returns. Corrected the Reset appearance label.
- Classic preserves equipment slot 0, prevents conflicts with the primary weapon, accepts health from 1 to 200 and handles dependent fields and typed values consistently. Mission actions follow the selected file across list refreshes. Changing selection cancels pending confirmations.
- Object saves check the complete list before replacing any row. Invalid entries cannot silently renumber later targets. Long names keep complete UTF-8 characters. Object objectives exclude cameras, effects and sounds, and check visibility of the object and its vehicle at the selected stage. Detach and dismount no longer require a vehicle ID.
- Ground snapping accounts for object rotation and scale. Moving an attached object edits its offset on the vehicle. Route editing preserves waypoint orientation, previews rotation in place and discards cancelled changes in free camera and Classic.

### Right panel and editor previews

- Opening a section keeps its header in place when the form grows. Collapsing a section and dragging the scrollbar stop at the last visible field. Switching to a different actor, vehicle, pick-up or object starts at the top. Applying changes to the same entry preserves the scroll position. Hidden train and route controls no longer extend the pane or block Apply.
- Changing missions clears previous search filters. Undo and redo retain them. Filtering or pasting above an edited actor keeps its draft with that actor. Selecting a nearby entity or adding one from the catalogue reveals it even after a search.
- Actor forms and stage edits check vehicle availability, seat capacity and overlapping seat assignments. They also check glue and seat conflicts, pick-up carriers, protection stages, animation pairs, dual weapons and weapon variants. Existing outfits keep their stored order, and older actor groups use the same conversion as the server.
- Vehicle model and stage edits check existing assignments, including actors, attached objects, trailer links, objective routes and separate co-op seats. The editor checks batch changes together before applying them. The preview keeps workshop colours and parts across model refreshes. Empty trunk slots disable the amount field, and health and armour use points.
- The pick-up panel shows the model determined by the selected type or weapon. Returning to Object restores a manually entered ID. An object with model 1242 stays an object. Inactive ammo and amount fields no longer block Apply. Missing selections in the actor and vehicle panels no longer silently reset to default choices.
- Attached object previews follow the vehicle, including offsets, rotation and interior. Cancel restores the saved placement. Invalid replacement models are rejected. Clearing an empty route or detaching an already detached object leaves the form unchanged. Go to and objective markers use the current position of seated actors, hitched trailers and attached objects. Move directs attached actors to Glue position.
- Route recording uses vehicle IDs from the mission, independent of temporary workshop vehicles or missing preview elements. Replacing or clearing a recording updates its line immediately. Recorded routes no longer show an extra line through their simplified waypoints. Waypoint guides controls both the route lines and their waypoint markers.

### Jetpacks, forklifts and cutscenes

- Jetpack pick-ups now display model 370 as a separate object in solo and co-op. The server keeps the item available if it cannot equip the player. This covers the underground pick-up in Machinal rift.
- In Legacy missions, a forklift can lift loose crates in front of its forks. Each client handles the physics locally. Scripted movements, attached cargo, breakable targets and editor freeze settings stay unchanged.
- During cutscenes, armed actors facing another actor at point-blank range briefly step back or sideways to make room for a shot. They keep aiming and check for walls and drops before moving.

### Verification

- Simulated objectives 91–94 of the original Machinal rift DAT in solo and co-op, including the jetpack, the following camera shot and the start of the helicopter fight. Added regressions for jetpack visibility and collection, forklift cargo and close-range shots in both combat modes.
- Added binary Legacy mission fixtures and regression tests for vehicle selection, seating, camera timing, markers, pick-ups, editing, size limits, simultaneous sessions, checkpoint restoration, rejoining and race finishes.
- Added regressions for successive drivers, delayed entry, linked vehicle copies, skipped objectives, personal progress across reconnects, sloped crossings and race timing. Checked 1,728 combinations of overlapping pick-up groups against all possible collection choices.
- Added editor regressions for wheel bursts at five resolutions, text focus, document changes, pending saves, interrupted draft rotation, objective ordering, routes, object placement, Classic forms and vehicle compatibility.
- Extended the regression tests for expanded and collapsed forms, scrollbar drags, filtering, actor seats, workshop drafts, object attachments, recording targets and guide visibility.
- 117 scripts passed in the simulated environment, including the compiler limit check. Three additional sample-based scripts were skipped because the original DAT files were unavailable. Set `DYOM_SAMPLES` to run them. Live client and server gameplay remains unverified.

## 0.9.7 - Combat AI

The 0.9.7 resource started and restarted successfully on a local MTA server. Gameplay still needs verification in the GTA client.

### DYOM Legacy and player damage

- Imported enemies from both hostile gangs and kill targets retain 60% of their original accuracy. Allies and neutral actors retain 80%.
- Imported DYOM Legacy actors now deal 25% of base damage to players, down from 30%. Missions made in the editor retain 50%. Cutscenes, free camera, incapacitation and retry prompts also protect against manually scaled damage.

### Combat settings and tactics

- Enhanced is the default for new missions and older files without a combat setting. The default actor attack radius is now 10 m.
- Balanced, Aggressive, Defensive and Supportive styles adjust approach distance, melee timing, cover use and target memory (3, 6, 4.5 and 5 seconds respectively).
- Enhanced gunmen react to individual rounds in a burst even when the shooter switches targets within the 400 ms hearing interval.
- Both editors expose **Combat** and **Melee attackers** in Settings. Each actor has a **Combat style**. Classic disables the new tactics without discarding the saved style.
- Enhanced actors react to visible threats, prioritise recent attackers, share targets and remember where a player disappeared. A server assignment no longer reveals the current position through a wall.
- Actors investigate last known positions, respond to gunfire and group alerts, and resume patrols when threats clear. Supportive allies can defend the player from a hold position.
- Wounded Defensive and Supportive tactical actors below 30% health seek cover when at least half the group has fallen. They resume their task after six quiet seconds. Legacy behaviour and imported actors are exempt.
- AI firing limits are 16 m for the Sawed-Off, 22 m for the Shotgun, 25 m for the Combat Shotgun, 30 m for pistols, 35 m for SMGs and 45 m for assault rifles.
- Gunmen fire according to their weapon, move around blocked shots and replace failed cover. Snipers use their attack radius. Shotguns can open fire before closing in. Mobile shooters adjust their distance between bursts and pause their advance under fire.

### Melee combat

- Choose a fixed limit of 1–6 attackers per target or Auto. Auto starts at two slots. At six contenders, armed or mixed groups get three and unarmed groups get four. Twelve or more unarmed contenders get five.
- Only one chainsaw can occupy a slot per target. Nearby waiters rotate in after two confirmed hits, three seconds from the first swing or one chainsaw attack. Waiting actors spread out at 4–6 m, or 2.5–4 m for large unarmed groups, where guard boundaries permit.
- Melee attackers take turns around each target. Chainsaws have a warning, limited turning, an active window and recovery. Each attacker can damage the same victim with a saw once per 250 ms.
- In Enhanced, Legacy brawlers can pursue a visible target beyond 8 m from their start, including in imported DYOM missions. Legacy gunmen who run out of ammunition retain the 8 m limit. Guards finish swings near their post and can pursue inward. Crowds spread out, rotate attackers and avoid jumping in place. Combat styles affect melee spacing and timing.
- Guards can follow a target along and across their post. Downed melee attackers release their slots until they get up. Short-range attackers keep the target in sight while waiting, and a slower ally no longer delays a chainsaw warning.
- Enhanced melee attacks no longer damage allied actors, including in Legacy.

### Vehicles and objectives

- **Drive route** now offers **Carrec Path** to record a drive alongside drawing waypoints with the free camera. Use **Stop** to end a running route.
- **Wait for route completion** delays the next objective until the end of a pass. Looping vehicles continue after the first lap. The default starts the next objective immediately.
- **Enter vehicle** waits for the actor to board by default. Turn off **Wait for actor to enter** to continue the mission while the actor approaches and boards.
- In **Vehicle settings → Driver AI → Follow player**, set **Follow distance** with the slider or type a value from 1 to 50 metres. The distance is measured between bumpers at rest and defaults to 2 metres. Drivers leave more room at speed. **Sequence → Drive follow player** can set a different distance for the task. **Attack player** still allows ramming.
- Escorts form a convoy. The first driver follows the player and each subsequent driver keeps their own gap to the vehicle ahead, including its trailer. Drivers starting side by side yield to the lower actor ID.
- Select a trailer in **Vehicles → General → Attach to** and choose a compatible towing vehicle. The editor immediately shows the hitched trailer and moves and rotates it with the truck. **None** restores its separate placement. In missions the trailer couples when both vehicles appear. Retry points preserve whether it was hitched.

### Co-op, diagnostics and testing

- Large groups stagger target searches. Co-op reports stay within packet limits, including when 30 actors see four players. Busy actors share the movement channel with the rest of the group.
- Added regression tests for combat, Legacy balance, co-op sync, editor controls, convoys, trailers and route completion. Added a combat benchmark, comparison script, updated guides and a [plan audit (PL)](docs/Combat-AI-0.9.7-audyt.md).
- Hosts can toggle `/dyomcombatdebug` to see actors' decisions, timing, slot counts, saw hits, damage scaling, NPC deaths, frame times and traffic. [Test results and in-game checklist (PL)](docs/Combat-AI-0.9.7.md).

## 0.9.6 - Snow Mode and mission improvements

### Snow Mode and world settings

- **Snow Mode** replaces map textures without changing the weather or vehicle handling. The Legacy host can enable it for the team, including random missions. Players who rejoin receive the current setting. Textures and mappings come from Iron’s SnowMod 1.0.0.
- Both editors group **Snow Mode**, **Show mission time on completion** and **Waypoint guides** under **Settings → World**. Snow defaults to off for new missions. Existing missions keep their settings. The Legacy switch applies only during Legacy missions.
- **Editor → Settings → World → Show mission time on completion** displays the elapsed time below **Mission passed** in the same font and colour as the mission author's name. The author can turn it on for everyone, even in missions without a timer.
- The mission clock advances one game minute per second from the chosen start time or the time set by **Change environment**. The editor preview stays at the selected time.
- Mission time and weather settings override Developer Tools previews. Entering `21:30` in **Hour** fills in the minutes too. Classic settings also update **Minute**.
- **Air traffic** adds background planes without collisions in outdoor missions with traffic enabled and positive car density. Co-op players share the same flight path.

### Mission editor and objectives

- Pick-ups now spin at their in-game size while placing, moving and editing them. Custom weapon models and scale settings use the same animation as mission play.

- The editor starts on Grove Street at (2488.550, -1668.836, 13.344). The Player tab calls the starting weapon **Main weapon**.
- Player and Settings fields use consistent label spacing. Clothing controls are dimmed for actors who do not use CJ’s skin.
- In **Add objective**, select a name to see what the objective does and which options you can set. The description appears below the list.
- The editor context menu lists objectives for **Spawn at objective** and **Hide after objective**.
- **Parallel objectives** can use two checkpoints with separate coordinates and interiors.
- **Apply changes** appears only when the actor, vehicle or placed item differs from its saved values. Selecting the same value or undoing an edit no longer triggers a prompt.
- Object previews respect collision settings.
- **Fast checkpoints count.** A checkpoint is checked every 150 ms; at speed a car could be before it at one check and past it at the next, and the mission did not advance. The line driven between two checks now counts too (up to 1 s apart and 90 m/s, so a teleport or a lag spike does not). A checkpoint that starts while the car is already passing through it counts as well. This applies to every "go to" destination (checkpoints, deliveries, drive-to and parallel tasks), in editor and DYOM missions.
- Vehicle entry objectives wait for the player to occupy the required seat. Cancelling entry or taking a passenger seat when the driver is required no longer advances the mission. Legacy **Leave car** retries failed exits and waits for the required players to get out.
- **"Touch object" notices the player against the object.** It used to count only standing on the object or being within about 2.6 m of its origin, which a door or a wall-mounted object (DYOM4's hostage-room door) may never give. The player's game now measures against the object's shape: on foot within 0.75 m, in a car within 2.2 m.
- **Object objectives use the mission that is starting.** The mission a start prepares always wins; without one, a mission validated in the 100 ms before the start is used rather than the host's previous one. (The first version of this compared a missing time and stopped object missions from starting: `server_objects.lua:702: attempt to compare nil with number`.)

### Camera views and races

- **Point of view** keeps the player in control until another view starts or **End point of view** restores the normal camera.
  - **Fixed camera:** the camera stays at the spot and turns to follow the player or the player's vehicle.
  - **2D side view:** the camera films from the side and slides along with the player, who moves only left and right on the screen. Jumping, sprinting, aiming, punching and shooting work as usual. The line runs across the view, through where the player stands when the view comes on. Enemies on foot are kept on the same line, so fist and melee fights meet.
  - **Aim assist** (on by default, with a range): while aiming, punching or swinging a melee weapon, the player turns to the target enemy (melee: within reach) and aims at it. A red marker shows the target. **Mouse wheel** or the next / previous weapon keys switch to the next or previous enemy; otherwise the nearest is used.
  - Cutscenes, the camera weapon and scoped weapons take the camera back while they are used. Retries, testing from an objective and co-op players who join late get the view that is on.
  - Untested in MTA: aim assist uses setPedAimTarget on the player, and 2D movement drives the player's walk control from the script.
- **Race objective,** like Cesar's and Wu Zi Mu's races, run on recordings only:
  - The course is the race's own recording: adding a race (or **Place waypoints** on a race) records it. Drive it in the vehicle you sit in, else the first rival's vehicle, else an Infernus; a train records a train ride, for races on the rails. Car recordings last up to 3 minutes.
  - The checkpoints are laid along the recording, one every **Checkpoint every (m)** (60 m by default), with the finish at its end. Laps go round them again.
  - Rival actors are listed by ID and sit at the wheel: of a car with its own recorded route, or of a train that drives or has a recorded ride. That way a race can be against a train, or in trains. Their vehicles wait for the race, and play their recording after the countdown (everyone held still).
  - Red race checkpoints point at the next one; the last one is the finish flag. The screen shows the place, the lap and the checkpoint.
  - The race is lost as soon as enough rivals are home that the place can no longer be reached. A rival who leaves the car or is wrecked drops out.
  - Checkpoints count in a vehicle only, unless the author allows on foot. In co-op the players race as a team.

### Trains, boats and recorded routes

- **Trains and trams** include Freight and Brown Streak engines, carriages, wagons and the San Fierro tram. Place or move them near a railway to select the track closest to the cursor, including parallel tracks. The mission uses the same placement method because MTA disables `setTrainTrack`.
- In the **Train** panel, choose **Stand still** for a player to drive, **Drive along the track** at 5–200 km/h in either direction, or **Recorded ride**. Trains follow the rails through bends.
- **Record train ride** puts you at the controls for up to five minutes. **Enter** saves and **Backspace** cancels. The host adjusts speed to keep the train on schedule without jumps. Use **Repeat the recorded ride** to loop it or **Clear ride** to remove it.
- **Attach behind vehicle ID** couples a carriage or second engine to the train ahead once both exist. Place it directly behind the train on the same track. Coupled vehicles follow the lead engine and have no independent ride settings.
- **Carrec** records tank cannon fire and aircraft weapons. Other recorded vehicles follow their routes in sync while you record. Press **G** to preview an unsaved take alongside those routes. Custom vehicle models stay visible during recording.
- **Boats** follow recorded, drawn and older driver-controlled routes at their floating height, with natural pitch and roll. Freecam places waypoints on the water. Boats return to the surface after getting stuck. Legacy boats now follow route points too. Legacy route restrictions still apply to trains, trailers and RC vehicles.

### Menus and DYOM Legacy library

- **Classic** brings the original translucent panel, gothic title, blue hover menu and help box to sign-in, every main menu page and Developer Tools. Controls and layout stay the same.
- Switch between Classic and Modern in the bottom left of the sign-in screen or main menu. **Settings → Menu style** also applies to the editor.
- **Play missions** now includes a **My missions** filter next to search. **New** and **Edit** sit above **Play** and **Refresh**. The main menu is one row shorter.
- Right-click a mission in **Play missions** or **DYOM Legacy** and choose **Delete** to remove it immediately. Escape or clicking outside dismisses the menu. Legacy also recognises administrators in groups with the **Admin** ACL.
- The Legacy menu pairs **Play** with **Refresh**, **Invite** with **Player skins** and **Browse online** with **Random online**.
- **Browse online** lists DYOM missions by page. Select a mission twice or choose **Download & play** to start it or open a co-op lobby. If the server cannot reach the website, the client can request access to dyom.gtagames.nl. Missing or incompatible missions report an error without starting a random mission. The browser has yet to be tested against the live website.
- Search by name after a short pause or press **Enter**. The browser uses the website’s search form when available and indicates when it can search only pages already loaded. Clear the query to restore the full list.
- The mission list hides entries whose files are missing.
- **`legacy/DYOM1.dat`, `DYOM2.dat`, `DYOM3.dat` and `DYOM5.dat` are no longer in the resource**, so the server loads it again. The Legacy tests that used them read them from a folder named in `DYOM_SAMPLES` and are skipped when it is not set.

### Co-op lobby and character appearance

- The Legacy lobby shows who has joined and who still has an invitation pending.
- Legacy invitations work from the editor.
- **Player skins** in Co-op, DYOM Legacy and `/dyomlegacy` lets the host configure players 2–4 before inviting them. Guests can choose their own skin while their slot is on Mission default. The actor browser supports GTA models and custom skins from the mission or `legacy/actors/`. Random skins for guests temporarily overrides individual choices. Retries and reconnects keep the resolved skins.
- CJ wears a white tank top in the editor and both skin catalogues. New skin 0 outfits and Reset appearance use the white top, jeans and sneakers. Explicit outfits and random Legacy clothing are preserved.
- Legacy randomises CJ’s build, clothing, hairstyle or hat and accessories once per run. CJ actors share the host’s appearance. Guests keep individual looks. Retries and reconnects preserve them.
- Compact name tags replace the default overhead display and prevent duplicate health bars.

### Controls and Developer Tools

- **F3** tests a mission and **F4** exits or returns to the editor by default. Press **1** to switch between movement and cursor control while keeping the editor visible. Existing bindings take priority.
- **2** toggles Fly mode on foot, freeing **R** for reloading. Fly mode automatically faces the direction of travel and plays `PARACHUTE / FALL_SkyDive_Accel` during normal flight.
- Fly mode and No clip now support speeds up to 100 m/s. The default remains 18 m/s.
- **F2 → Camera tools** shares the main menu’s FOV slider. New Freecam shots use that angle and saved frames retain their own.
- In Developer Tools Freecam, press **H** to show or hide the HUD, chat and camera guides.
- Developer Tools no longer shows **Face flight direction**, **Skydive animation**, **Cinematic camera** or **Add cutscene**. Use **Freecam** to capture frames and **Objectives** to add cutscenes.

### Replays

- **Replays → Auto-record** is off by default. Enable it to record missions.
- Saved replays restore custom player and actor skins, weapon variants and mission vehicle models, including in co-op. Missing character models fall back to GTA skins. Helicopters no longer play car ignition and engine sounds.

### Pick-ups and custom weapons

- The **Pick-ups** tab shows each weapon’s HD HUD icon, including when you preview a change. Custom variants use the base weapon’s icon.
- **Weapon pick-ups** now show the same golden glow as items in the trunk. When several weapons are nearby, the glow shows which one pressing **TAB** will pick up.
- Both editors let you assign a pick-up to an actor with **Drop pick-up on death**. The pick-up appears at the death location once its spawn stage starts. The **Briefcase** and **Keycard** presets are available in the pick-up list.
- Custom weapon models carry over from pick-ups and vehicle trunks.
- Held custom weapons now show the gun even when the DFF also contains a muzzle flash. The loader removes parts on frames named with `flash` or `muzzle` and leaves other files unchanged.

### Actor sequences and combat

- **Start a sequence at an objective.** New actor setting "Start sequence / animation at objective" (editor: Animation group; "When it appears" keeps the old behaviour). The actor's action sequence, or its animation when it has no sequence, waits until that objective begins. A retry keeps the waiting.
- **Each step can start at an objective.** Every step of an action sequence (move, animation, jump, group change) has "Start at objective": the sequence waits there until that objective has begun, then plays the step. 0 starts it right after the step before, as until now.
- **Exit vehicle** lets an actor leave immediately or after a delay in an action sequence.
- **Change group** switches an actor’s allegiance after an optional objective and delay. New enemies engage nearby players, interrupting their sequence, and count towards later **Kill all enemies** objectives. Friendly followers start following. Earlier checkpoints and new runs restore the original group. Pending changes retain their remaining delay on retry. Choose **Add group** in the queue or **Add Group Change** in Classic.
- **Actor routes:** the actor's game gets the whole route at once, so actors walk through the points without stopping. They used to get one point at a time and stood at each until the server noticed and sent the next.
- **Cone of vision** requires an unobstructed view inside the cone before an enemy spots a player, even within 22 m. Once alerted by sight, gunfire or an ally, enemies look in all directions but still need a clear line of sight.
- Enemies can engage a closer visible ally even when the server assigns them a player. Actors set to break their route on sight can also react to hostile actors.

### Vehicle entry and exit

- AI drivers wait for passengers boarding their vehicle in Legacy and standard missions. Consecutive Enter vehicle objectives keep each car waiting for its own actors. Recorded routes pause during boarding.
- Legacy Enter Car (-4) now uses the same approach and door animations for enemies and allies. Sit in Car (-6) still starts seated. Standard Enter vehicle objectives default to walking when the approach is unspecified. Explicit teleport settings are preserved.
- Legacy vehicle objectives move only the host. Guests no longer automatically take passenger seats after cutscenes. A boarding passenger can try another free seat if the first attempt fails, respecting other actors’ reservations.
- **Experimental door animations** let followers and scripted actors open doors, enter or leave and close the doors in both standard and Legacy missions. They use model seat and door positions when available and leave room for nearby players.
- **Known limitations** include sudden shifts between the seat and the ground and occasional clipping through the car or nearby players.
- **Leave the car when the route ends.** Actor setting "Leave car after route finishes" (Vehicle settings): when the actor's vehicle reaches the end of its waypoint route or recorded (carrec) route, the actor gets out. Looping routes, cancelled routes and dead actors are left alone. Legacy "leave car" actors use the same exit.
- **They step out by their own door.** The driver stands beside the front left door, the front passenger by the front right, rear passengers by the rear doors; motorbike and quad riders get off on the left. The client that syncs the vehicle measures it (its width, the door positions, the ground below) and picks the other side when a wall or another vehicle blocks the door. If no answer comes within 0.7 s (for example nobody is near the vehicle), the server places the actor from an estimate for the vehicle type.

### Vehicle attachments and co-op driving

- Glued actors spawn on their vehicle and stay there through streaming, changes of sync ownership and retries. Guard and hold orders no longer pull them back to their editor position.
- Glued actors fight from their position without seeking cover or chasing targets. Sight and shot checks ignore their own vehicle, allowing them to shoot from boats.
- The host controls mission actors, police, pedestrians and AI drivers, including their vehicles. If MTA transfers control to a partner, the host reclaims it. A player who takes the wheel of a mission vehicle takes control of its synchronisation, preventing conflicting updates.
- **Partners can still hurt everyone.** A partner's hits on actors, police and now also traffic pedestrians go through the server, so the damage counts once whichever game runs the ped.

### Co-op actor movement

- The host sends moving actors’ positions, headings and actions eight times a second. The server forwards up to 16 updates per second to handle bursts. It rejects positions more than 30 m from its own estimate. Real teleports appear immediately.
- Playback starts 220 ms behind the host. Each gap adds 40 ms up to 500 ms. A steady connection brings the delay back down to 150 ms.
- **No stop-and-go, no snapping.** An actor that runs out of positions carries on in the same direction for 150 ms instead of stopping dead, and when it has to be corrected it is eased onto the right spot over about 150 ms instead of jumping.
- **Positions are set twice a frame**, before the frame and again after GTA has moved its peds, so neither MTA's own late update nor GTA's walking can show on a partner's screen.
- Partners see native GTA walking, running, sprinting, strafing and crouching in each actor’s own style. Movement continues through control pauses shorter than 300 ms. Actors without host positions stay still.
- **`/dyomsyncdebug`** shows above each actor who runs it and, for a partner, how far behind it is shown, how many positions it has, how often it ran out, and how far off MTA's own position was.

### Ambient traffic

- **Traffic settings in Legacy missions:** traffic now follows the last **Set traffic** objective at or before the current objective. Legacy DYOM's "peds / cars behaviour" objectives become these. Before, traffic changed only when that objective was reached, so a run restarted from a later checkpoint kept normal traffic, and cars appeared in missions whose author had switched them off.
- Ambient cars and pedestrians no longer spawn in named forest and airport zones during missions. Nearby streets remain active, and existing traffic can still travel into these areas.
- Cars cruise at about 40–48 km/h in town and 75–95 km/h on highways. Slower turns and a 10 m steering look-ahead keep them from cutting corners and hitting walls.
- Cars spawn above the highest road point beneath the front, centre or rear. The check ignores trees, signs and awnings. It skips lanes with missing road under either end or slopes steeper than about 25 degrees.

### Legacy routes and pursuit driving

- Legacy route cars follow DYOM's driving styles properly: safe (72 km/h), normal (108 km/h) and fast (144 km/h) now also pull away harder (3.5 / 4.8 / 6 m/s²), and the cars take corners harder (7.5 m/s² sideways).
- Route corners are rounded into curves (about 12 m radius, less on short legs), so a car no longer slows to a crawl at every route point; the end point and a loop's first point stay exact.
- A car pushed off its route rejoins at up to 43 km/h instead of 29 km/h.
- "Attack player" / "follow player" drivers chase much harder (85 km/h close, 125 km/h far behind) and slow for sharp turns. At speed they turn only as fast as the tyres would grip, so they sweep round instead of pivoting.
- Chase drivers look ahead for walls, ledges and deep water and take the nearest clear direction or brake. Off the ground they are left to physics, so they no longer fly off bridges with the steering still forced.
- The fallback chase (robot driver) falls under gravity over a drop instead of hovering, and stops at a ledge instead of driving off it.
- **Attack / follow player drivers:**
  - They stop driving while on their side, upside down or standing on end.
  - Several cars after the same player keep a line, each following the car just ahead, instead of fighting for the spot behind the player.
  - After hitting something that does not give way (a post, a wall) they take the car's real speed at once, back off for a moment and drive round. They used to keep pushing, so the car climbed the obstacle on end and flipped.
  - Three feelers (middle and both front corners, posts included) look ahead, and once a car swerves to one side it keeps to it instead of weaving left and right.
  - With a building between them and the player they drive the road route there (A* over GTA's road map) instead of steering straight at the block.
- **Actors' cars under water stop and the actors drown.** When a car driven by an actor or traffic ends up in deep water (its centre 0.3 m under the surface), its route stops, the car stops and the actors in it die. Boats, the Vortex, the Skimmer, the Sea Sparrow and the Leviathan are left alone, and players in the car can swim out.

### Legacy mission compatibility

- **DYOM missions with more than 100 objects load.** A DYOM mission holds up to 100 placed objects plus one for each object objective, but objects past the 100th were refused, so missions like DYOM5 ("Objective #13. Invalid Object ID (must be Breakable)"), DYOM7 and DYOM8 would not load. Converted DYOM missions may now hold 200; missions made in the editor stay at 100.
- **Doors in DYOM missions open when pushed, as in DYOM.** Converted DYOM missions create their objects frozen, so a door (DYOM4's hostage-room door) stayed shut like a wall. A door model that GTA treats as a swinging door is now let go in each player's game, so it swings open when walked into. Doors that move along a route or ride on a car, and doors in editor missions, are unchanged.
- **No "_" in objective, subtitle or cutscene text.** DYOM missions use a lone "_" for "no text" and "_" between words; a lone "_" now shows nothing and the others show as spaces.

### Mission titles, captions and checkpoints

- In solo and co-op, the gold Pricedown title appears at the lower right for six seconds above dialogue and black bars. It fits long names, stays at 85% of its former size regardless of text settings and shows the author underneath in smaller light grey text when available.
- Mission text has a black shadow at 70% opacity. Objective text and subtitles are white. Cutscene dialogue and its outline wrap together.
- Mission objectives, counters, subtitles and cutscene dialogue are 50% larger at the same text setting. Long captions still wrap and shrink to fit.
- Objective text now appears at the bottom centre in the same style as **Timeout** messages. Long text wraps automatically and chat stays visible. Timers and counters sit beneath the GTA status display.
- District names fade in at the lower right unless GTA already shows them. They wait for titles and subtitles to clear and stay intact on wide screens with Compact HUD.
- **Set respawn** and checkpoints with **Set respawn on completion** now show “Checkpoint set!” in the centre of each player's screen for two seconds. This replaces the chat message.
- **Set respawn** plays a fixed checkpoint sound at 50% volume for everyone in the mission. The sound finishes even when the next objective starts immediately.

### Camera and Compact HUD

- Gameplay field of view (70–120°) and Compact HUD are now available only in the main menu settings. Both preferences are saved locally.
- Closing a trunk preserves the spectator camera in co-op. Scripted actor and player camera shots account for the character’s head and neck spacing.
- The compact HUD and radar are 17.5% larger. The circular radar sits closer to the left edge. Opening chat preserves the layout. Capture regions align to whole pixels.
- The two-texture Shader Model 2 compositor prevents solid corner blocks and skips the main menu. Compact HUD keeps radio names centred and uses HD clock digits and fist artwork.
- Improved edge filtering reduces bright outlines around icons, bars and text. Full-screen overlays keep their original scale while aiming.
- Compact HUD draws the HD radar rim separately, adds a sniper icon and fits the full scope ring inside the native sniper mask. When health and ammo are visible, Compact HUD can recover missing weapon icons and clock digits. Menu and cutscene transitions restore temporarily hidden icons before saving HUD visibility.
- Vehicle names now appear above the speedometer in a single line that fits the screen. Long names no longer split across the screen on ultrawide displays.

### Audio and interior transitions

- **From URL** restores audio links alongside **Mission files** for mission music, objectives, cutscenes and 3D sound objects. Preview a link before applying it, even in an unsaved mission.
- **Settings → Sounds** lets you adjust or mute each built-in effect separately.
- Editor, mission completion and replay effects now play at 50% volume. Objective sounds, cutscenes and 3D sound objects default to 50% and keep saved volume settings.
- The camera now returns immediately when spawning, spectating or leaving a mission, avoiding a timed fade of GTA audio.
- Run `/dyomsfx` to check the GENRL and FEET archives and count world sound events for five seconds. Use `/dyomsfx reset` to restore the client’s default world and ambient sound filters before testing.
- Interior arrows move 8 cm up and down every 2.4 seconds, even beyond 30 metres while streamed in. The interaction point stays fixed.
- LSPD doorway markers line up with the entrances. After an interior transition, players are lifted onto the floor once it loads.
- Both HUD modes fade GTA audio and 3D sound objects at doorways while mission music and dialogue continue. The compact radar and status panel keep their size.

### Server setup and mission data

- The server console explains how to grant account creation permission when registration is blocked.
- meta.xml now requests function.setServerConfigSetting too, so `aclrequest allow mtasa-dyom function.setServerConfigSetting` works and the resource sets ped_sync_interval to 150 ms itself.
- The start-up log lines give the full command (with the resource name) and say to restart the resource afterwards.
- Mission element data (actor tasks, car routes, health bars, object state, police and traffic data...) now uses MTA's "subscribe" mode: only the host and partners of that mission receive it, instead of every player on the server. Players who join the server no longer download the data of every running mission either.
- New server/server_data.lua (DyomData.set / DyomData.remove) replaces the 86 direct setElementData / removeElementData calls for mission keys. Data outside any mission (for example a trunk weapon variant in freeroam) is still broadcast, and clients still may not change any of it.
- A partner who rejoins a running mission is subscribed and gets the current values in one event (client/data_snapshot.lua); a partner who leaves stops getting updates and has their copy cleared.
- Server-only keys (dyom:trafficHost, dyom:airHold) and dyom:version are unchanged.

### Resource size and cleanup

- Resizing the DYOM logo from 1536 × 1024 to 768 × 512 saves 1.7 MB per download. Twelve other images use less space without changing their pixels.
- Removed unused Liberation Serif files and old menu images, saving 5.2 MB in the repository. Players never downloaded those files.
- Removed unused combat, recording, waypoint, traffic and editor helpers. The separate `TRAFFIC/` resources remain available for servers that use them.

### Tests

- New: failsafe, dead_bodies, route_editing and editor_pick. Extended: editor_actor_copy (several rows), mission_publication and gamemode_menu (checklist), editor_preferences (sixth shortcut).
- `view_settings` covers the camera, local preferences and the Compact HUD lifecycle.
- `trains` covers recording, playback, race starts, coupling and track selection.
- `pov_race` covers camera modes, aim assist, target switching and races from countdown to final standings.
- `traffic_spawn` and `traffic_state` cover hills, routes and objective settings. Other additions include `lobby_skin`, `classic_home` and `legacy_online`. Updated suites include `gamemode_menu`, `actor_queue` and `actor_sequence`.
- `host_sync` covers cone detection and transfer of vehicle control. `enemy_ai` checks sight and shots from a boat. `data_subscribers` covers mission data delivery.
- `traffic_robot` simulates gravity and friction and pushes the test car along its lane at the correct elevation. `pursuit_drive` and `legacy_drive` cover chases, fast driving and rounded corners.

## 0.9.5 - Gamemode Foundation

### Hosting and accounts

- DYOM now runs as a standalone MTA gamemode. Each server manages its own MTA accounts, permissions and mission library. Share missions between servers as ZIP files.
- DYOM manages spawning, the camera, private editor dimensions and the return from a mission. A creator's dimension stays reserved during tests and retries. Reconnecting guests have ten minutes to rejoin from the same account and device.
- Gameplay commands and events require a signed-in account. Server owners can disable registration and configure the language, editor spawn point, dimensions and panoramas in `gamemode/config.lua`. Login errors identify missing resource permissions.
- **Upgrading from 0.9.4** requires the full package, including `meta.xml`. Back up your mission data and disable competing gamemodes, login, spawn and camera controllers, including `play`. See the [installation guide](README.md#install-or-update).

### Menus and controls

- Sign in or register over 14 moving panoramas. The centered Polish and English menus hide chat, show the running version below Log out and can remember the username. High city shots keep clouds and fog clear of the skyline.
- Browse Play missions, My missions and DYOM Legacy from the main menu. Co-op and Replays have dedicated pages. Replay playback takes over the panorama camera and restores it on exit.
- Random Online shows download progress, attempts and errors in Legacy and the co-op lobby. Duplicate requests are blocked during loading and a timeout allows a retry.
- Settings saves mission text size, Modern or Classic editor style and five shortcuts locally. Defaults are F1 for the main menu, F2 for Developer Tools, U for the editor menu, F5 to test and F6 to exit. Returning to the menu during play requires a second press within eight seconds.
- Added click and hover sounds. Cutscene transitions fade the picture without changing GTA sound levels.

### Mission creation

- Fixed **Fade in at start** for consecutive cutscenes. Each shot now follows its own setting. The 0.6-second fade starts when the map is ready or preview audio finishes loading. With the option off, the picture appears immediately after loading.
- The objective picker separates Original and Optional categories. **Key input** accepts a key or a case-insensitive sequence of 1–16 letters with optional hints and a time limit. One co-op player can complete it for the team.
- Both editor styles let you dress actors who use CJ’s skin (ID 0). You can preview each actor’s outfit in the editor. The mission saves the outfit and applies it whenever the actor spawns.
- Both editor styles now preview weather and time changes as you edit them. The preview resumes after a mission test. Closing the editor restores the original weather and time.
- **Pick-ups → General → Scale** lets you preview sizes from 0.1 to 5 in real time. The chosen size applies in solo and co-op missions. Existing pick-ups keep their default scale of 1.
- **Show picture** plays animated GIFs from the mission’s `images/` folder or a web link. **Preview picture** shows the animation with the selected position, size and fade settings.
- **Optional: Actors → Photograph dead actor** lets you choose an actor ID and set the camera range from 3 to 100 metres. Any team member with a camera can complete the objective once the actor is dead.
- **Optional: Player** now includes **Pager**. The pager slides in from the left as it fades in, scrolls the message from right to left, then slides back out and fades away.
  Set the duration and choose **Beeper 220**, **Blue** or **Sumo Wordman** from the native **Pager skin** dropdown. Messages support translation keys. Co-op players who rejoin mid-message see it at the current scroll position.
- Actors and the player can use different DFF/TXD appearances for the same weapon ID. Both editor styles support selection, and co-op clients share fallback decisions.
- The mission guides in `actors/`, `vehicles/` and `weapons/` now list IDs and names. Saving updates untouched templates and preserves edited guides.
- Copying, duplicating, moving and streaming actors back in preserve their preview animations.

### Developer Tools

- F2 opens the tools while editing or testing a solo draft. Freecam and Jetpack moved here. Teleport by map or coordinates, save eight locations and eight camera frames, and turn a frame into a cutscene.
- Preview world settings and traffic, try temporary vehicles and inspect IDs, routes, trigger zones and coordinates. Skip or restart objectives during solo draft tests. Drag the tools and Debug HUD independently and save their positions locally.
- R toggles Fly mode. Fly and No clip follow camera pitch and share a 1–50 m/s slider saved per account and server. Shift respects the speed limit. Flight protection and landing assistance work independently of manual God mode. Active No clip still passes through surfaces.

## 0.9.4 - Mission Assets

### Added

- Mission authors can bundle actor skins, vehicles, pictures and translations with a mission. The English and Polish guides explain how to name files, refresh the catalogues and share the finished package.
- Co-op players can see download progress and which participants are still loading.

### Changed

- The editor keeps the selected mission variant when you reopen a catalogue. Both editor styles use the same player skin browser. Starting a new mission clears the previous mission’s actor and vehicle choices.
- Mission files transfer at up to 4 MiB/s per client. On repeat plays, the client verifies cached files and downloads only missing or invalid content.

### Fixed

- Custom actors could appear almost black in the editor or lose their animation during play. Low cars could float above the road after placement.
- Co-op clients now agree on a fallback model if a participant cannot load a custom variant. A returning player finishes loading before rejoining the action.

### Removed

- Removed Base64 encoding from mission file transfers. The server sends binary chunks directly.
- Removed the fixed one-metre height offset for road vehicles. The editor now uses each preview model’s ground clearance.

### Mission folders and sharing

- Saving a new or existing mission creates missing English `README.txt` guides at the package root and in `audio/`, `actors/`, `vehicles/`, `images/` and `subtitles/`. Existing guides are preserved. Guides stay out of pickers, asset counts, reference checks and gameplay downloads.
- **Save copy** and **Export ZIP** include the guides, valid model pairs, local images, translations and generated catalogues alongside the existing mission, audio and optional cover. Incomplete or invalid model pairs and images report the source file on copy or export.
- **Check mission files** checks custom model and picture references, incomplete pairs, duplicate filenames that differ only by case, unsupported names, file headers and size limits. A refresh by the author or an admin writes `actors.xml` and `vehicles.xml`. Scans use the actual files and require no manual XML edits.
- Images and models share a separate budget of 128 files and 64 MiB. Each DFF or TXD can be up to 12 MiB and each image up to 4 MiB. Audio keeps its existing limits.
- Translations in `subtitles/<language>.json` override matching keys in older `text/<language>.json` files. Other legacy keys and the original objective text remain available as fallbacks.

### Editor

- **Add actor** remembers the last skin you chose in each mission. If an actor is selected, the catalogue opens on that actor’s exact skin, even when several mission skins share a GTA model ID.
- **Browse vehicles** reopens on the last vehicle you chose in the current mission. Both editor styles remember the catalogue, exact custom variant and manually selected GTA base.
- Placing or moving a road vehicle now uses the preview model's ground clearance instead of adding a fixed metre. Low cars no longer inherit the actor placement height. Move an existing car to update its saved height.
- **Mission skins** in Actors and Player lists matching DFF/TXD pairs from `actors/`. The GTA list remains separate. Choose a skin by name, search, preview, rotate and refresh in the existing browser. Missing files disable selection and show a reason. The player uses the standard non-CJ clothing restrictions.
- **Mission vehicles** supports multiple variants of one base alongside the stock vehicle. For example, `411_Red` and `411_Blue` both use Infernus. The browser tries to recognise GTA model names and offers manual base selection for unrecognised names without a numeric prefix. Each placed vehicle stores its chosen base.
- Both windowed and classic editors keep model selections through placement and editing. Model names appear in lists and searches. Player portraits, placement, route ghosts, attachment previews and the workshop use the loaded models. Late model downloads cannot take over a newer selection.
- **Vehicle workshop** excludes upgrade parts and rims for custom models. Server validation also removes these upgrades. Paint, headlights, paintjobs, plates and door controls remain available where supported.
- The windowed editor now capitalises built-in objective choices consistently, including picture positions, checkpoint markers, movement, actor tasks, vehicle locks and engines, timer and money actions, mounting and attachment options. Saved mission values are unchanged.
- **Show picture** accepts local PNG, JPG and JPEG files through **Files**, with refresh and preview. Local images use the existing placement, size, timing, fade and wait controls. Web links continue to work. No new objective type is required.

### Playback and Co-op

- Missions store a stable `customModel` name with the original GTA base. Clients allocate local model IDs, share repeated uses of one model and apply them to tagged elements, including after streaming and rejoining. Stock traffic and unrelated players keep their original models.
- The player skin follows the existing shared player configuration. Random guest skins still use GTA models. Individual player skin assignments were not added. The existing vehicle seating rules remain in force.
- The server grants access to referenced assets for each participant. The client downloads audio, pictures and model files in chunks, checks SHA-256, reuses cached files and resets transfer timeouts on progress. Identical file tokens transfer once per run.
- A loading screen shows per-folder counts, file progress and pending players. Spawn and objectives wait for participants to finish loading or fall back. Acknowledgements from other runs are ignored. Departing players leave the wait list. The session stops after five minutes if loading stalls.
- Missing or rejected models fall back to their GTA bases with a warning. Failed allocations, editor switches and ended missions release local models. Trunk profiles and replay recording use stable base IDs. Replays show base models.

### Model compatibility and Co-op fixes

- Raised the mission file transfer limit from 768 KiB/s to 4 MiB/s per client. Binary 1 MiB chunks avoid Base64 overhead and halve the number of requests for large files. The next queued file can start immediately, and a busy transfer retries after 100 ms.
- The editor uses the skin browser's neutral lighting for frozen actor and player previews, including placement. In-game lighting stays unchanged.
- Check for missing actor animations after a mission skin swap or a new clip arrives, including on the client controlling the actor. Restore only the current clip for its remaining time and recover interrupted loops.
- Added tests for binary transfers across chunk boundaries, repeat plays with warm and on-disk caches, individual changed or damaged files, preview lighting and custom actor animations.

- Wait a full client frame before releasing a model, its DFF and its TXD. Detach any remaining preview elements first. This avoids freeing a model in the same frame as `destroyElement` on older MTA builds.
- Discard unused browser previews and cancel pending installations when the selection changes. Keep shared models in use by the editor. Recognise GTA vehicle names via a lookup of valid IDs to avoid debug errors for arbitrary filenames.
- Accept DFFs with a leading RenderWare UV animation dictionary. Check both chunk lengths and reject incomplete data.
- Assign a unique ID to each run and a fresh ticket to each download attempt. Reusing the same dimension or cancelling and retrying a rejoin cannot satisfy a new readiness check.
- Wait for a returning guest to finish loading before spawning them, restoring their slot or announcing their return. Other players continue playing. Stopping, leaving or timing out during a rejoin clears that download without ending the active mission.
- Use the GTA base for the entire group when a client cannot load or apply a model. Only the affected file and base combination changes. A returning player receives all previous fallback decisions.
- Count new chunks of granted run files toward each player's five-minute inactivity limit. Repeated requests do not extend it. Skip a second download attempt for a model file that failed during preload.
- Preserve the standard skin chosen by a teleport when retrying from a checkpoint. Start recording replays after spawn and update the roster when players leave or return.
- Reuse the editor catalogue for five seconds between automatic scans. Refresh remains available. Skip unchanged XML writes, read only referenced visual assets at launch and reuse scanned bytes for playback and export.
- Check for references to missing pictures and missing model pairs before copy or ZIP export. Use the default instructions in the output when a guide is empty or unreadable. The source guide is preserved.

### Verification and limitations

- Added Lua regressions for package scanning and export, translations, model selection, manual vehicle bases, stale previews, shared model IDs, cleanup, streaming and Co-op readiness.
- Added a two-client Lua simulation that runs the scanner, file transfer, local model allocation, shared fallback and reconnect handlers together. Expanded coverage of delayed deletion, manual base changes, checkpoint skins, stale acknowledgements, idle timeouts and export.
- **Needs in-game verification** with real GTA assets on two clients. Check the first download and cache reuse, two variants of one vehicle next to stock traffic, seating and driver changes, special vehicle behaviour, paint and plates, respawns, rejoin and leaving the mission. Header and digest checks cannot establish compatibility or safety of third-party models. Use trusted files.
- DFF and TXD must be paired. Standalone texture replacements are unsupported. The resource does not install Lua scripts from mission folders.

### Editor, cutscene and Legacy DYOM fixes

- **Typing in a text box no longer triggers keys.** Writing an objective text (or any name or number in the editor) opened the chat on T, the admin panel on P and the handling editor on B. Key binds, ours and other resources', are now off while one of the editor's text boxes has the focus (MTA's "no binds when editing" mode, restored when the resource stops). The classic menu already switched binds off while typing.
- **Legacy DYOM actors and pick-ups no longer end up on roofs.** The ground fix (it lifts what a DYOM file put under the ground) looked for the floor from 1.5 m above the element, which is above porch roofs, awnings and low ceilings: it found those first and moved the actor or pick-up on top of them. It now looks from just above the element, lifts what sank into the ground only onto a surface at most 3.5 m above it, and leaves things near mission objects alone.
- **Legacy DYOM pick-ups come out of walls.** DYOM places a pick-up 1.5 m in front of the author, which can be inside a wall or just behind it; pick-ups closer than 0.6 m to a wall are pushed out of it (at most 0.8 m).
- **Legacy DYOM cars drive their routes like the traffic.** Cars, bikes and boats on a DYOM route are no longer placed frame by frame along a recording: they are driven with their own velocity and turn rate (the traffic module's movement, without its traffic lights and give-way rules), so the wheels roll and steer, turns are round and eased into, bends and the end of the route are taken at a speed the car can brake to, and the car stops on its last point. A car that is rammed, shot or blown at is left to physics for a moment and then drives on from where it is; one held up for 5 s is put back on its route a little further on. Aircraft keep their previous movement. In co-op the route also ends when another player's game drives the car.
- **Legacy DYOM passengers get in.** A passenger whose seat the car does not have (seat 3 of a two-door car) or that another actor already uses takes another free passenger seat instead of being left out, and an actor whose seat cannot be taken when it appears now stays next to the car instead of disappearing (which also stopped the stage). Actors with "leave car" and a seat number sit in that seat instead of taking the wheel, and no longer take the seat of a friend running to the car. Friends who run to a car get in after 12 s at the latest (DYOM's 10 s and a pause; it was 30 s), into another free seat when theirs was taken meanwhile.
- **tests/classic_menu.lua runs again.** Its stand-in for MTA's `utf8` library was skipped when the test runs on Lua 5.3, whose own `utf8` has no `sub`; the menu code was fine. The test now adds a character-counting `utf8.sub` when it is missing.
- **Legacy DYOM: drivers who "leave the car" drive their route first.** Actors with DYOM's "leave car" action and a driver route sat still on their spawn (the DYOM3 pizza boy who rides off at objective 40 with you in pursuit just stood by the motel). They now drive the route at its DYOM speed and get off where it ends; one with no route gets off right away.
- **Legacy DYOM routes are no longer cut at 64 points.** Long actor and driver routes (the pizza chase has 95 points, 1.6 km) were cut short and the actor stopped halfway; up to 256 points are kept now.
- **Player stuck on the spot after cutscenes.** When you were in a car or on a bike and two or more cutscenes in a row were filmed far away (you wait hidden at the camera meanwhile), the second cutscene took that waiting freeze for your normal state, and the end of the cutscenes froze you for good: you could turn and run on the spot but not move. The freeze of the waiting host is now left to the waiting itself, and you move again after the cutscenes.

### Actor behaviour and gameplay

- **Less crouching.** Ducking after every burst behind low cover looked restless: now actors behind low cover duck only in about half of their longer pauses, behind a wall in about half of their hidden spells, and in the open only 3 in 10 actors holding a post and 1 in 8 of the others fire from a crouch, and only from beyond 10 m.
- **Drive-by enemies are no longer deadly.** They fired without pause and aimed dead on from a moving car. Now they lean out and aim for about a second first, fire bursts of 0.7-1.4 s with pauses of 2-4 s, their aim wanders with distance, the car's speed and a low accuracy setting, and they do not fire from beyond 45 m.
- **Must-survive actors last.** Actors the mission needs alive (Must survive, or protected for the current objective) take 35% of the damage actors, their cars and explosions deal; a few enemies used to kill them in seconds and fail the mission. Players still hurt them fully.
- **Friends fight next to the player and live longer.** Friendly actors take cover more often, always when hurt or when the mission needs them alive (and then never charge or close in), now and then charge an enemy close by when healthy, and only close in on enemies near the player instead of running off across the map. Followers take cover around the player, run back to the player when a fight pulled them more than 14 m away, and wait closer to the player (3.5 m instead of 5 m).
- **Actors get past obstacles.** Walking actors (friends following you, and everyone else) look ahead at knee, chest and head height: they hop over a low obstacle, jump at a chest-high one so GTA climbs it, and walk round a wall or a parked car, keeping to one side until they are past. One still stuck after a hop goes round instead of hopping in place.

- **Headshots kill at once by default,** as in the original DYOM. New editor actors start with Headshot = instant (the list now reads instant / normal / immune); actors in saved missions keep the value they were saved with. Legacy DYOM actors die from a headshot unless the mission sets the actor's headshot bit, which now makes them immune to it.
- **Weapon pick-ups are taken with TAB.** Walking onto a weapon (mission pick-ups, Collect objectives and weapons dropped by actors) shows "Press TAB to pick up the ..." instead of switching your weapon in the middle of a fight. Health, armour and other pick-ups still work by walking over them.
- **Legacy DYOM enemies react to the player.** Actors on a route or playing an animation used to ignore you until you were within 9 m or shot them; they now also break off when they see you within their attack radius (new actor option "...or until it sees a player in its attack radius", on for every Legacy route / animation actor). Legacy gunmen further than 28 m away close in before they fight, so they no longer stand aiming without shooting.
- **Enemies hear gunfire and call their friends.** Shots fired by a mission player alert enemies within 30 m (6 m for the silenced pistol, 45 m for the sniper rifle). An enemy that starts fighting a player pulls the others of its group within 15 m into the fight.
- **No rushing a player they cannot reach.** A player more than 2 m above an actor (a roof, a ledge, a balcony) or more than 4 m below is not charged or chased on foot: gunmen fight from where they are, melee actors wait below.
- **Enemies on bikes can be shot.** Bullets often went through actors riding a motorbike, BMX or quad without hurting them. The shooter's game now checks its bullets against those riders; a hit GTA did not count is sent to the server like a co-op hit (head or body, headshot setting respected, no double damage when GTA did count it). A rider shot dead falls off the bike.
- **Taking cover fixed.** Actors no longer twitch between crouching and standing (one crouch toggle per 0.9 s, waiting for GTA to finish ducking), walk the last metres to a cover spot instead of running circles around it, and give up a spot they do not get closer to within 3 s instead of freezing in front of it. Behind low cover they duck between bursts and stand up to fire; behind a wall they crouch while hidden and step out to fire. In the open many of them fire from a crouch (seven in ten of the actors holding a post, almost half of the others). MTA peds only duck reliably when the crouch button is down for a single moment and nothing aims while GTA is still ducking (pressing aim during it stands them up again, which looked like twitching): the button is now down for two frames, aim and fire stay released until GTA reports the actor down (or up) plus a short pause, and then it aims and shoots from the crouch. An actor GTA still stands back up twice stops trying for 30 s instead of bobbing up and down. Actors seen in another co-op player's game duck the same way. The police use the same cover code.

## 0.9.3

### Player tab

- General, Appearance and Skills replace the separate Player options window in the windowed editor. General groups the starting point, health, armour and equipment with even spacing and no Vitals heading. Enter health directly from 1 to 200.
- Click CJ or select a clothing category in Appearance to zoom in. The preview turns to show the relevant side for tattoos. Previous and Next keep the same framing.
- Drag to rotate and scroll to zoom. Right-click or choose Full body to zoom out. Reset view faces the character forward at the current zoom.
- Selecting a walking style plays a one-second preview in place, then the character stands still. Reset appearence clears CJ’s clothes and body stats, restores the default walk and removes the previous idle pose.
- The skin picker returns the camera to the game before capturing the portrait background, including when you select CJ again. The preview releases the camera when idle.
- The player preview keeps the world and radar visible while the camera returns, preventing a full-screen flash of the character after zooming or changing clothes.
- Clothing, Fat and Muscle are dimmed and disabled for skins other than CJ (skin 0). Switching back to CJ restores his outfit and build.
- Skills adds sliders and numeric fields for stamina, driving and weapon proficiency. Choose Manual to fine-tune driving or weapon skill.
- The starting minute is now in Settings next to the hour and weather.

### Objectives tab

- Choose actors, vehicles, objects and pick-ups from searchable mission lists. Select multiple actors or pick-ups without losing selections when filtering. Changing a parallel task updates its target list.
- Left-click to place a spatial objective and open its settings. For **Checkpoint** and **Deliver vehicle**, use Shift + left-click to place consecutive points. Right-click or press the menu key to finish.
- **Checkpoint** and **Set respawn** let you choose an automatic name or enter a custom name for the resume prompt. **Disabled** on a checkpoint keeps the previous resume point.
- Clearing or disabling the wanted level now opens the objective settings on creation.
- The money and traffic objectives are now called **Add or remove money** and **Set traffic**.

### Editor controls

- The Actors, Vehicles, Pick-ups and Objects lists preview edits immediately. **Show marker** previews the arrow above the selected element as you change its colour or size. **Apply changes** saves the edits and **Cancel** restores the original values.
- **Move** waits for mouse release before reopening the editor and centres the cursor so the same click cannot trigger Move again.
- **Cancel removes a new objective if you haven’t changed anything.** In both editor menus, once you change a field, Cancel keeps the objective and discards unapplied edits. Cancel never removes an existing objective.
- Enter and numpad Enter confirm free camera points, routes and attachments on release. The classic menu also waits for release before closing or accepting text, so the same key press cannot trigger vehicle entry or exit.
- The route recorder captures the last frame when you press Enter and restores vehicle controls when you release it. Holding Enter does not extend the recording.

### Cutscene editor

- Camera, Effects and Subtitles & Audio tabs group settings in the windowed editor. Actor ID lists mission actors by number and name. Both menus dim and disable the field when the camera mode does not use an actor. Switching back restores the selection.
- Linear shots support up to eight moves. Set the field of view at each point with the mouse wheel. Each move takes an equal share of the duration and can ease in and out.
- Edit point lets you reposition just one point of an existing linear shot. Preview plays the draft in-game and shows the current segment before you apply changes.
- Show view cone in editor draws the camera framing and the path between points.

### Mission banner and sound effects

- The Mission Passed banner uses gold lettering with a black outline and scales to fit above the reward and time.
- A sound plays once when the Mission Passed banner appears in solo or co-op missions.
- Opening the mission editor with F7 or `/dyom` plays a sound once per session.
- Both editor menus play a click at 50% volume when you select an option. Rapid clicks replace the previous sound to prevent overlap.
- Saving a mission or a copy plays a confirmation sound once the server confirms the save. Automatic drafts stay silent.

### Editor and mission library

- The editor checks for changes every 30 seconds and keeps the five most recent local drafts across projects. Use `/dyomdraft` to list them and `/dyomdraft 1` to restore the newest as a separate copy. External audio, images and translations stay in the original package.
- Both editor menus warn before closing or replacing an unsaved project. Each project starts with a fresh undo history. Save and Save copy acknowledge the exact revision submitted, so edits made while saving remain unsaved.
- Mission names and other byte-limited text retain complete UTF-8 characters.
- The server backs up the mission index and restores it automatically when possible. If recovery fails, it blocks writes. Server administrators can run `dyomrebuild` in the console to archive damaged files and rescan the missions directory.

### Traffic and collisions

- The host adjusts vehicle speed and steering every frame to follow GTA lanes. Cars slow down for turns, respect traffic lights, keep a speed-dependent following distance and preserve pitch and roll on slopes.
- Nearby obstacles are grouped by location every 100 ms. Cars account for pedestrians entering the lane and the angle of crossing vehicles. A player behind a car or on a different road level no longer blocks it.
- After a strong impact or damage, physics takes over for 2–2.5 seconds. An upright car can resume driving on a nearby lane at the correct height. Taking the wheel ends automatic control.
- Traffic cleanup checks for nearby co-op guests and player occupants. Late spawn replies from earlier attempts are ignored.

### Co-op and checkpoints

- **Legacy .dat missions** reserve seats for NPCs walking to a vehicle. Telecar and Enter/Sit in car give the host first choice of the remaining passenger seats when an NPC is driving or approaching the wheel. Guests never take the wheel during these actions. Nearest-car actions ignore vehicles in other interiors.

- **Place player in vehicle** can target one player by number or assign up to four different vehicles in one objective. The host is player 1, including in solo play. Guests keep their numbers on rejoin and retry.
- Existing missions give the host first choice of seat and put guests in passenger seats. After a cutscene, guests return to their assigned seats when available.
- Reconnecting guests retain their checkpoint state, carried items at the checkpoint and one-time pickup history across retries.
- Actors resume routes at the saved waypoint and timed animations with the remaining duration. Remote clients stop restarting expired loops. Actors ignore players temporarily parked for a scene.

### Replays, cutscenes and Legacy missions

- Use `/dyomreplays` to check saved recordings. Within 60 seconds, `/dyomreplays clean` rechecks and removes only unchanged recordings identified as damaged. Both menus mark unreadable recordings.
- Replays preserve attachment changes and avoid interpolating through vehicle destruction or detachment.
- Replacing or skipping a cutscene clears pending work. A preview continues without audio after a 25-second timeout and ignores late audio.
- Legacy imports accept mixed-case `.dat` extensions, check headers and incomplete reads, and validate downloads before replacing local files. The conversion cache detects changes even when the file size stays the same.

## 0.9.2

### Changed and fixed

- **Glue actor** keeps the position and rotation saved in Glue position when you click Apply changes. The editor preview shows the actor attached to the vehicle.
- **Actor routes** use a smaller arrival radius indoors and at closely spaced waypoints. Actors slow down near tight turns to avoid skipping doorways and check height to distinguish floors.
- **Actor action queue** keeps the selected running speed at ordinary intermediate waypoints. Movement controls release when a route ends. A one-time check restores a queued animation if it failed to start.
- **Mission end** restores the player camera if there is no valid camera target.
- **Legacy vehicle routes** use nearby road or object surfaces to correct small height offsets during playback, including cutscenes. Aircraft and editor recordings keep their recorded heights.
- **Traffic** starts enabled. Set traffic and Legacy restrictions still control cars and pedestrians.
- **Phone calls** show a handset and put away the equipped item. The handset now sits in the right palm with the keypad facing the cheek and the antenna tilted back. During unlocked calls, walking interrupts the pose and standing still resumes it.
- **Allies** can retrace recent turns and try to jump small obstacles. Mission actors lose accuracy at range and during sustained automatic fire.
- **Show picture** at 100% fills the entire screen, stretching the image if necessary.
- **Model browser** accepts the editor shortcut key in search text. Escape still closes the window.

## 0.9.1

### Added

- **Objects:** Browse beside Model ID opens the same catalogue available from Details. The Route section brings together movement settings, route editing and clearing, and vehicle attachment. Attach to vehicle shows each vehicle's number and name; None detaches the object. After leaving freecam, Apply changes saves edits and Cancel discards them.
- **Pick-ups:** List icons update as soon as the type changes, before saving. Health has a red heart, Bribe a star, and Jetpack its own symbol.
- **Replay:** New recordings include the mission name and character poses in vehicles. The library has a Mission column and larger labels showing whether Mission recording is Enabled or Disabled.
- **Actors:** When entering standard vehicle seats, actors play an animation appropriate to the side of the vehicle. This applies to the Board objective, allies and some Legacy routes.

### Changed and fixed

- **Co-op:** The host synchronizes actors, AI drivers, police and mission traffic. Allies mainly follow the host and may switch to a partner if the host is downed. Police prefer the host within 120 m. Enemies can still attack other players.
- **Editor and DYOM Legacy routes:** The server advances through actor action waypoints in order. When an actor stops, its running animation fades out for observers. Mechanical traversal of waypoint lists has been restored. Attack and Follow in vehicle retain their existing controls and target the host.
- **Replay:** Playback accounts for vehicle seating and drive-bys. Rocket model orientation has been corrected. Sounds use local GTA audio banks, with WAV files as a fallback.
- **Enex:** Entrance arrows adjust to the height of the loaded floor. Press E to Enter and Press E to Leave prompts fade in and out smoothly. Return timing accounts for the camera fade.
- **Editor:** Objects and Pick-ups have filterable lists and collapsible sections based on Vehicles. Apply and Cancel protect edits. Scrolling near the end of forms, Action Queue spacing, and the Co-op instructions for inviting players and selecting missions have been improved.
- **Objects:** Placement begins from the view used before opening the catalogue. Move waits for the button to be released and centres the cursor. Scale updates the object's size on the map in real time. Route mode names are capitalized.
- **Pick-ups:** Type names are capitalized. Weapon uses the list from Details. For other types, Weapon and Ammo are greyed out and disabled. Respawn seconds accepts whole seconds; 0 disables respawning.

### Removed from the interface

- Removed Position from the Pick-ups side panel and Position and rotation from the Objects side panel. Move can still change placement.
- Selecting an object in the list no longer creates an extra preview copy. Route and attachment options moved from Details to Route; both tools remain available in the classic menu.
- Replaced the four-option respawn time list with a numeric field. Contents and Attach to vehicle no longer require manually entered IDs.

### Known limitations and work remaining

- **Synchronization:** Check actors for stopping and snapping when far from the host. Peds outside the host's synchronization range may be put to sleep.
- **Animations:** Determine how custom IFP files affect guest and actor movement. Instant entry, other vehicle types and the Legacy timeout fallback still skip the entry animation.
- **Replay:** Verify vehicle exits, drive-bys and sound consistency across two clients. Older recordings without a saved mission name display Unknown.
- **Testing:** Lua tests do not replace gameplay testing in MTA. The scenarios below remain open.

### MTA test scenarios

- [ ] **Objects / Browse:** Change Model ID using the catalogue and check object scale and count after Cancel and Apply.
- [ ] **Pick-ups / Contents:** Set Respawn seconds to 17, then 0. Check in-game respawning, disabled fields after changing type, and icon appearance.
- [ ] **Objects / Route:** Change speed, mode, direction, spin, pause and height. Add points using Edit route in freecam, return with right click, and check Cancel, then Apply and reload. Test Clear route, select a vehicle under Attach to vehicle, use Place on vehicle in freecam, and test Detach. Repeat in the classic menu.
- [ ] **Pick-ups:** With a filter active, change Jetpack to Armour and check the icon before saving and after Cancel. Then choose Weapon, compare the Contents list with Details, and check the selection and position after Apply and reloading the mission.
- [ ] **Objects:** Choose a model in Browse objects and check that the camera starts near the player. Place two objects, select the first and check that no duplicate appears. Confirm Move with left click and Enter in separate attempts, holding each briefly. Check scale 2 and Cancel, then 0.5 and Apply, and reload the mission.
- [ ] **Co-op, two clients:** Place the partner closer to an enemy. Check damage to both players, allies following the host, the host being downed and returning after revival. Separate the players by more than 140 m, then return near the actor. Peds outside the host's range may be put to sleep.
- [ ] **Police and traffic:** Enable Set traffic and start a police chase. Swap the host's and partner's positions. Check police targeting priority, traffic consistency on both screens and the absence of duplicate traffic with the optional `npchlc_traffic` resource. Update that resource for this test.
- [ ] **Editor and Legacy routes:** Check walking, sprinting, turning, looping and stopping. Drive a U-shaped route, a recorded route and a drawn route. Check the end of each route and test Attack and Follow in vehicle separately.
- [ ] **Vehicles and Replay:** Record entry from both sides, an occupied seat, exiting, seat changes and drive-bys by the host, guest and a ped. Pause and seek through these events. Check rocket orientation, footsteps, gunfire, reloads and engine sounds.
- [ ] **Animations:** Repeat the same scene with and without an IFP pack. Compare the host's and guest's views and fresh recordings from both clients. Record when the issue first appears and the name of the active resource.
- [ ] **Enex:** Enter a shared interior through two entrances. Check arrow height, Press E to Enter and Press E to Leave, each player's return to the correct door, and interrupted transitions.
- [ ] **Editor:** Check filtering, Apply, Cancel, Move, Delete, Details, undo and saving after reopening. Add a special object and a custom model. Scroll expanded sections to the end using the wheel and scrollbar. Check Back in Action Queue and invitations in Co-op.
- [ ] **Library:** Record two different missions, restart the resource, and play both recordings and an older file. Check names, duration, switching Enabled/Disabled and readability at lower resolution.

### Earlier changes from main

- **Classic DYOM menu (optional):** the editor can be used through the boxed keyboard menu of the original DYOM. Switch it on with **Menu style** in the Settings tab (and back with Settings > Menu Style in the menu); the modern editor window stays the default and the choice is remembered. UP / DOWN select, SPACE chooses, LEFT / RIGHT change a value (CTRL: ten steps), F goes back and closes the menu on the main page; the menu key (U) still shows and hides it. F4 switches the mouse on: hovering selects, a click chooses, a right click goes back, the wheel scrolls, and the `<` `>` arrows change a value.
  - **Pages as in DYOM:** Mission Menu (Play, Save, Load, Publish = the ZIP export, New Mission), Settings (Mission Name, Intro Text, Time Limit, Timed Mission, Time Of Day, Weather, plus Reward and Mission Audio), Player, Objectives (Add, Edit, Delete, Select Objective, Put After Selected), Actors, Cars and Pickups (Add, Spawn, Hide, Edit, Delete) and Objects & Effects (Add, Spawn, Hide, Edit, Destroy), Tools (Teleport to Objective, JetPack for editors with the editor jetpack right, Browse Interiors, Play From Selected). Load Mission shows the saved missions as the "Dyom Files" page. Spawn / Hide use the selected objective, like DYOM, and LEFT / RIGHT move them by one objective.
  - **Everything of the current editor stays available:** every edit form (actors, cars, pick-ups, objects, objectives, player options, mission audio, equipment, the actor action queue) is shown as a list of menu lines, one per option; animations, clothes and weapons have their own pages. Skin, vehicle and object catalogues, mission files and the vehicle workshop open their windows with the mouse. Extra lines under "More" cover moving, cloning, waypoints, the cutscene camera, undo / redo and freecam; Co-op and Replays have their own pages.
  - **Not included**, as MTA DYOM has no such feature: the Storyline Menu, mission audio codes, objective text export / import, Teleport to Marker, Spawn Test Vehicle, mission-wide minimum / maximum wanted level and riot mode (the wanted range is set with a Set Wanted Level objective).

### Fixed

- **Player walk / run / crouch with the cutscene:** a legacy DYOM player walk route followed by a cutscene now starts together with that cutscene instead of being walked first; like filmed editor player routes, it carries on through the cutscenes that follow and stops when play resumes (the player is not frozen in those cutscenes and stays where the walk is filmed).

## 0.9.0 - Replay Mode

### Added

- **Replay recording:** the editor can automatically record mission attempts, including the local player, co-op participants, streamed actors, vehicles and mission objects. Timestamped tracks use replay IDs and record position, rotation, appearance, supported animations, creation and removal, objectives and other mission events. Recording can be switched off in the Replay tab.
- **Replay library:** completed attempts are stored in up to 30 private client-side `.dyr` files, each limited to 64 MiB. The Replay tab lists recordings by date and duration and allows them to be played or deleted after a mission or resource restart. Files carry a version and integrity hash. A recording that cannot be saved remains available in memory until the next attempt.
- **Playback controls:** play, pause, restart, seek in five-second steps, adjust playback speed from 0.25x to 4x and follow a selected element. The timeline displays the current time, duration and mission events. H hides or restores the Replay HUD, chat and standard GTA HUD components.
- **Free camera:** move with WASD and Q/E, look with the mouse or arrow keys, change FOV with the wheel, and use Shift or Alt to adjust movement speed. B toggles slow camera movement and M toggles smooth acceleration and deceleration. Both modes also work while playback is paused.
- **Character and vehicle detail:** recordings include CJ clothing, fat and muscle, supported skeletal poses for players and active NPCs, equipped weapons, combat actions, vehicle seats, door and trunk-lid positions, and trunk contents visible to the recording client. Dropped weapons and other pickups are displayed and rotate with replay time. Rocket trajectories and vehicle wrecks are reconstructed during playback.
- **Mission atmosphere:** playback uses recorded mission time and weather changes, native particle effects for shots and explosions, and approximate wheel effects. Spatial replay audio includes footsteps, shots, impacts, reloads, engine start and engine loops. Mission music, objective audio and 3D sound objects can be replayed and independently toggled with Mission audio or N.
- **Documentation:** `REPLAY_PL.md` describes the recording format, controls, limits and manual test scenarios.

### Changed

- **Playback reconstruction:** movement, rotation, recorded poses, vehicle doors and object scale are reconstructed from the timeline. Seeking rebuilds the scene across creation, removal, vehicle destruction and seat changes. Finer samples for the local player and their vehicle improve tight turns, while large jumps and long gaps avoid interpolation.
- **Appearance and effects:** replay characters use the editor's neutral-light shader, with muzzle-flash textures excluded. Recorded particle events and audio follow the playback clock. Vehicle explosions create local visual wrecks without replaying mission damage.
- **Legacy player routes before cutscenes:** a legacy walk immediately followed by a cutscene starts after the first shot frame. The editor's option to finish a player route before the following cutscene remains available.
- **Teleport objective placement:** teleport objectives use the player placement controls in the editor.
- **Editor cursor:** the native cursor remains visible in the mission editor.

### Removed

- Replaced the Replay tab's “Coming soon” placeholder with the recording library and controls.
- Replay playback hides editor object previews, sound and effect markers, blips and camera cones, and restores the editor previews on exit.

### Fixed

- **Legacy: texts with line breaks:** some DYOM missions store every text with a line break at the end, and every objective failed with "Invalid Text.". Line breaks at the end of a text are now dropped when a .dat is read, and any inside a text become GTA's ~n~.
- **Legacy: more than 100 actors:** converted missions may hold up to 200 actors and 100 vehicles, but their objectives could only point at actor 1-100 and vehicle 1-50 ("Invalid Actor ID"). Actor and vehicle ID fields of legacy missions now accept the larger range; the editor keeps its limits.
- **Legacy: "leave car" actor in a taken driver's seat:** an actor that starts in a car to step out of it was put behind the wheel even when another actor was driving that car at the same time ("Two actors share the same starting seat."). It now takes a free passenger seat, or starts next to the car when every seat is taken.

### Known limitations and work remaining

- Replay records what the recording client can see. Streaming, network delay and the sampling interval can omit or approximate short events and remote movement. Animation, aiming, crouching, vehicle entry and tight routes need further in-game verification and tuning; exact reproduction is not guaranteed.
- The surrounding GTA world is not fully recorded. Traffic, world changes, physics, custom vehicle colours and modifications, and some damage or effects may differ. Particle systems are recreated and individual particles are not recorded. Trunk contents are recorded when visible in the recording client's trunk view.
- Replay sound effects include synthetic samples. Mission audio depends on the source remaining available and seekable; browser-based sources, including YouTube, are omitted. External server HUDs may remain visible when the standard HUD is hidden.
- A recording stops at 15 minutes, 60,000 state entries or 1,000 tracks. Larger co-op missions need profiling for memory, disk usage and frame rate. Older recordings lack data introduced after they were made.
- Replay changes were covered by automated Lua tests and require further visual, audio and co-op testing in MTA:SA, including after resource restart and while seeking.

## 0.8.0 - Mission editor rework

### Added

- **Single editor workspace:** a compact, dark editor with a left-hand icon sidebar, an active-tab highlight, consistent controls, a draggable title bar and aligned panels. Mission statistics are shown in the Mission tab; the Settings tab has a live text-size preview.
- **Co-op tab:** browse saved missions, see available server players, invite a player, view the lobby and its participant count, choose random guest skins and start co-op. The saved mission list and co-op requests are refreshed independently.
- **Replay tab:** added a non-functional placeholder marked “Coming soon”.
- **Player equipment:** select armour beside ammunition, choose starting equipment and cycle the equipped item forward with left click or backward with right click. The preview and player information update with the choice; the selected item is equipped when the mission starts. Older missions without an equipped-item setting keep their existing primary-weapon behaviour.
- **Actor editor:** edit the selected actor in collapsible General, Combat settings, Behaviour, Vehicle settings and Animation sections. Choose skins, spawn/hide/protection objectives and mission vehicles from lists; set patrol and glue positions, browse animations and open the action queue. Actor assignment to a vehicle is previewed immediately and Cancel restores the saved assignment.
- **Vehicle editor:** edit selected vehicles in collapsible General, Protection, Trunk and Vehicle route sections. Select models and objective references from lists, open the workshop, record, draw, clear and preview routes, and edit six trunk slots and their ammunition in two rows of three.
- **Safer editing:** actor and vehicle changes remain drafts until Apply changes; Cancel restores saved values. Selection, tab changes and other operations that would discard a draft are guarded. Successful Apply changes reports confirmation.
- **List interactions:** wheel scrolling in actor and vehicle property panels; clearer enabled/disabled actions for selected objects and pick-ups; vehicle names and models in separate list columns; actor and vehicle lists with consistent ID and Stage columns.
- **Objective and action workflows:** Enter vehicle selects an existing mission vehicle from a list; unavailable saved references remain visible. Action queue places Add jump beside Add move.

### Changed

- **Mission:** aligned and enlarged field labels, placed statistics in the main panel and simplified Saved missions by removing the cover area and moving co-op controls to the dedicated tab.
- **Player:** grouped Starting point, Select skin, health, options, weapon, ammunition, armour and Select equipment. Expanded the player preview background and zoomed the portrait; player information puts Armour under Health and Ammunition under Weapon, fits the six main rows and hides its scrollbar while allowing wheel scrolling for further equipment.
- **Actors:** Add actor opens the skin browser; the list keeps a search field and columns ID, Stage, Name, Skin and Group. General settings include health, Must survive, objective protection, spawn/visibility, marker settings, name and health and skin. Labels, dropdown capitalization, section spacing and buttons were adjusted for the dark editor. Fixed actions, including Action queue, Move, Delete, Apply changes and Cancel, stay accessible.
- **Vehicles:** the list offers search and ID, Stage, Name and Model columns. Workshop, Move, Delete, Apply changes and Cancel remain accessible; route actions are grouped inside Vehicle route. Trunk follows Protection. Model, objective and trunk controls were adapted to the right-hand panel.
- **Navigation and presentation:** aligned headings, descriptions and panel edges for Mission, Player, Co-op, Replay, Settings, Objectives, Objects and Pick-ups. Updated the settings layout, mission statistics, scrollable panels, dropdowns, hover feedback, action buttons and preview styling. Moved actor and vehicle name/health bars closer to their models.
- **Messages:** shortened editor activation and mission-loaded messages by removing outdated placement and /dyom instructions.

### Removed

- Removed the former selectable editor themes and the separate Stats tab in favour of the single dark layout and Mission statistics panel.
- Removed the actor and vehicle duplicate property inspectors and their Edit context-menu entries, redundant actor More options, actor group/stage filters, manual actor position/rotation fields, and the vehicle Appearance section duplicated by Workshop. Existing data remains available through the supported editor controls and mission format.
- Removed Player Rotate player and the direct Skin ID field; skin selection and Starting point remain available. Removed the saved-mission cover area and co-op controls from the library window.
- Removed the Special character selector from actor properties; previously saved characters are preserved unless their skin is changed.

### Fixed

- Fixed Play from this objective not invoking the selected-objective test, and corrected the equipped-item preview and reverse cycling.
- Fixed editor header corners drawing outside the rounded frame, uneven actor/vehicle section spacing, clipped or misaligned labels and inconsistent selection feedback.
- Adjusted actor/vehicle health-bar placement and reduced excess space in the trunk slot dropdowns and property panel.

### Earlier unreleased gameplay and co-op changes included in this release

- **Co-op: everyone sees what actors do (client/ped_acts.lua):** the game that runs an actor sends 8 times a second what it does (walk / run / sprint, strafe, ducked, aiming, firing and its aim point) and the other players' games play it on their copy. Partners now see enemies take cover, aim and shoot at them, and those shots are real in the partner's own game, where a player's damage is decided: an enemy fighting a partner hurts the partner whoever's game runs it, once. Damage to actors stays with the game that runs the hit actor, and the updates carry timestamps (a slow PC sees it less smoothly, never out of order). This replaces the old walk-only mirror.
- **Enemies share themselves out fairly:** among the players an enemy has a reason to fight (seen, close by, shot at it) it takes the one the fewest enemies are on, keeps that target at least 6 s, then chooses again; with two players each draws about half, with three a third (also when one of them does most of the shooting). The actor's game always follows the server's pick when that player is in sight, and police on foot and in cars use it too.
- **Legacy vehicle routes on the ground:** cars, bikes and trucks on a DYOM route are now driven along the points with their own physics (the driver of editor routes), so they stay on the road surface and collide with walls; the recordings built from the route points ran in straight lines and flew over dips, sank into hills and went through buildings. Aircraft and boats keep the recorded playback. A "leave car" driver still steps out at the end of the route. A route car that is stuck against a wall or another car backs off for a moment while turning towards the route, then drives on (editor routes too).
- **Cutscenes load the filmed place:** GTA loads the world's collision around the player's body, not around the camera, so a cutscene filmed far from the host showed buildings popping in and filmed actors and cars dropping through the ground. When the camera is more than 80 m from the host, the host now waits hidden at the camera like the partners do; the screen stays black on the first frame until the ground there has loaded (at most 3 s) and the cutscene's time starts then. When the cutscenes end, fail or the mission stops, the host goes back exactly where they were, back into the car and seat. Cutscenes that film the player or a filmed player walk are unchanged.
  - Players waiting at the camera are ignored by enemies, followers and police; during cutscenes the actors there are run by the game of a player standing at the camera, and no actor sleeps.
- **Actor sync rework (co-op):** one module (server_ped_sync.lua) now decides whose game runs each actor and what each enemy fights, replacing the separate hand-over and reassign rules.
  - **Owner:** the closest mission player runs an actor, with a 25 m margin and at least 3 s between changes; the player an enemy is fighting takes it over within 50 m, so its shots are decided in that player's game. The new owner continues from the actor's AI state (patrol progress, route broken off, alert time, post) instead of starting over, which removes most snapping back.
  - **Asleep when nobody is near:** an actor with no mission player within 140 m is frozen (no game could simulate it with the world's collision loaded, which is how actors ended up walking into walls) and wakes at 125 m. Not during cutscenes.
  - **Targets from the server:** each enemy keeps a threat list (damage from any player, who it saw, who is close) and the server publishes its target; the actor's game prefers it, alert actors see it, and assault / patrol units go to look for it when it is out of sight. Partners are no longer ignored, and any player who shoots an enemy draws its attention. Hits from players who do not run the actor still go through the server, so every player damages every enemy.
  - **Animations for late viewers:** every animation the server puts on an actor or player is stored on it; a game that brings it into view later (a partner arriving, a rejoin) plays it for the time it has left.
  - **Faster ped sync:** the resource asks for `ped_sync_interval` 150 ms when it may change server settings (otherwise the server log says to set it in mtaserver.conf).
- **Partner skins:** with random skins off and a mission whose player is CJ, partners keep their own skin instead of all becoming CJ.
- **Objects without collision can be destroyed:** plants such as the weed in DYOM3's barns let bullets and fists pass through, so only explosions damaged them. Now a shot whose path goes through such an object hits it, and the flamethrower (in front of the player, up to about 7 m) and melee blows (about 2 m) damage the breakable object in front of the player. Solid objects keep using GTA's own hit events.
- **Entrances with E:** walking into a yellow arrow no longer warps at once; standing in it shows "Press E to go in / out" and E goes through.
- **Actors stuck in objects:** an actor standing on a mission object (DYOM3's enemies on stacked hay bales, crates, scaffolds) is held in place when it appears until a player's game reports that the object under it is solid; before, the actor could appear a moment before the object's collision, drop into it and stay stuck inside. A hit lets it go at once. The legacy height fix no longer pulls actors down at all (one that floats falls by itself), and does not pull pick-ups or checkpoints down when a mission object is under them.
- **Pictures load faster:** the pictures of a mission (the first 10) are sent to every player in the background as soon as the mission starts, at up to 1 MB/s instead of 200 KB/s, so the "Show picture" objective only sends a short "show it now" and the picture appears at once. A picture that is still on its way appears the moment it arrives (one that waits for its objective is not shown once that objective is over). Pictures already sent are not sent again in later missions or retries.
- **Merged with main (b6c3575):** the animation repair for players who see an actor later and the client-side tie-break between teammates are folded into the new system (one animation store, "dyom:anim", with stream-in replay and a repair of looping clips; the server's fair target split). From that commit, unchanged: teleport skin changes apply to the whole team and survive rejoining and retries; interior spawns and teleports use the mission coordinates without sideways offsets; yellow arrows use the mapped doorway and cancel a pending warp when the player is moved during the fade; downed players are not targeted; hits from other players notify the game running the actor; movement controls are released when another game takes an actor over.
- **Headshots:** instant kills use a single report, immune hits stay blocked and normal hits from guests use the game's damage without an extra instant-kill rule.

- **Routes stop at the end:** actor routes, actor "move" steps and the player route no longer circle a point they cannot reach or walk on after the last point. A point counts as reached when the walker is close, has run past it, or it is out of reach above or below; a point the walker makes no progress towards for a few seconds is given up. The player route ends as soon as the player's game has walked it.
- **Legacy driver follow / attack:** DYOM drivers that follow or attack the player now use the same driver AI as the editor's "Driver AI" property (real driving with the car's physics) instead of the robotic movement that made cars fly, sink into the ground and turn sideways. Aircraft keep the old movement.
- **Entrances built in:** the yellow entrance / exit arrows come with DYOM (enex_data.lua, 229 entrances); the "interiors" resource is no longer needed. Rooms shared by several entrances (24/7, Ammu-Nation, burger bars...) have one exit that takes each player back out the way they came in.
- **Garage doors:** garages open when a player comes close and close when everyone has left, in and out of missions; the police impounds stay shut as in the game. **Pay 'n' Spray** works: drive in and stop, the door closes, the car comes out repaired and resprayed and the wanted level drops (to the mission's minimum; not when an objective locked it), $100 when the player has it. The Royal Casino Pay 'n' Spray door, which MTA cannot open, is removed in the players' games instead.
- **Glue to a vehicle with J:** stand on any vehicle and press J (command `dyomglue`, can be rebound) to stick to it, press J again to let go; in and out of missions, made for co-op. A mission's own "Glue player to vehicle" objective still decides while it runs.
- **Drive-by with the right mouse button:** in a vehicle, right click leans out with a gun (left click fires), right click again sits back. Passengers can use pistols, SMGs, shotguns and rifles, drivers SMGs only.
- **Combat:** mission actors deal half damage to players (legacy actors 0.3, was 0.5). Enemies now shoot at a player in a car instead of standing and aiming: the player's own car no longer counts as cover. At 3+ stars, police car crews carry an MP5 and fire drive-by bursts at the player and their car now and then.
- **Heights in legacy missions:** actors, pick-ups and checkpoints that come out under the ground or floating a little are put onto the ground by the players' games when they come close (flying checkpoints high in the air are left alone). Checkpoints are now reached as a cylinder (inside the radius and within its height), so one a little off in height can still be reached.
- **Legacy clean-up:** random DYOM missions downloaded from the website (legacy/random_<id>.dat) are deleted 60 minutes after the download, and the oldest go early when there are more than 20; a mission someone is playing is kept until it is over. Files left from an earlier server session are counted from the resource start. Converted legacy missions kept in memory are dropped when nobody has used them for 30 minutes (again, not while being played). Both times are at the top of server_legacy_random.lua (`KEEP_MINUTES`) and server_legacy.lua (`CACHE_MINUTES`).
- **Actor jump:** the actor action queue in the editor has a new **Add jump** step: the actor jumps once (forward, or straight up with "Jump forward" off) and the queue goes on after the landing. Legacy DYOM missions now play the actor animation **-8 jump** the same way (one jump forward when the actor appears) instead of skipping it; the actor then behaves normally and does not hold its ground like route or animation actors.
- **Co-op rejoin:** a partner who crashes or loses the connection keeps their place for 10 minutes. When they come back to the server, a chat message offers **/dyomrejoin**; it puts them next to the host with half health and the weapons they had, and brings their game up to date with the mission (current objective and time limit, markers and blips, pickups, effects and 3D sounds, security cameras, the clock, music and weather). A partner who was kicked or banned, or who left with /dyomdecline, gets no slot. The host is told when a partner drops out and when they rejoin. A retry keeps the slots. Untested in MTA.
- **Export ZIP** now announces in chat when archiving starts. The completion message gives the path to the ZIP on the server.
- **Browse skins** displays and searches the MTA:SA model names for player and actor skins (for example, `swmotr1` for ID 77 and `fam2` for ID 106).

## 0.7.1 - Mission editor and trunk refinements

- Vehicle settings have a dedicated **Trunk** tab with six slots in two rows and an **Ammo** field below each item. The trunk always closes when the player walks away, including in missions that previously disabled this behaviour.
- The **Open trunk [E]** hint sits near the rear edge of each vehicle. Sentinel trunk items sit farther inside the boot, with tighter spacing and smaller models.
- **Vehicle Workshop** preserves the open or closed state of the doors, hood and trunk when applying changes or placing a new vehicle.
- Right-click menus include **Duplicate** below **Cut** and **Move** below **Delete** for actors, vehicles, objects and objectives. **Duplicate** inserts copies after the selected rows without changing the clipboard. **Move** uses the position editor, camera settings or objective order as appropriate.
- Removed the separate **Clone actor** and **Clone vehicle** buttons. Their actions are available from the right-click menus. **Draw route (freecam)** occupies the old vehicle button position.
- Reordered the actor placement controls, aligned the objective buttons within each row and renamed **Play from here** to **Play from selected objective**. The object controls now use **Spawn at** and **Hide at**, and the mission marker setting is **Show marker**.
- **Mission audio** and sound objects use a full-width **Choose** button for local files. Cutscene previews play the assigned sound, and local audio previews show actual download progress.
- **Stats** shows the local audio file count, total size and maximum file size in MB. **Refresh audio** handles MTA directory paths and reports why a file was skipped.
- The mission library remembers the owner when a folder is temporarily removed and restored. A previously imported package can also be edited by its matching author account when the folder uses that account's prefix.
- The respawn confirmation shows the number of the objective at which the respawn was set.

## 0.7.0 - Mission packages

- Save missions in `missions/<author>_<title>/`, with `mission.json`, optional cover art and per-language subtitles. Older standalone mission JSON files still load.
- Drop MP3, OGG or WAV files into a mission's `audio/` folder and use **Mission files → Refresh audio** to generate `audio.xml`. Assign local audio to mission music, objectives, cutscenes or 3D sound objects.
- MTA transfers local audio to players on demand, including in co-op, and caches it for replay. New recordings can be added without restarting the resource or setting up separate hosting.
- Check referenced files, save a copy of a mission and its assets, or export the whole folder as a ZIP from **Mission files**.
- Selected object previews appear in the free space beside the editor. The retry objective is named **Set respawn**.

## 0.6.6 - Seats: only a chosen driver's seat makes a player drive
- Reverted 0.6.5's change for legacy "sit in car / enter car": a driver's seat chosen in DYOM (with or without driving behaviour) puts the player behind the wheel again, as in DYOM.
- A player whose seat is a passenger seat is never put in the driver's seat: a taken passenger seat falls back to another passenger seat only, for the host and for co-op partners.
- Co-op partners never get the driver's seat from the game, in editor missions too ("Place player in vehicle", cutscene return); only the host's own seat choice can be the driver's seat. A partner who got behind the wheel himself stays there.

## 0.6.5 - Known-bugs pass (teleport, actors, cars, cutscenes, entrances)
- Teleport player: every player is moved (host on the spot, the others to its right and left). Anyone glued, carried on a player route or in a car is freed first, and a second pass half a second later moves any player the first one missed.
- Teleport player can now also give a weapon and set the health ("Give weapon", "Ammo", "Set health" in the editor). Legacy missions use it: DYOM's teleport objectives set the player's skin, weapon (48 = random) and health, which were dropped before. The start weapon was already given to every player.
- Actors no longer run ahead and jump back in co-op: the copy of an actor steered by another player's game only plays the walk / run animation in place, its position comes from that game. A "hold position" actor is only put back when it is more than 12 m away (was 6 m, which looked like a snap back).
- Legacy "sit in car / enter car" for the player: a driver's seat with no driving behaviour set puts the player in a passenger seat, and a taken seat falls back to another passenger seat, never to the driver's seat. Co-op partners only take passenger seats in legacy missions. (First part reverted in 0.6.6.)
- Legacy actors who sit in or enter a car as its driver and have a route now drive it also when the car was already there before they appeared.
- Cutscenes in co-op: the other players wait hidden at the camera (or at the filmed actor / host), so the world loads in their game too. When the cutscenes end they are put next to the host, or in the host's car's free passenger seats.
- Entrances (yellow arrows): missions get the warp points of MTA's "interiors" resource inside their own dimension, for every player. /dyomenex says how many were found; the "interiors" resource has to be running.
- Untested in MTA.

## 0.6.4 - Random mission for a co-op lobby
- The random button only played together with a lobby made for a specific mission (Invite needed a mission selected), so in practice it always started for the host alone. Now, in /dyomlegacy, Invite with no mission selected invites players to a random DYOM mission; when they /dyomjoin, the host presses Random (online) or types /dyomstart, and the downloaded mission starts for everyone who joined.
- Random (online) waits while an invited player has not answered yet (and says who), instead of starting without them.
- With other players on the server and no lobby, Random says it is playing alone and how to invite.
- Untested in MTA.

## 0.6.3 - Legacy: far-away route cars and trailers (DYOM5 bug check)
- Fixed: cars and bikes on a recorded route that were far from the player when their route started (e.g. the bikes in DYOM5's opening cutscenes, filmed far from the player) did not move. Each game ended the recording when the vehicle was not streamed in yet, because its driver was not known there, and the host was forced to be the syncer of a vehicle it did not have loaded. Now the recording keeps running and the vehicle jumps to the right spot when it streams in; MTA picks the closest player as the syncer, and with no player near, the server moves the vehicle.
- Co-op: a route vehicle more than 150 m from every player is no longer forced onto one of them.
- Fixed: a trailer placed right behind a truck (DYOM5's petrol tankers behind the Roadtrains) stayed behind when the truck drove off. San Andreas hitches such trailers by itself, MTA does not; the legacy player now attaches them when they appear (trailer within 15 m behind a truck that can tow it, facing about the same way).
- DYOM5.dat added to the legacy folder as a test mission.
- Untested in MTA.

## 0.6.2 - Photo objective uses your own camera
- Photograph vehicle: no P key and no drawn viewfinder. The photo is taken with the camera weapon, which the objective does not give out: every player who already has a camera (pick-up, start weapons...) can take it. A player without a camera gets a chat hint when the objective starts. The server checks that the photo came from a camera.

## 0.6.1 - Co-op for every player, legacy gaps closed (branch 0.6-Pictures)
Co-op objectives (editor and legacy missions):
- Place player in vehicle: the host takes the chosen seat, every other player the free seat closest to it (players left without a seat stand next to the car).
- Approach actor: every standing player has to come close.
- Follow discreetly (actor / vehicle): the player closest to the target is the one who counts.
- Remove weapons: every player loses their weapons.
- Photograph vehicle: no camera is handed out any more. Every player sees a viewfinder and takes the photo with P while the vehicle is in the middle of the screen (a camera you already own still works). (Replaced in 0.6.2.)
- Glue player to vehicle / mounted gunner: a random player is chosen.
- Player route: only the host walks; the other players are hidden and carried with the host, then put down next to them when the route objective ends.
- Player animation: plays on every player. A player animation right before a cutscene keeps playing through the cutscenes until they end or another player animation starts.
- Vehicles on a route (editor routes, recordings, legacy routes and chases) are steered by the closest player's game, so they no longer stop or stutter when the host is far away. A legacy route car continues from where it is when another player takes it over.
- Traffic appears around every player (each extra player adds half the normal amount, at most double).
- Rewards: every player gets the full reward.
- Security cameras: the camera is a server object, so every player sees the same camera and sweep; an alarm rests the camera for everyone.
- Friendly followers: one follower follows a random player; several are shared out between the players.
- Cutscenes: no more fade to black at the end of each cutscene. The "Fade" option only fades in when a cutscene sequence starts.
- Vehicle trunk in co-op: the server now allows for the small delay with which it sees a partner and a parked car, and tells the player why a trunk did not open ("Stand right behind the vehicle..."). Please report the message if a partner still cannot open one.

Legacy (DYOM 8.1) missions:
- Moving objects: gates, doors and lifts open while any player is near and close when everyone left; objects with a permanent route move along it (once or looping, 0.1 / 1 / 5 m/s).
- Car colours: DYOM colour numbers are converted with the San Andreas colour table.
- Pick-up objectives with health or armour heal / give armour (bribe and jetpack pick-ups work too).
- Effects: fires, explosions, explosion types and all 67 particle effects become Effect objects. The editor's effect list now offers every game effect and all 13 explosion types.
- Actors keep walking / running / crouching their route or playing their animation, and only break off when a player comes within 9 m or shoots at them. Also an actor option in the editor: "Keep route / animation until a player is close or shoots".
- Crouched routes (-10): actors crouch-walk (patrol / move speed "crouch"), the player crouch-walks on a walk route.
- Player "enter car" / "sit in car" / "leave car" (-4 / -6 / -5): the player sits in the nearest car (seat from the route field), co-op partners take the free seats.
- Chasing drivers pick a random player; walk routes carry co-op partners like the player route.
- Skins: Big Bear (1001 -> 310, 1002 -> 5), Suzie (1025 -> 42) now have skins; fixed wrong skins for Janitor (1009 -> 309), Ryder 2 / 3 (1020 / 1021 -> 300 / 301) and Smoke in vest (1024 -> 311, was the invalid 149). Model 289 is DYOM's "random actor" and now picks a random ped like DYOM.
- Random (online) and the legacy list start the mission for the whole co-op lobby (players who accepted the invitation).
- Untested in MTA; the three test missions still translate and validate, the trunk test passes.

## 0.6.0 - Pictures on screen (branch 0.6-Pictures, based on experimentallegacyv2 0.5.13)
- New objective "Show picture" (Optional: Events): shows a png or jpg picture from a web link (direct links; Google Drive and Dropbox share links are converted to direct downloads).
- Settings: position (centre, top, bottom, left, right, the four corners, or fullscreen with black bars), width in % of the screen (the picture keeps its proportions), seconds on screen, fade in / out, and "Wait until it ends" (on: the objective ends with the picture; off: the next objective starts at once and the picture stays up for its seconds). The objective text is shown as a caption.
- "Preview picture" in the objective window shows it with the current settings over the editor; `/dyompicture <link>` previews any link for 5 seconds.
- The server downloads each picture once (up to 2 MB, checked to really be a png / jpg), caches it, starts downloading a mission's pictures when the mission starts, and sends them to every co-op player. If the server has no internet (or no fetchRemote ACL right), each player's game downloads the picture after MTA's one-time permission prompt for that website.
- GIF animation is not supported yet (MTA textures are still images).
- Untested in MTA; checked with simulations of the download, delivery and drawing.

## 0.5.13 - Co-op audio diagnostics
- 3D sounds (sound objects) are moved into the player's mission dimension; MTA creates them in dimension 0.
- New command `/dyomaudiostatus`: lists the mission audio playing in your game (link, playing / waiting for the YouTube permission / muted / silenced) and whether YouTube is allowed. Run it on each co-op player to find out why one hears nothing.
- Checked: the server sends music, objective sounds and sound objects to every co-op participant, and nothing in the client limits audio to the host.

## 0.5.12 - Legacy: weaker enemies
- Legacy actor health: up to 100 stays as set; health above 100 counts a quarter, at most 150 (DYOM 250 -> 138, 500 -> 150; was capped at 200). Applies to actors and kill targets.
- Legacy actors deal half damage to players (also in co-op: each player's game reduces the damage it takes). Police keep their own scaling.
- All three values are at the top of server_legacy.lua (LEGACY.HEALTH_EXTRA, HEALTH_MAX, ENEMY_DAMAGE).

## 0.5.11 - Co-op: actors fight the player in that player's own game
- An actor targets the closest player (the one who just shot it counts as closer). MTA simulates an actor's gunfire only in the game that syncs it, and damage to a player is decided in that player's own game, so an actor aiming at the second player used to fire only on the host's screen: the partner saw no shots and took no damage.
- Now, when an actor has fought another player for 0.8 s, its syncer hands it to that player's game (server-checked: only the current syncer may ask, the target must be a living player within 150 m in the same dimension and interior, at most every 3 s per actor). Its shots then happen where they can hit. Movement is still mirrored to the other players.
- Actors in vehicles are not handed over (the vehicle's sync stays with its driver logic).

## 0.5.10 - Co-op and police fixes (regular and legacy)
- Fixed: after a mission ended (passed, failed, /exitmission) during a legacy walk route, the player kept walking forward with turning disabled. The walk now stops with its objective, the end of the mission and death, and the end of every mission releases forward / turn / sprint controls as a safety net. The legacy walk also called setPedControlState without the player argument.
- The end of a mission also clears any animation left on the player, detaches a glued player and ends a drive-by pose.
- NPCs now notice the co-op partner: an actor hit by any player turns on that player for 15 s, with a sight radius of at least 60 m (actors ignored attackers outside their attack radius, 5 m by default). Hits by a teammate on a ped synced by another player reach the AI too (the duplicate damage is still cancelled).
- NPC sync: an actor moves to the nearest player's game when its current syncer is more than 60 m away (was 90 m) and a teammate is at least 25 m closer.
- Police: a teammate's shots on a cop synced by another player were dropped, so cops seemed unkillable ("terminator"). Police now use the same co-op damage relay and syncer handover as mission actors.
- Police balance: killing mission enemies or friends gives no wanted level (neutral bystanders and traffic a little). The first cop killed gives 1 star; after that about 4 more kills per star. Gunfire and hits on cops are throttled and add little; vehicle explosions add little. Stars rise by at most one every 15 s. Example: 1 cop kill = 1 star, 5 = 2 stars, 11 = 3 stars.
- Traffic pedestrians walk instead of sliding on the second player's screen (their movement is mirrored like mission actors and police).
- Legacy: killed actors drop their weapon, as in DYOM 8.1.
- Untested in MTA.

## 0.5.9.5 - Random mission: base64 fix
- The client -> server transfer used base64Encode / base64Decode, which current MTA versions no longer allow; now encodeString / decodeString ("base64").
- Note for servers hosted over Radmin VPN (or any LAN-only adapter): if `<serverip>` in mtaserver.conf is the VPN address, MTA sends all outgoing requests through that adapter, which has no internet (status 28 timeouts). Leave `<serverip>` empty; players can still join through the VPN address.

## 0.5.9.4 - Random mission downloaded by the player's game
- Servers without internet access (or without the fetchRemote ACL right) can still play random online missions: the player's game downloads the mission instead. The first time, MTA shows a one-time prompt asking the player to allow dyom.gtagames.nl (the same kind of prompt as YouTube audio). The file is sent to the server, checked and played exactly like a server download (saved as `legacy/random_<id>.dat`, retry and co-op work).
- The server tries itself first; after one connection failure it remembers that and lets the players' games download from then on (until the resource restarts).
- If the player declines the prompt, or their game cannot reach the site either, a random local mission is played with a message saying why. A download that never answers is cancelled after two minutes.
- The background list request has its own queue, so it never delays a download.

## 0.5.9.3 - Random mission: no list wait, /dyomnettest
- The mission list page timed out on a live server (status 28). The random mission no longer waits for it: it downloads a random mission ID right away; the list is read once in the background only to learn the newest ID.
- Shorter timeouts (10 s, one connection attempt per address).
- New command `/dyomnettest`: tests the server's internet access (example.com) and a mission download from the DYOM website over HTTPS and HTTP, and prints each status and time in chat and the server log.

## 0.5.9.2 - Random mission: direct downloads, diagnostics
- The random mission no longer depends on the website's list pages (their layout is unconfirmed). It downloads a random mission directly from `download/<id>?slot=1`, the same file a mission page's "download for slot 1" link gives (checked on the live site), and skips deleted IDs (up to 10 tries). The list page is only read to learn the newest mission ID (about 90000 otherwise).
- Requests send a browser User-Agent. Every failed request is written to the server log with its status (below 100 = connection error, e.g. 28 timeout, 60 SSL certificate, 6 host not found; 403 / 404 = refused / not found).
- When the site cannot be reached at all it gives up after the first attempt instead of trying ten times.

## 0.5.9.1 - Random mission: ACL request
- meta.xml now asks for the `function.fetchRemote` right that `/dyomrandom` needs. MTA blocks it until an admin allows it once in the server console: `aclrequest allow <resource name> function.fetchRemote` (or `aclrequest allow <resource name> all`).
- Until then, `/dyomrandom` says what is missing (in chat and the server log) and plays a random local mission instead of trying to download.

## 0.5.9 - Legacy player: random online mission (from Rainbomizer)
- Ported the "DYOM Randomizer" of SA Rainbomizer 3.2: "Random (online)" in the /dyomlegacy window, or `/dyomrandom`, downloads a random mission from the DYOM website and plays it with the legacy player. Same method as Rainbomizer: mission list -> random page -> random mission -> "download for slot 1" link.
- The download is saved as `legacy/random_<id>.dat`, so it shows up in the /dyomlegacy list and works with retry and co-op invites. The newest 20 downloads are kept.
- If the website cannot be reached, or three downloaded missions cannot be converted, a random local .dat mission is played instead (with a chat message saying why).
- Needs the server to reach dyom.gtagames.nl (fetchRemote) and a writable legacy folder. The website's pages are untested here; Rainbomizer's parsing dates from 2021.

## 0.5.8 - Legacy player: objective freeze fix, /dyomlegacycheck
- Fixed legacy missions freezing at "Peds / cars behaviour" (traffic) objectives. The traffic, wanted-level, placed-object and recorded-route modules learn which mission starts from its last validation; legacy missions were cached, and opening the /dyomlegacy list validated every file, so those modules watched the last listed mission instead of the one being played. Legacy missions are now validated again right before they start. This also fixes wanted-level objectives and placed objects in legacy missions.
- New command `/dyomlegacycheck`: loads every .dat in the legacy folder and prints the full result in chat (the error text, or the list of unsupported features).

## 0.5.7 - Legacy player: fixes for other DYOM missions (DYOM3)
- Fixed "Actor #37. Invalid Hide after objective": DYOM authors use hide values such as 999, 1005 or 1012 for "never hide"; any hide value past the last objective now means never (only -1 was recognised before).
- Fixed 100-objective missions failing: the header's wanted limits used to add an extra first objective (101 in total). They are now applied when the mission starts (maximum 0 = no police), so DYOM objective numbers equal MTA objective numbers.
- Fixed cutscenes in "follow player" / "follow actor" mode failing with "Set the camera frame": DYOM stores their look-at point equal to the camera. Actor cutscenes whose actor is not present fall back to a static camera.
- Objects with the script's models -1 to -15 (e.g. -15 money stack) are placed instead of being dropped as effects.
- Neutral actors with DYOM's "hold" flag keep the default behaviour (GUARD is only valid for enemies).
- DYOM3.dat added to the legacy folder. DYOM1, DYOM2 and DYOM3 pass the test harness.

## 0.5.6 - Legacy player v2 (branch experimentallegacyv2, experimental)
- The `/dyomlegacy` player from `experimentallegacy` is merged onto 0.5.5 and checked against the DYOM 8.1 script (`scr.txt`). Every DYOM feature and its MTA DYOM equivalent is listed in `LEGACY_DYOM81.md`.
- Weapons: DYOM weapon IDs match MTA's; DYOM's own 47 (jetpack) and 48 (unarmed) no longer reach MTA as invalid weapons. A player starting with weapon 47 gets a jetpack.
- Pick-ups now give what they show: DYOM stores weapon pick-ups by weapon **model** (e.g. 356), which is now turned into the weapon (356 = M4), so picking it up gives the weapon. Health, armour, bribe, jetpack and the "other" pick-ups (money bag, briefcase, keycard...) are recognised, including the script's negative model numbers. Respawn modes once / respawn / fast respawn map to 0 / 30 / 10 s. The pick-up objective gives its weapon too, and "pick all" with the counter becomes a Collect pick-ups objective.
- Driver routes use the new robotic route recordings (the same precise playback as routes drawn in the editor), built from DYOM's route points at 72 / 108 / 144 km/h, loops and helicopters included. "Leave car" drivers still step out when the route ends. Chasing drivers and unsupported models keep the older robotic movement.
- Previously skipped objectives now work: peds / cars behaviour (traffic), time limit (set / add / stop), timer on (stopwatch), phone call, add money, subtract money. The header time limit becomes a countdown, the "timed" flag a stopwatch.
- Mission timer objective (also in the editor): new actions "set" (start a countdown with this many seconds) and "stopwatch". Retry points keep a timer started mid-mission.
- Cutscenes use their real DYOM camera mode: linear and smooth glides (from the previous cutscene's camera), follow actor, actor / player first and third person. DYOM's fade between cutscenes, the widescreen-off flag and camera shake are applied.
- Fixed: enemy actors used the old group name "enemy", so missions with enemies (e.g. DYOM2) could not load on 0.5; now enemy1 / enemy2 / friend / neutral.
- Fixed: car properties were read from the wrong bits (locked was bit 0). Now bulletproof, explosion, tyre and damage proof, locked and the health bar come from DYOM's bits 1-5 and 10; car health (1000 = undamaged) maps to integrity %. Cars the player must enter are never locked.
- Actor properties: hold (GUARD / ALLY_HOLD), follow (ALLY_FOLLOW), aware, headshot (instant kill), health bar. Actor health keeps its real value. Special actions: crouched walk (as walk), hide (random route point), aim, dies. All DYOM story characters (1000-1032) that MTA has get their skin.
- Kill objective targets get their weapon, accuracy, props and walking route.
- Entities that are never visible no longer break mission validation.
- Legacy missions may hold up to 200 actors, 100 cars and 50 pick-ups (editor missions keep their limits).
- Still not supported: riot mode, cutscene slow motion, actor jump, DYOM audio files, effect objects. They are listed in the server log when a mission uses them.
- Untested in MTA. Checked with a test harness: DYOM1 and DYOM2 parse, translate and pass the mission validator; a synthetic mission covers the new mappings.

## 0.5.5 - Interior browser
- Settings tab: "Browse interiors..." lists the San Andreas interiors by interior ID (about 130 places, coordinates from the MTA wiki) and teleports you into the chosen one so you can place actors, vehicles, pick-ups and objectives there. Placed items take the interior you are standing in.
- "Return to the normal world" in the same list takes you back to where you left the outdoors.
- Dropped from the 8.1 gap list on request: the test vehicle spawn tool.

## 0.5.4 - Cutscene fade toggle
- Cutscene objectives have a new option "Fade in and out" (off by default, so existing missions look the same). When on, the screen fades in from black at the start and fades out shortly before the cutscene's duration ends; the next objective brings the view back. Also applies to the editor's cutscene preview.
- Dropped from the 8.1 gap list on request: random actor/vehicle spawn locations, objective text import/export, and slow motion.

## 0.5.3 - Random actor options, bribe and jetpack pick-ups
- Actors: "Random skin each run" and "Random weapon each run" (a handgun, shotgun, SMG or rifle with at least 100 ammo). The mission file keeps the chosen values; the random pick is made each time the actor spawns, including after a retry.
- Pick-ups: "Police bribe (-1 star)" removes one wanted star unless an objective locked the wanted level; "Jetpack" gives the player a jetpack. Both work in solo and co-op (the bribe affects the host's wanted level).
- Not done: random locations (random spawn spots for actors, vehicles and pick-ups).

## 0.5.2 - Play from a selected objective
- Objectives tab: "Play from here" button and a right-click "Play from this objective" entry start a test run at the selected objective.
- The world is built as it would be after the earlier objectives (actors, vehicles and pick-ups that spawn or hide before it). The player starts at the latest earlier positional objective (checkpoint, collect, deliver, teleport, item), or at the start point if there is none.
- Not simulated for skipped objectives: money gains, weather/time changes, collected items and other effects. A retry after failing restarts from the first objective.

## 0.5.1 - Give / take money objective
- New objective "Give / take money" (Objectives > Original: Player). Choose give or take and an amount.
- The player's own money is never reduced. Gains and costs are added up during the mission and applied to the payout when the mission is passed: payout = reward + gains - costs, never below $0 and capped at $1,000,000. Only rewarded missions pay anything; test runs just show the running total in chat.
- Retry points keep the running total, so replaying after a failure cannot add money twice.

## 0.5 - Vehicle trunk inventory
- Configure six slots on supported vehicles for weapons, ammo, health or armour. Set item amounts, locking, interaction markers, automatic closing and refill timing in the mission editor.
- Open a trunk from behind the vehicle. Click a slot or its 3D model to take an item, and click an empty slot to store the equipped weapon and its ammo. Confirm before replacing a different weapon in the same inventory slot.
- Weapon cards use individual icons. Stored weapons, health and armour appear as 3D models. A small light on the trunk floor fades in on hover and fades out when the cursor moves away. Camera and item placements support per-model adjustments.
- Close the trunk with a right-click or by stepping away when automatic closing is enabled. Walk-away detection starts after the lid opens, and contextual prompts explain common obstacles.
- Co-op players share a trunk's contents, with one active viewer at a time. Retry points preserve stored items and pending refills. Existing missions start with empty values for the added slots.

## 0.4.30 - Audio window, objective sounds, sound objects, YouTube
- Settings tab: new "Audio..." button. The music link, volume and "Preview music" moved there from the Mission tab. New: "Mute the music from objective" and "Resume the music at objective" (0 = never / stay muted) silence the music for part of the mission.
- Every objective has a "Sound link", "Sound volume %" and "Loop the sound". The sound starts with the objective and stops when the next objective begins (or the mission ends).
- Objects tab: new "Place sound" button (list tag [SND]). A sound object plays its link in 3D while it is active (between its Spawn and Hide objective), gets quieter with distance and is silent beyond its radius. It can be previewed in its inspector.
- YouTube video links work everywhere (music, objective sounds, sound objects, previews). They play in a small hidden in-game browser, so MTA asks once to allow the YouTube domains. Playlists are not supported, and videos that forbid embedding will stay silent.
- `/dyommusic` (also `/dyomaudio`) now mutes all mission audio. At most 3 YouTube sounds play at once.
- Untested in MTA: the YouTube domain request and playback, and `setBrowserVolume`.

## 0.4.29 - Mission music
- The Mission tab has a "Music link" and a "Volume %" field plus a "Preview music" button. When the mission runs, the link plays as looping background music for the player (and for co-op partners) until the mission ends. Players can mute or unmute it with `/dyommusic`.
- Web links only: paste a direct mp3 / ogg link. Google Drive share links (`.../file/d/ID/view`) and Dropbox share links are converted to direct download links automatically. Drive can refuse large files or limit traffic, so a file host that gives a plain link is more reliable. If a link cannot be loaded, the chat says so. The link is saved with the mission and checked when saving (http / https only).
- Not in this version: sound objectives, sounds attached to objects. Untested in MTA.

## 0.4.28 - Vehicle routes: the vehicle drives on the road, not in it
- Points placed on a surface sat too low, so the ghost and the vehicle drove with the body inside the road. The lift above the surface now comes from the vehicle's real bounding box (at least 0.55 m above the surface).
- New in the vehicle route tool: Page Up / Page Down raise or lower the whole route (0.1 m, Shift = 0.5 m), so an already drawn route can be corrected without placing it again. Routes drawn with 0.4.27 on the ground need this (or a redraw). Untested in MTA.

## 0.4.27 - Vehicle routes drawn with the free camera
- New "Draw route (free camera)" button on the Vehicles tab, and in the Drive route objective: fly the camera, click to place route points anywhere (also in the air), exactly like the object route editor (E grab, Q delete, T insert, Backspace remove last, G air / surface, P ghost, R axis, , and . turn a point, K clear rotation, wheel distance). A translucent ghost vehicle drives the route while you edit.
- Extra keys for vehicles: `-` / `=` change the speed (5 km/h steps, Shift = 1 km/h), `L` switches between loop and play once. The screen shows the speed and the drive time.
- The points become a robotic recorded route (new `carrec_build.lua`): a smooth curve through the points, slower in tight corners, realistic acceleration and braking, the vehicle's pitch follows slopes, and point rotation (yaw / pitch / roll) is blended in. The vehicle follows it exactly and repeats it identically. The ghost plays the exact result. A route can last up to 180 s (the editor says if it is too long; raise the speed or use fewer points).
- Up to 60 points per route. Points are saved (`routePoints`) so a route can be edited again later; "Record route" and "Clear route" clear them. Old routes (recorded or with plain waypoints) keep working; plain waypoint routes open as points to edit. Route speed now allows 5-200 km/h. Untested in MTA. If vehicles tilt the wrong way on slopes, tell me: the pitch direction is one constant.

## 0.4.26 - Open doors, hood and trunk are kept in the mission
- "Doors / panels" on the Vehicles tab only changed the editor preview and was forgotten when the mission started, so the trunk was closed in a test run. The choice is now saved with the vehicle (new field `openDoors`) and the doors, hood and trunk are opened when the vehicle spawns. Old missions load unchanged. Untested in MTA.

## 0.4.25 - Object attachment: separate button, vehicle lookup fixed
- The object inspector has its own "Free camera: place on vehicle" button above the old "Free camera: edit route" button; the route button no longer changes meaning.
- Fixed "Vehicle ID x does not exist" when setting a vehicle ID on an object: the lookup used a variable the object editor does not have and now reads the mission's vehicles. Untested in MTA.

## 0.4.24 - Objects attached to vehicles
- Every placed object (Objects tab, Edit selected) has a new "Attach to vehicle (ID, 0 = none)" field with offset X/Y/Z and rotation X/Y/Z. An attached object is fixed to the mission vehicle and moves and turns with it (ramps, roof lights, cargo, armour plates and so on).
- "Free camera: edit route / place on vehicle" (in the object inspector): with a vehicle ID set it opens the visual glue editor with the object shown on the car. Click the vehicle to place it, R / F or the mouse wheel for height, arrow keys to move, Q / E and Z / X and C / V to turn, Alt for fine steps, Enter or right click to save. Without a vehicle ID the button still edits the route.
- The object appears when its spawn objective starts and is removed if its vehicle is hidden or destroyed. The vehicle must spawn at or before the object (the mission check says so otherwise). An attached object has no route of its own; collisions follow the object's setting, so switch them off for decoration that should not push the car around.
- The editor preview shows the object near the vehicle, not exactly on it. Saved in the existing object string as an extra trailing field, so older missions load unchanged. Untested in MTA.

## 0.4.23 - Glued actors: weapon and fighting
- A glued actor now keeps its weapon in hand: it is equipped again after gluing and re-equipped on the clients if the game puts it away.
- The heading follow no longer overrides the combat AI: while a glued actor aims or attacks (and for 1.5 seconds afterwards) it is turned by the AI towards its target, so melee and shooting work in every direction instead of only in front; when it is calm it turns with the vehicle again. Untested in MTA.

## 0.4.22 - Glued actors turn with the vehicle
- An actor glued to a vehicle kept the heading it had in the world when the vehicle turned. Every client now turns glued actors each frame to the vehicle's heading plus the actor's glue rotation Z, so they rotate with the car. New file `client/glued_actors.lua`. Tilting (glue rotation X / Y) is not followed this way. Untested in MTA.

## 0.4.21 - Mounted gunner: hidden HUD, gunner on the ground
- While the gunner is mounted, the game HUD (weapon, ammo, health, armour, money, clock, radar, wanted stars, vehicle and area names, breath) and the mission HUD (objective text and info lines) are hidden; only the crosshair stays. Everything returns on dismount, mission end or fail. The small debug readout is gone.
- The Mounted gunner objective has a new option **Mount on**: "vehicle" (as before) or "ground". With "ground" the gunner stands at a chosen spot (an invisible anchor object holds the player there), no vehicle is needed, and Ground position X / Y / Z are set with the **Place visually (camera)** button: fly with the free camera, click on the ground, R / F or the mouse wheel adjust the height, Q / E the facing, Enter or right click saves, Delete cancels. Saving is refused (validation) while the ground position is still 0, 0, 0.
- Untested in MTA.

## 0.4.20 - Mounted gunner: weapon hidden with an empty model
- Shrinking the draw distance did not hide the held weapon. The gunner's weapon model is now replaced with an empty model (new file `client/invisible.dff`) while mounted and restored on dismount, mission end or fail. Side effect: other weapons of the same model (for example enemies with the same gun) look empty too while the gunner objective is active. Untested in MTA.

## 0.4.19 - Mounted gunner: no turn limit, hidden weapon
- The camera turn limit is gone (the "Max camera rotation" option was removed); the player can look all around.
- The weapon the gunner holds is hidden as well: while mounted, the draw distance of the held weapon's model is set to nothing, and restored on dismount. Untested in MTA, this is the part most likely to need another approach if the weapon stays visible.

## 0.4.18 - Mounted gunner: normal camera, invisible glued player
- The first-person camera of the Mounted gunner is gone. The player is glued to the vehicle at the chosen spot and stays invisible while mounted (visibility returns on dismount, mission end or fail), the normal game camera is used, and the player always aims so the game's crosshair is shown. Movement, jump, crouch and weapon switching are blocked.
- The camera is held inside the Max camera rotation arc around the facing: when the mouse pushes past the limit the camera is set back to the limit instead of turning further. A small readout at the bottom left shows the turn angle against the limit, an internal sign, the weapon and the ammo. Untested in MTA.

## 0.4.17 - Visual glue editor
- Glued characters can now be placed with the mouse. Actors tab: new **Glue position...** button (the actor needs "Glue to vehicle" set first). Glue player to vehicle and Mounted gunner objectives: new **Place visually (camera)** button in the inspector.
- A free camera opens with the vehicle and a preview character. Click on the vehicle to put the character at that spot, R / F or the mouse wheel raise and lower it, arrow keys move it on the vehicle, Q / E turn it, Z / X and C / V tilt it (for lying down), Alt makes every adjustment fine, Backspace resets, Enter or right click saves, Delete cancels. The pink line shows the facing; for the mounted gunner the yellow lines show the camera arc.
- Untested in MTA.

## 0.4.15 - Mounted gunner objective
- New objective **Mounted gunner** (Optional: Player): the player is glued on top of a vehicle (position X / Y / Z on the vehicle and facing are adjustable) and sees the world in first person with a crosshair in the centre of the screen, like riding on a car roof and shooting. The camera can only turn within **Max camera rotation** degrees around the facing (default 180), pitch is limited too, and the character's body follows the camera. Movement keys, crouch and weapon switching are blocked; firing works with the mission weapon (default AK-47, weapon 0 keeps the current one).
- Add a second Mounted gunner objective with the action "dismount" to release the player. The mission ending or failing also releases the player.
- The existing "Allow drive-by" checkbox on the vehicle objectives is unchanged. Untested in MTA, so the best values for the vehicle position will need trying in-game.

## 0.4.13 - Glue actors and the player to vehicles
- **Actors:** new actor options "Glue to vehicle (ID, 0 = none)" plus offset X / Y / Z and rotation X / Y / Z. The actor is attached to the vehicle for as long as it exists (for example in a Picador trunk, combined with an actor animation). It cannot also have a vehicle seat. The vehicle must exist when the actor appears; changing or deleting vehicle IDs updates the glue reference.
- **Player:** new objective "Glue player to vehicle" (Optional: Vehicles) with Action attach / detach, the same offset and rotation fields, an optional animation and "Lock player controls". The player stays glued until a detach objective, or until the mission ends or fails.
- Untested in MTA. Glued enemies keep their normal AI, so use a Legacy / neutral actor for a passive passenger.

## 0.4.12 - XYZ rotation on object route points
- Every object route point can now carry its own X, Y and Z rotation. The object turns to that rotation by the shortest way while travelling to the point. Points without a rotation keep the old behaviour (automatic facing or none), and existing missions load unchanged.
- In the route editor: R switches the active axis (X / Y / Z), "," and "." turn the point under the crosshair (or the grabbed or last one) by 15 degrees, Shift for 1 degree, and K clears the rotation again. A pink arrow shows the heading and the label shows the values. The ghost follows the rotations.
- Untested in MTA.

## 0.4.11 - Free-camera object route editor
- The object inspector's route button is now **Edit route (free camera)**. You fly with the free camera and place route points anywhere, including in the air, instead of clicking on the ground.
- Real-time editing: the route is drawn live with numbered points. E picks up the point nearest to the crosshair and moves it with your aim until you click or press E again; Q deletes the nearest point; T inserts a point after the nearest one; Backspace removes the last point; left click adds a point (or drops a grabbed one).
- The mouse wheel sets how far ahead of the camera a point lands (Shift for steps of 5); G switches between placing in the air and snapping to the surface under the crosshair.
- Ghost path: a translucent copy of the object travels the route continuously using the object's speed, mode (once / loop / pingpong) and facing settings. P turns it on or off.
- Enter or right click saves the route, Delete discards it. Routes are stored as exact positions (the height offset is reset to 0 when you save with the new editor). The usual limit of 14 points applies.
- Untested in MTA. The old ground-click waypoint tool is no longer used for objects.

## 0.4.10 - Searchable pickers instead of dark drop-down menus
- New searchable picker window (`client/picker.lua`) with a search box, optional category list, double-click to choose and Select / Cancel.
- Objectives tab: the two drop-downs are replaced by one Add objective... button. The picker lists the categories on the left and the objectives of the chosen category on the right; searching matches category and objective names, and it reopens on the last category used.
- Pick-ups tab: the pick-up name drop-down is now a Pick-up: ... button with a searchable list. Objects tab: the category drop-down is a button with a picker.
- Actor, vehicle and objective inspectors: all option drop-downs (weapon, walk style, seat, group, behaviour, presets, colours and so on) are now buttons that open the picker. The clothing category and item menus are unchanged for now.
- Untested in MTA.

## 0.4.9 - Animation preview inside the Choose animation window
- The live animation preview is now part of the Choose animation window, to the right of the animation list, with the selected animation's name under it. The side panel on the editor page was removed.
- The preview runs only while the browser is open and stops when you press Select or Cancel.
- Untested in MTA.

## 0.4.8 - Animation preview moved up
- The Animation preview panel is now a compact panel in the top corner of the right page, over the photograph, instead of covering the actor list. The animation name is shown under the picture.
- Untested in MTA.

## 0.4.7 - Animation preview in the side panel
- Removed the Preview buttons from the animation browser and the actor inspector. Clicking an animation in the browser now plays it on the actor's skin in a live "Animation preview" panel on the right page of the editor, in the same place as the Player preview. The chosen animation keeps playing there while the inspector is open, and the panel closes with the inspector or with Clear animation.
- While the panel is shown the world view behind the editor is frozen, as during the Player preview capture.
- Untested in MTA.

## 0.4.6 - Drag rows to reorder
- Mission lists can be reordered with the mouse: press an objective, actor, vehicle or pick-up row, drag it up or down and release. A yellow line and "Move to ID n" show where it will land. Several rows selected with Ctrl are moved together when you drag one of them.
- All references are renumbered (stage IDs, targets, parallel tasks, objects), the move can be undone with Ctrl+Z, and the moved rows stay selected.
- Untested in MTA. Objects are not draggable yet.

## 0.4.5 - Searchable animation browser
- Actor animations are now chosen in one window with a search box, a block list and an animation list instead of two long drop-down menus. The search matches block names and animation names. Double-click an animation or press Select; Preview plays it on the actor and returns to the browser.
- The inspector shows a single Animation button (current choice) and a Clear animation button. The original DYOM animations are still listed first.
- Untested in MTA. The object browser and the remaining drop-downs are not changed yet.

## 0.4.4 - Wanted level minimum and maximum stars
- Set wanted level now has Minimum stars (the level never drops below it, so police keep chasing until a Clear wanted level objective) and Maximum stars (crimes cannot raise the level above it). Both can change from one Set wanted level objective to the next. Clear wanted level and Turn off wanted level reset them.
- Lock for whole mission still works and acts as a minimum equal to the set level. The objective list shows the range, e.g. "Set wanted: 2★ (min 1, max 4)".
- Out-of-sight decay stops at the minimum and the HUD evade bar updates on each lost star. Heat from crimes is capped at the maximum so it cannot build up beyond it.
- Untested in MTA.

## 0.4.3 - Route ghost preview (merged from carrec-upgrades)
- Carrec routes: recording and playback now handle every supported type properly. Planes record and replay their landing gear. Helicopters and planes hold their position at the end of a non-looping route instead of dropping, until a player gets in.
- Route ghost: a translucent copy of each vehicle with a recorded or waypoint route replays it in the editor, so you can see how it will move. Toggle with the **Ghost preview** button on the Vehicles tab or `/dyomghost`.
- Actor route ghosts (editor only): translucent copies of actors walk their patrol routes, move steps and Sequence paths.
- Route driver: the NPC that drives a route now has an editable skin (`Route driver skin`) and can be hidden (`Hide route driver`), on vehicles and on Drive route objectives. The ghost shows the choice.
- The Ghost preview button (or `/dyomghost`) sits beside Clone vehicle on the Vehicles tab.
- Untested in MTA.

## 0.4.2 - Route preview fix
- Recorded vehicle routes (carrec) are now previewed straight from the mission rows instead of depending on which preview vehicles happen to be alive, so they show up after every refresh, load and placement.
- Actor, vehicle and objective waypoint routes and the recorded-route previews are registered before the preview actors and vehicles are built, and a failure in the Player preview can no longer stop the preview rebuild.
- Added the `/dyompreviews` command: it prints the editor state and route preview counts to chat and rebuilds the previews. Please send its output if routes still do not show.

## 0.4.1 - Mission editor workflow
- Added themed right-click menus and Left Ctrl+C/X/V for mission objectives, actors, vehicles, pick-ups and objects. Paste inserts after the hovered row, including into an empty list. Copy and cut report their result in chat.
- Added cloning, Left Ctrl multi-selection, Shift-click ranges, Ctrl+A, keyboard list navigation and batch spawn, hide and objective time-limit settings. Dependent IDs are updated when rows move; referenced rows cannot be removed until their dependencies are changed.
- Double-click a mission row to travel to it. Press E near a highlighted actor, vehicle, pick-up or object to edit it. Opening a saved mission with Edit moves the player to its starting point and interior.
- Choose an objective type to begin placing or configuring it immediately. Simplified the Objectives tab, added a colour-code guide and replaced the cutscene glow with stationary camera icons.
- Added skin, vehicle and object catalogues and animation previews. Actor skins and vehicles can be placed directly from their catalogues. Vehicle Workshop opens from the vehicle catalogue and can apply modifications directly to a new vehicle.
- Added a Player preview with configured skin, clothing and held equipment. Paper dossier places it below the photograph.
- Added Ctrl+Z and Ctrl+Y, object changes in mission history, live vehicle search, object counts in Stats, row counts, selection counts and automatic scrolling to pasted or cloned rows.
- Updated the Default MTA GUI, Neon and Paper dossier layouts, including tab descriptions, the mission title and description, compact context menus, capitalized marker colours and vehicle option labels.

## 0.4
- Release the changes developed on the editions branch.

## 0.3.21.5 - Driver AI: car stayed still until the player was near; crash safety
- Fix: a chasing driver only turned on the spot and started driving when the player was beside it. Two causes:
  the vehicle itself was not synced by the player's client (only the driver ped was), so the script's movement was
  ignored until the player came close; and the script measured its speed back from the car, so GTA's idle brakes
  kept it near zero. The player's client is now made the vehicle's syncer when a driver actor with Driver AI starts
  (or gets a drive Sequence task), and the chase keeps its own speed value and releases the handbrake.
- Safety: the chase skips a frame instead of passing NaN / infinite values to the physics (the only realistic way
  this code could destabilise MTA); every element is checked before each frame and the chase stops if the car,
  driver or target is gone.

## 0.3.21.4 - Driver AI: scripted movement that rotates while moving
- `attack player` and `follow player` vehicles are now moved by script every frame, like moving objects, instead of
  pressing the driving controls: the car always moves forward at a smoothly changing speed while its heading turns
  toward the player at 150 degrees per second, so it rotates while moving and never stops to turn.
- Speeds: attack 65 km/h (accelerates 45 km/h per second, brakes 90); follow matches the player's speed (15-80 km/h)
  and waits when next to a stopped player. Pitch and roll stay physical, so it still follows slopes.
- No wall avoidance or reverse: a blocked car pushes against the obstacle. Police AI is unchanged.

## 0.3.21.3 - Driver AI: simple, direct chase driving
- `attack player` and `follow player` drivers now use a deliberately simple "robotic" driver instead of the careful one:
  full-lock steering straight at the target (beyond ~18 degrees), no slowing for turns, no wall avoidance, a handbrake
  turn when the target is far off to the side, and a short reverse when wedged.
- `attack player`: flat out at the nearest player (aims slightly ahead of a moving car). `follow player`: matches the
  player's speed (never below 20 km/h while chasing), waits only when next to a stopped player.
- The steering is now updated every frame instead of five times a second, which fixes the sluggish turning.
- Police AI is unchanged.

## 0.3.21.2 - Attack-player drivers ignore the attack radius
- A driver on `attack player` (property or Sequence task) now always hunts the nearest player, with no distance limit.
  `follow player` keeps its range (attack radius, at least 100 m).

## 0.3.21.1 - Fix: follow-player driver turned badly
- `follow player` now has its own driving: proportional steering (no full-lock jerks, gentler at speed), slows to about
  20 km/h in sharp turns instead of stopping, and reverses with steering to swing the nose around when the target is
  behind or the car is wedged. It keeps matching the target's speed, only waits (handbrake) when next to a parked target.
- `attack player` is unchanged.

## 0.3.21.0 - Edition 19: driver actors follow / attack the player
- New actor property **Driver AI (when driving a vehicle)**: `off` (default), `follow player` or `attack player`.
  Put the actor in a vehicle (Put in a vehicle + seat 0) and it drives after the nearest player:
  - `attack player` uses the police pursuit driver: building-avoiding steering, a full-speed ram once lined up, and
    reverse-and-turn when stuck. Range = the actor's attack radius.
  - `follow player` escorts the player: keeps about 10 m behind, matches the player's speed, stops when close
    (range at least 100 m).
- New Sequence tasks **drive follow player** / **drive attack player** start (or change) this mid-mission; `clear`
  stops it. Works with an actor's own vehicle even when it also has a route (the chase wins until cleared).
- Pauses during cutscenes. The driver must be in the driver seat; passengers are unaffected.

## 0.3.20.2 - Fix: player stood still during a filmed player route
- The cutscene froze the player in place, so the walk animation played without moving. A cutscene that follows a
  Player route now leaves the player free to walk.

## 0.3.20.1 - Player route is filmed by a following cutscene
- A **Player route** directly before a **Cutscene** now starts together with the cutscene, so the walk / run / crouch is
  visible on camera (the cutscene length decides how far the player gets; the route stops when the cutscene ends).
- New option **Finish the route before a following cutscene** (off by default) restores the old behaviour: the player
  walks the whole route first, then the cutscene starts.

## 0.3.20.0 - Edition 18: player route and crouch routes
- **Actor crouch route**: actor patrol speed, Sequence speed and the action-queue Move step now offer `crouch`
  (besides walk / run / sprint). The actor crouch-walks the route and stands up at the end of a non-looping one.
- New objective **Player route** (Objectives → Player): the player is walked along waypoints automatically with
  `walk`, `run`, `sprint` or `crouch`. Place the points with **Place waypoints** (like Sequence routes); the route is
  drawn in the editor. Options: movement, lock player controls while walking (default on), timeout (0 = none).
  It completes when the player reaches the last point (all players in co-op), on timeout, or at once if the player is
  in a vehicle. The next objective always releases the controls. New file `client/player_route.lua`.

## 0.3.19.0 - Edition 17: cutscene camera shake
- Cutscene objective: **Camera shake strength** (0 = off, 10 = violent) and **Shake duration** (0 = whole cutscene;
  otherwise the shake stops with a short fade after that many seconds).
- Works with every camera mode, including the editor preview. Old cutscenes keep shake off.

## 0.3.18.2 - HUD stack position
- The info stack now starts below the wanted stars (38% of the screen height) and is aligned to the right edge of the
  GTA HUD instead of the screen edge, so it no longer overlaps money, health bar or stars.

## 0.3.18.1 - HUD info stack under the GTA HUD
- Mission info no longer overlaps the regular GTA HUD: objective counter (`Objective 2/5`), objective time limit,
  mission timer, **pick-up counter** (now its own `PICK-UPS 3/7` block, no longer in the objective text), parallel task
  status, mission items, teammate rescue timers, **police evade / wanted lock** and the Spook-o-meter are all listed
  right aligned under the wanted stars, one below the other.
- The mission timer moved from top centre to this stack.
- Internals: `dyomHudProviders` lets any client file add lines to the stack.

## 0.3.18.0 - Edition 16: collect with a counter
- **Collect pick-ups** objective gets **Show counter on screen** (default on): the objective text shows e.g. `(3/7)`
  and updates as pick-ups are collected (per player when pick-ups are personal in co-op).
- New **Pick-ups needed**: 0 = all listed pick-ups, otherwise the objective completes after that many of the listed ones
  (e.g. list 10 pick-ups, collect any 7).
- Existing missions behave as before (needed 0, counter shown).

## 0.3.17.0 - Edition 15: actor headshot property
- New actor property **Headshot**: `normal` (default, unchanged), `instant` (any firearm headshot kills at once, 
  weapons 22-34) or `immune` (firearm headshots do no damage).
- Works for the host and for co-op guests (server validates guest hits). Melee, explosions and vehicle hits are not affected.
- Old missions keep `normal`. New file `client/actor_flags.lua`.

## 0.3.16.0 - Edition 14: special named actors
- New actor property **Special character** (Actor inspector): Truth, Maccer, Tenpenny, Pulaski, Hernandez, Dwayne,
  Big Smoke, Sweet, Ryder, Rose, Paul, Cesar, OG Loc, Wu Zi Mu, Mike Toreno, Jizzy B, Madd Dogg, Catalina, Claude,
  Emmet, Andre, Kendl, Jethro, Zero, T-Bone Mendez, Johnny Sindacco.
- Choosing one sets the actor's skin, fills in the actor name (unless you typed your own) and turns on the name caption
  (the name + health bar above the actor), which you can still untick afterwards.
- While a special character is selected the skin follows it; set it back to None to use a free Skin ID.
- Old missions are unaffected (the property defaults to None).

## 0.3.15.1 - Edition 13 (reworked): effects are map objects, not objectives
- Replaces the 0.3.15.0 Effect objective, which is removed.
- Effects are now special **map objects** (like security cameras), so they use no objective slots and count toward the
  80 placed-object limit. Objects tab → **Place effect** (free-camera Map Editor: aim and LMB/Enter to place).
  Spawn ID / Hide ID decide when the effect runs: it starts when its Spawn objective begins and stops at its Hide objective.
- **Edit selected** on an effect: type (`explosion` = real damaging explosion, `burning_fire` = real fire that hurts,
  or visual effects: fire, flame, fire_med, fire_large, explosion_small / medium / large, explosion_fuel_car, smoke30lit,
  smoke30m, smoke50lit, smoke_flare, riot_smoke, teargas, vent, water_hydrant, water_splash_big, shootlight, heli_dust,
  extinguisher, blood_heli, insects), explosion type (grenade, molotov, rocket, car, small, tiny), fire size and
  **repeat every (seconds)**: 0 plays once; a value plays it again at that interval for as long as the object is active.
- Placed list shows effects as `[FX]`. In the editor an effect is shown as a small arrow marker.
- Explosions are created by the server; fires and visual effects on each player's client (MTA has no server-side
  version) and are cleared when the object is hidden or the mission ends. Retry points restore them with the objects.
- `client/effects.lua` now handles `dyom:effectSet` / `dyom:effectClear`; the object format gets an optional effect field.

## 0.3.14.2 - Edition 12c: live route preview while placing points
- Object route points are now drawn (line + numbers) as soon as you click them, not only after finishing with RMB.

## 0.3.14.1 - Fix: server error `getPedAnimation` (nil value)
- Phone call: `getPedAnimation` is client-only. The server now tracks movement instead (animation brought back after the
  player stops walking), so the error spam is gone.

## 0.3.14.0 - Edition 12: moving objects with route points
- Placed objects can now travel along a route. Objects tab → select a placed object → **Edit selected** → the
  **Route** fields, then **Place route points** (free-camera waypoint tool: LMB add, Backspace remove last, RMB finish).
  Up to 14 points.
- Route settings: **speed** (m/s), **mode** (once / loop / ping-pong), **face the direction of travel** (turns in place
  at each corner, then moves) with a **facing offset** for models whose front is not +Y, **spin** (deg/s around Z;
  with no route points the object just rotates in place), **pause** at each point and a **height offset**
  (set automatically from the first route point so the object keeps its own height).
- Movement is server-driven (`moveObject`, linear, constant speed) so everybody in co-op sees the same thing.
- The editor draws the route as a cyan line with point numbers (yellow closing line for loops).
- Retry points remember which leg the object was on.
- Saved in the existing map-object data as an optional extra field; old missions and other objects are unaffected.

## 0.3.13.1 - Edition 11b: phone call tweaks
- The player can now **move during a call by default** (Lock player during call is off by default). MTA cannot blend the
  phone animation onto the upper body while walking, so the phone is shown whenever the player stands still and is
  brought back as soon as they stop; while walking the game plays the normal walk animation.
- **Consecutive Phone call objectives** keep the phone up: the take-out animation plays only for the first call and the
  put-away animation only after the last one.

## 0.3.13.0 - Edition 11: phone call objective
- New objective **Phone call** (Optional: Player). The player takes out a phone (ped/phone_in), talks (phone_talk) for
  the chosen **Duration**, then puts it away (phone_out). The objective advances when the phone is put away.
- **Objective text** is the line shown as a subtitle during the call; **Caller name** (optional) is shown in front of it in
  yellow. Colour codes (~r~ etc.) work in the text.
- **Lock player during call** (default on): the player cannot move while the animation plays. Switch it off to let
  the player walk away, which cancels the animation.
- In a vehicle the animation is skipped; the subtitle is shown for the duration and the objective then advances.
- No phone model and no ring sound yet (needs the Audio point; MTA has no built-in way to attach a model to a hand bone).

## 0.3.12.0 - Edition 10: whole-mission timer
- **Settings tab → Mission timer** (saved with the mission): Off / Countdown (fail at 0) / Stopwatch (counts up from 0),
  plus **Countdown seconds** (used by the countdown, default 600).
- On screen: a clock at the top centre ("TIME LEFT" turns red under 30 s, or "TIME" counting up).
- Countdown reaching zero fails the mission like any other failure (retry from the last retry point is offered).
  Retry points remember the clock: resuming from one restores the time as it was when the point was set.
- Stopwatch: the final time is shown on the MISSION PASSED banner.
- New objective **Mission timer** (Optional: Events): Add time / Remove time / Turn off. It only affects a countdown
  mission and does nothing in stopwatch or untimed missions. Turning the countdown off is permanent for that run.
- Per-objective time limits still work as before, alongside the mission timer.

## 0.3.11.1 - Edition 9: skin option on Teleport player
- The **Teleport player** objective (Original: Player) has a new field **Player skin ID** (-1 = unchanged, default).
  Any other value changes the player's skin when they are teleported. The original skin is restored when the mission ends.
- Existing missions are unaffected (old teleports count as -1).

## 0.3.11.0 - Edition 8: objective text colours like original DYOM
- Mission text (objective text, waiting text, subtitles, cutscene text) understands the GTA/DYOM colour codes:
  `~r~` red, `~g~` green, `~b~` blue, `~y~` yellow, `~p~` purple, `~w~` white, `~l~` black,
  `~s~` back to normal, `~h~` lighten the current colour, `~n~` new line.
  Example: `Kill ~r~Ballas~s~ and take the ~y~cash`.
- The black outline stays black; codes never show up as text. Raw `#RRGGBB` codes in mission text are ignored.
- Editor: the objective Text field shows a hint with the codes.
- New file `client/textcolors.lua`.

## 0.3.10.0 - Edition 7b: spinning model preview
- Objects tab: the selected catalogue model, or the model ID you type, is shown as a spinning 3D preview on the left
  side of the screen (one full turn about every 6 seconds), sized to fit, with its model ID underneath.
- It appears only while the Objects tab is open and disappears when you leave the tab, place an object or close the editor.

## 0.3.9.9 - Edition 7: original DYOM objects separate from all other objects
- Objects tab: the category list starts with **Original DYOM** (selected by default), which lists the 387 objects of
  the original DYOM 8.1 in DYOM order (`number. name`). The old "All" category is now **All other objects**
  (the curated MTA list); any other model can still be placed by typing its model ID.
- Original objects are found by their model name when the list is opened; any that cannot be matched are hidden and
  a chat line says how many.
- Placing an original object names it after the model (for example `trafficcone`) in the placed list.
- Original DYOM effect objects (fire, explosion, particles) are not in this list; they belong to the later
  effects edition.

## 0.3.9.8 - Edition 6: original DYOM animations category
- The animation block list now starts with **\* Original DYOM animations**, a separate group of the 130 animations
  from the original DYOM 8.1 (numbered 1-130 as in DYOM, shown as `number. block / clip`).
- Choosing one fills in the real GTA block and clip, so it works for actors, action sequences and player animations
  alike; the full catalogue below is unchanged.
- Animation list taken from the DYOM 8.1 source. One entry (SNM / SPANKINGP) is not in the freeroam catalogue and
  is passed to the game as is.

## 0.3.9.7 - Edition 5: ORIGINAL and OPTIONAL objective categories
- The objective category list is split into **Original** (what the original DYOM has) and **Optional** (new in MTA DYOM).
- Original: Events (checkpoint, collect pick-ups, countdown, cutscene, timeout, wait, time/weather), Player (teleport,
  remove weapons, animation), Actors (kill), Vehicles (enter, destroy, deliver, place in vehicle), Traffic and Wanted.
- Optional: Events (parallel, retry point, mission items), Player (dialogue), Actors (follow, approach, board, dialogue,
  sequence, animation), Vehicles (damage, photograph, follow, modify, drive route) and Objects.
- The category list is wider (and the type list narrower) so the longer names fit; the objectives table still shows the
  short category name.
- Traffic, Wanted and Objects keep their own entries at the end of the list, now labelled Original / Optional.

## 0.3.9.6 - Edition 4 (reworked): security cameras as special objects
- Replaces the 0.3.9.5 camera objectives, which are removed.
- Security cameras are now special map objects, not objectives, so they use no objective slots. They count toward
  the 80 placed-object limit.
- Objects tab: **Place security camera** uses the free-camera Map Editor (aim + LMB/Enter to place, mouse wheel
  rotates the facing). Spawn ID / Hide ID set when the camera is active, like any placed object.
- **Edit selected** on a camera opens its own properties: vision range, cone width, tilt down, sweep angle and
  seconds per sweep (0 = fixed), time in view before spotted, and when spotted `fail` (mission fails) or `alarm`.
- `alarm`: enemies within the alarm radius stop idling, get a wider sight radius for the alarm duration and, in cone
  mode, stay alerted. The camera pauses for that time, then can trigger again.
- The cone is drawn in the world (yellow, turning red while the player is being spotted, grey while paused) and in
  the editor, including the sweep. Walls and objects block detection (line of sight is checked on the client).
- Retry points restore cameras through the object stage state. Saved missions without cameras are unchanged.
- New `cameras.lua`, `server_cameras.lua`, `client/cameras.lua`; the object format gets an optional camera field.

## 0.3.9.4 - Fix: server error `isLineOfSightClear` (nil value)
- `isLineOfSightClear` only exists on the client, so the cone check on the server errored every 150 ms.
- Cone-mode enemies are now noticed by the client that syncs them, which tells the server (`dyom:actorNoticed`);
  the server then stops the actor's animation or action sequence. Radius-mode enemies are unchanged.

## 0.3.9.3 - Edition 3b: alert window for cone actors
- After noticing the player, a cone-mode enemy attacks in every direction within its radius while it has a clear view.
- When a wall or object breaks the view, the enemy stays alerted for **Alert time after losing sight** (1-120 s,
  default 10). If it sees the player again inside that window it attacks at once, from any angle.
- When the window runs out the enemy must see the player through its cone again.
- Each time it sees the player inside its radius the timer restarts.

## 0.3.9.2 - Edition 3: cone of vision
- New actor option **Sight mode (enemies)**: `radius` (default, unchanged) or `cone`.
- `cone` mode: an enemy only notices a player (or co-op partner) inside the cone in front of it, within the
  attack radius, with a clear line of sight. Width is set by **Cone of vision width** (10-360 degrees, default 90).
- Once an enemy has noticed the player it is alerted for the rest of the run (see 0.3.9.3).
- Idle animations and action sequences stop at the moment of noticing (as in Edition 2).
- The editor draws the cone instead of the circle for actors in cone mode, following the actor's rotation.
- Rival-group fights and vehicle gunners still use radius sight.

## 0.3.9.1 - Edition 2: enemies stop animations when they notice the player
- Enemy actors (enemy groups) that are idling in an animation or running an action sequence now drop it the moment
  the player or a co-op partner enters their attack (sight) radius, then act normally.
- Applies once per actor per mission run; objective animations (Animation objective) are not interrupted.

## 0.3.9.0 - Edition 1: lower actor base parameters
- New actor defaults: attack (sight) radius 5 m (was 45), follow radius 5 m (was 20), accuracy 30% (was 50),
  weapon skill 300 (was 500), guard hold radius 6 m (was 10).
- Existing missions keep the values saved in them; only actors without a saved value use the new defaults.

## 0.3.8.4
- Editor: place consecutive checkpoints with left click while the editor stays hidden.
  Right click or F7 finishes placement and returns to the editor.

## 0.3.8.3
- Editor: after placing a checkpoint, the main editor reopens with the new objective
  selected. Click **Edit** to open its properties.

## 0.3.8.2
- Editor: the editor stays closed after placing a checkpoint. Press F7 to reopen it
  with the new checkpoint selected.

## 0.3.8.1
- Editor: placing a checkpoint in the world no longer opens the objective edit window by itself.
  The editor reopens with the new objective selected; use **Edit** to open it.

## 0.3.8.0 - Firing rhythm, rarer cover, rushes, police tuning
- Firing now follows a natural rhythm instead of a random roll every 200 ms:
  - automatic weapons (MP5, AK, M4 and similar) hold fire for roughly 0.5-1.3 s after a short aim-up delay;
  - other firearms fire evenly spaced shots, with spacing depending on the weapon;
  - accurate shooters pause for less time between bursts.
- Cover is used less often. An actor wants cover only now and then (about 30% per 9 s roll, 45% for
  GUARD / ALLY_HOLD) or after two hits within 5 s. Tunable through `coverChance` in `actors.lua`.
- Enemies can very rarely charge the target for 3.5-5.5 s when it is within 16 m (more likely when the
  target is hiding behind cover; 30 s cooldown). Guards and hold actors stay limited by their post radius.
- Police: never take cover, pause longer between bursts, and swing the nightstick about every 1.7 s
  (`interval` option of `C.melee` in `wanted_ai.lua`).

## 0.3.7.3 - Calmer cover
- Cover is a commitment: re-checked every 4-5 s and dropped only after it failed twice in a row.
- Hits trigger a new cover search only after three hits within 5 s.
- Peeking out of full cover lasts longer (about 4 s exposed per 6 s cycle).

## 0.3.7.2 - Editor objects as cover
- Solid DYOM editor objects within 14 m count as cover: the actor stands on the far side of the object
  as seen from its target.
- Ignored: objects without collision, destroyed, hidden, explosive, or lower than 0.8 m.
- Editor objects are tried before the general search; it falls back to walls and vehicles.

## 0.3.7.1 - Full cover
- Full cover (walls, corners, vehicles) is supported: the actor hides, then steps to a side "peek" spot
  to fire.
- Wider cover search: rings at 2, 3.5, 5.5 and 8 m in 16 directions (was 3 rings in 8 directions).

## 0.3.7.0 - Shared combat module
- New `client/combat_tactics.lua` (`DyomCombat`), shared by mission actors and police:
  - `melee`, `gunfight` (cover seeking with crouch / peek, burst fire) and `moveTo` (hops over small
    obstacles when stuck).
- Melee fix: attackers keep pushing forward while swinging and the fire button is pulsed, so they strike
  when standing close, not only while moving. Applies to actors, Legacy actors and police. Actors with an
  empty gun switch to fists.
- Cover for hold actors (GUARD, ALLY_HOLD), ASSAULT / ALLY_FOLLOW and Legacy gunmen (within 8 m of
  their post). Reserved cover spots stop actors from piling into one place.
- Police: armed foot officers fire in bursts; officers stop the car before exiting and press exit only
  once; no police AI during cutscenes.
- Co-op: the syncing client drives the fight. Fist swings are mirrored to partners, and police units are
  now mirrored as well (`dyom:pedMovement` in `server.lua` accepts gait + swing flag for mission actors
  and police). Gunfire is never mirrored.

## 0.3.6.0 - Traffic and pedestrian AI (baseline of this branch)
- Cars follow real GTA lanes from the path map (`client/paths/san_andreas`) with speed planning for
  bends, junctions and red lights.
- Pedestrians walk the sidewalk graph and only cross roads at marked crossings.
- Obsolete `client/vehiclenodes.lua` removed.

