# DYOM 8.1 → MTA DYOM: legacy player feature map

How `/dyomlegacy` plays original DYOM 8.1 `.dat` missions. Every DYOM feature is listed with the MTA DYOM feature it
uses. Sources: the DYOM 8.1 script (`scr.txt`, OfficialDyom/DYOM_8.1_Source-Code) and `server/server_legacy.lua`.

Status: **Done** = mapped to an existing MTA DYOM feature · **Approx.** = mapped, behaves a little differently ·
**Missing** = not supported (logged in the server log when a mission uses it).

## Mission header

| DYOM 8.1 | MTA DYOM | Status |
|---|---|---|
| Name, author, intro texts 1-3 | Mission name, author, description | Done |
| Time of day, weather | Mission hour, weather | Done |
| Time limit (ms) | Mission timer: countdown | Done |
| Property bit 2 "timed mission" | Mission timer: stopwatch | Done |
| Property bit 1 "riot" | Riot mode for the mission | Done |
| Min / max wanted level | Applied when the mission starts (max 0 = no police); no extra objective, so DYOM and MTA objective numbers match | Done |
| Audio file name | — (MTA DYOM uses web links) | Missing |

## Player

| DYOM 8.1 | MTA DYOM | Status |
|---|---|---|
| Start position, angle, interior | Objective 0 (start point) | Done |
| Skin, special actors 1000-1032 | Skin; every story character has an MTA skin (Big Bear 310 / 5, Suzie 42, Smoke in vest 311, Ryder 2 / 3 300 / 301, Janitor 309) | Done |
| Model 289 "random actor" | A random ped or story character, picked like DYOM does | Done |
| Weapon + ammo (weapon IDs = MTA IDs) | Player weapon | Done |
| Weapon 47 = jetpack | Player starts with a jetpack | Done |
| Weapon 48 = unarmed | Weapon 0 | Done |
| Health | Player health (1-200) | Done |

## Actors

| DYOM 8.1 | MTA DYOM | Status |
|---|---|---|
| Gang 24 enemy / 26 second enemy / 25 friend / 4 neutral | Groups enemy1 / enemy2 / friend / neutral | Done |
| Weapon, ammo, accuracy, health | Same fields (weapon 47 / 48 → unarmed); enemies and kill targets keep 60% of their original accuracy, other actors keep 80%. Health above 100 counts a quarter (max 150) and actors deal 25% damage to players, adjustable in server/server_legacy.lua | Approx. |
| Spawn with / hide with (0-based objective; hide values past the last objective, e.g. 999, mean never) | Spawn / hide stages | Done |
| Must live | Must survive | Done |
| Prop bit 1 hold | GUARD (enemy) / ALLY_HOLD (friend) | Done |
| Prop bit 2 aware | Larger attack radius (60 m) | Approx. |
| Prop bit 3 follow | ALLY_FOLLOW | Done |
| Prop bit 4 headshot | Immunity to instant headshot kills | Done |
| Prop bit 6 health bar | Show name and health | Done |
| Animation ≥ 0 | Actor animation (DYOM animation table) | Done |
| Routes and animations come first | "Keep route / animation until a player is close or shoots": the actor only breaks off when a player is within 9 m or shoots at it | Done |
| -2 walk / -3 run / -9 sprint route | Enemies: PATROL route; others: "move" action (loops when the route loops) | Done |
| -10 crouched walk route | Crouched route (patrol / move speed "crouch") | Done |
| -4 enter car / -6 sit in car | Nearest eligible car within 999 m in the same interior. Actors approach the door for -4 and start seated for -6 | Done |
| -4/-6 driver route (distance -500 to -3500 → 72 / 108 / 144 km/h) | Road vehicles and boats follow the DYOM points. Aircraft use a Carrec recording when supported | Done |
| Driver distance -4 / -5: attack / follow the player | Driver AI or a scripted chase targeting the host | Done |
| -5 leave car | Driver or passenger steps out when the route ends | Done |
| -7 dies | Lying "dead" animation | Approx. |
| -8 jump | One jump forward when the actor appears ("Jump" action step) | Done |
| -11 hide | Starts at a random point of its route, facing where it was placed | Done |
| -12 aim forward | Aim animation | Done |

## Cars

