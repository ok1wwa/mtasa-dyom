# Changelog

All notable changes to the DYOM-style mission creator for MTA:SA.
Versions match `meta.xml`. Changes below are untested in MTA unless stated otherwise.

## 0.4.0.0 - Legacy DYOM player (experimental)
- New `/dyomlegacy` command: a separate play-only player for original DYOM 8.1 `.dat` missions. Put `.dat` files in the resource's `legacy` folder (and list them as `<file>` in meta.xml). Solo play and co-op (invite, `/dyomjoin`, `/dyomstart`) work through the normal mission runtime. No editing.
- `.dat` files are parsed natively on the server (`server_legacy.lua`), no converter needed.
- Spawn/hide follow the DYOM 8.1 script (0-based current objective). If actors appear one objective late/early, change `SPAWN_SHIFT` / `HIDE_SHIFT` at the top of `server_legacy.lua`.
- Legacy vehicle routes are "robotic": the vehicle is moved along the path by its syncer (`client/legacy_robot.lua`), no wheels or driver AI. Speed styles 72/108/144 km/h, loops, aircraft in 3D. Drivers stay seated; "leave car" actors step out at the route end.
- DYOM wanted-level objectives use the mod's existing wanted objectives (set / clear / disable); the header's wanted limits become a first objective.
- Player walk/run/sprint routes (a legacy-only objective, not in the editor), crouch/hide/aim poses.
- Drivers set to attack or follow the player: the car moves toward the player by itself, steering around buildings.
- Friendly/neutral actors set to enter a car run to it and get in (the driver's route then starts); enemies start seated.
- Not supported yet: timers, money, phone calls, ped/car behaviour objective.
- Untested in MTA.

## 0.3.9.0 - Legacy DYOM routes
- Routes can be much longer: waypoint text limit raised from 450 to 1800 characters (DYOM's 64-point routes fit).
  Applies to actor patrol paths, vehicle routes, actor "move" steps and the "actor task" objective.
- Vehicle route speed limit raised from 75 to 150 km/h (DYOM drivers use 72 / 108 / 144 km/h).
- Actor "move" steps have a new **Loop route** option (any group, not only enemy PATROL actors).
- Vehicle routes now accept BMX bikes, helicopters and planes. Aircraft fly the points in 3D (the point's Z is the
  altitude), count a point as reached within 6 m horizontally, and hold their position at the end of the route
  until a player gets in. Flight is simple speed/heading control, not real pilot AI.
- The mission blueprint converter (`DYOM_Mission_Blueprint_Creator.html`, supplied separately) now converts legacy
  routes: walking/running/sprinting actors, driven vehicles (style -> speed, loop flag), the nearest-car rule for
  "sit in car" actors, and special actor models (1000+) that previously made MTA reject the mission.
- Vehicle routes: the mission player is now set as the vehicle's syncer, so the client that steers the route is
  guaranteed to be the one the server expects.
- Placed object limit raised from 80 to 100 (DYOM maps up to 100 objects).
- Untested in MTA.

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