| DYOM 8.1 | MTA DYOM | Status |
|---|---|---|
| Model, position, interior, colours | Vehicle; DYOM colour numbers → San Andreas colour table → RGB | Done |
| Health (1000 = undamaged) | Starting integrity 20/50/100/200 % | Done |
| Prop bits 1 bulletproof, 2 explosion proof, 3 tyre proof, 4 damage proof | Bulletproof, explosions, tyres, invulnerable | Done |
| Prop bit 5 locked | Locked | Done |
| Prop bit 10 health bar | Show vehicle health | Done |
| Must live | Protected through the last objective it exists | Done |
| Spawn / hide | Stages | Done |

## Pick-ups

| DYOM 8.1 | MTA DYOM | Status |
|---|---|---|
| Weapon pick-up (stores the weapon **model**, e.g. 356) + ammo | Weapon pick-up (model → weapon ID, e.g. 356 → 31); picking it up gives the weapon | Done |
| Health / armour / bribe | Health / armour / police bribe (-1 star) | Done |
| Jetpack (model 370) | Jetpack pick-up | Done |
| "Other pick-up" (money bag, cone, clothes, gloop, briefcase, book, keycard, info, camera, money) | Object pick-up with the same model | Done |
| Behaviour 3 once / 15 respawn / 2 respawn fast | Respawn 0 / 30 / 10 s | Done |
| Script models -1 to -15 | Resolved to real model IDs | Done |

## Objects

| DYOM 8.1 | MTA DYOM | Status |
|---|---|---|
| Objects (DYOM object table, -17 and lower) | Placed objects (`legacy/legacy_data.lua` names → MTA models) | Done |
| Script objects -1 to -15 (money, briefcase, health...) | Placed objects with the real model | Done |
| -16 fire, -15 explosion | Effect objects (burning fire that keeps burning, explosion when it appears) | Done |
| -388 to -454 particle effects | Effect objects with the same game effect (the editor's effect list now has all of them) | Done |
| -455 and lower: explosion types | Effect object, explosion of that type | Done |
| Moving objects: proximity gates / doors / lifts (interior value 1xxxxxx) | Open while any player is within the trigger distance, close again when everyone left (server-moved, all players see it) | Done |
| Moving objects: permanent routes 0.1 / 1 / 5 m/s (interior value 2-4xxxxxx) | Object route (once / loop) with the rotation of every point | Done |

## Objectives (types 1-22)

| # | DYOM 8.1 | MTA DYOM | Status |
|---|---|---|---|
| 1 | Car (enter) / prop bit 8 must destroy | Host enters the target vehicle in any confirmed seat, or destroys it when bit 8 is set | Done |
| 2 | Marker | Checks the active mission car when assigned. Model 5 hides the marker and colour −1 hides the radar blip | Done |
| 3 | Pick-up | Weapon, health, armour, jetpack or bribe for each collecting player | Done |
| 3 | Pick-up, prop bit 1 "pick all", bit 2 counter | Collect pick-ups: this one + all with the same model, optional counter | Done |
| 4 | Checkpoint (in a vehicle) | Checkpoint in the assigned car, including a passenger riding with an NPC driver. Without an assigned car a participant must drive | Done |
| 5 | Actor (kill), prop bit 5 all enemies | Kill (target actor or every enemy); target gets the actor props and route | Done |
| 6 | Cutscene static | Cutscene static | Done |
| 6 | Cutscene linear / smooth | Cutscene linear from the previous cutscene's camera (static when none) | Done |
| 6 | Cutscene follow actor / actor POV / actor 3rd person | Same modes, actor from the animation field | Done |
| 6 | Cutscene follow player / player POV / player 3rd person | Same modes | Done |
| 6 | Bit 9 shake / 10 no fade / 11 no widescreen | Shake / (no fade: the black fade between cutscenes is not used) / cinematic bars off | Done |
| 6 | Player animation before a cutscene | Keeps playing through the cutscenes that follow until the cutscenes end or another player animation starts | Done |
| 6 | Bit 8 slow motion | Slow motion during the cutscene | Done |
| 7 | Teleport | Move on foot and apply the requested health and health cap | Done |
| 8 | Countdown | Countdown | Done |
| 9 | Telecar | Create an objective vehicle and seat the host using the ammo field. Bit 9 enables drive-by and blocks manual exit | Done |
| 10 | Timeout | Timeout | Done |
| 11 | Weather | Change environment (weather) | Done |
| 12 | Time | Change environment (hour) | Done |
| 13 | Peds / cars: normal / no cars / no peds / none | Set traffic (densities) | Approx. |
| 13 | Riot | Riot mode with traffic and pedestrians | Done |
| 14 | Wanted level (current / min / max) | Set / clear / disable wanted level | Done |
| 15 | Time limit: set / add / stop | Mission timer: set / add / off | Done |
| 16 | Timer on | Mission timer: stopwatch | Done |
| 17 | Remove weapons | Strip weapons | Done |
| 18 | Phone call | Phone call (speaker name stays in the text) | Done |
| 19 | Object: touch / destroy / photograph / shoot | Use / destroy / photograph / shoot object | Done |
| 20 | Add money | Give money (added to the payout) | Done |
| 21 | Subtract money | Take money (taken from the payout) | Done |
| 22 | Player animation | Player animation | Done |
| 22 | -2 / -3 / -9 / -10 walk, run, sprint, crouched walk route | Walk route (legacy-only objective); in co-op the other players are hidden and carried with the host | Done |
| 22 | -4 enter car / -6 sit in car / -5 leave car | Approach the door, sit immediately or leave. Uses the distance field and starts with the following shot when present | Approx. |
| 22 | -11 hide | Teleport to a random route point | Done |
| 22 | -12 aim | Aim animation | Done |

## Vehicles and seats

**Telecar (9)** creates a new mission car even if an identical car was placed at the same spot. Seat 0 is the driver. Positive seats are passengers. A driver assigned to the first objective spawns with the car. A passenger can complete **Car (1)** after MTA confirms entry. Editor missions still require a driver for **Enter vehicle**.

**Enter car and Sit in car (22)** use an existing car. The search starts at the character and excludes destroyed cars, other interiors, other dimensions and distances of 999 m or more. Placed cars are compared at their authored coordinates. The active objective car is compared at its current position. A later actor can therefore board a car that has moved. The stored mission remains unchanged when two hosts play it at once.

For **-4**, the host pauses for one second, then has up to ten seconds to approach the door. MTA places the player in the car at the door, on timeout or at the end of a shorter shot. **-6** seats the host immediately. **-5** makes only the host leave. An incapacitated host must be revived first. The server honours NPC reservations and can substitute a free passenger seat in the same car. It retries a failed placement for up to 2.5 seconds and reports a failure if it cannot confirm the seat. A missing car fails the action immediately.

Hidden actors never reserve seats. If the server temporarily cannot seat an NPC, it retries every 250 ms for up to one second. A driver starts their own route or chase once boarding finishes. The next driver can follow different instructions in the same vehicle. A passenger with **Leave car** may switch to a spare passenger seat and never takes the wheel.

Markers after **Car** or **Telecar** require the host to be in that specific car until the mission changes or clears the assignment. Leaving prompts the host to return. Losing the required car during a marker fails the mission. Guests can ride with the host or reach the checkpoint separately. A scripted exit or vehicle change releases the drive-by lock.

## Entrances

The single-player entrances are built into DYOM (modules/enex_data.lua, taken from MTA's "interiors" resource, which is no longer needed) and are put into each mission's dimension.

## Co-op

Ordinary player animations play on everyone. Scripted vehicle actions affect the host. A chasing driver follows the host.
Walk routes carry guests along hidden, followers are shared out, and the Random button starts the mission for the whole lobby.

## Limits

Legacy missions may hold up to 200 actors, 100 cars, 50 pick-ups and 100 objectives (DYOM's kill / car objectives add
their own actor or car). Editor missions keep 100 / 50 / 20 / 100.

## Random mission (Rainbomizer's DYOM Randomizer)

Rainbomizer adds "Random Mission" to the DYOM menu: it opens the mission list on dyom.gtagames.nl, reads the page count,
opens a random page, picks a random `show/<id>` mission, follows its "download for slot 1" link and saves the file as
DYOM9.dat. The legacy player downloads a random mission ID directly from `download/<id>?slot=1` (the same file as the "download for slot 1" link) on the server (`server/server_legacy_random.lua`): "Random (online)" in /dyomlegacy
or `/dyomrandom`. The download is saved as `legacy/random_<id>.dat` (the last 20 are kept) and played like any other
.dat. When the server has no internet access, the player's game downloads the mission instead (MTA asks once to allow dyom.gtagames.nl) and sends it to the server. If the site cannot be reached or ten IDs fail (deleted or not convertible), a random local .dat is played instead.

## Not part of the legacy player

Storyline triggers, the DYOM editor itself, and saving: legacy missions are play-only.
