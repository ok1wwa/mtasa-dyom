# MTA:SA DYOM

**MTA:SA DYOM** is an in-game mission editor for Multi Theft Auto: San Andreas. You can create your own missions with custom objectives, dialogue, and cutscenes, and play them solo or with up to three friends. No scripting is required.

This mod has been made as a tribute to **[PatrickW](https://dyomworld.fandom.com/wiki/PatrickW) and [Dutchy3010](https://www.youtube.com/user/Dutchy3010)**, the creators of the original **Design Your Own Mission (DYOM)** for GTA: San Andreas.

## What Makes MTA:SA DYOM Different

- **DYOM Legacy** – Play original DYOM `.dat` missions solo or with a friend, or let the server pick a random mission online.
- **Snow Mode** – Switch the map to winter in DYOM Legacy, or choose a season for your mission in the editor. Your whole co-op team shares the same setting.
- **Vehicle routes and actor actions** – Drive a route yourself or draw it with the free camera. Preview it with a ghost car, then have the driver get out at the last stop and continue on foot.
- **Cutscenes** – Move the camera through a series of points, adjust the zoom along the way and preview the shot in the editor.
- **Free-camera replays** – Watch a chase again from any angle. Move the camera above an intersection to see exactly where things went wrong.
- **Custom mission files** – Give two cars different looks even if they share the same GTA model. Pack skins, vehicles, images, music, voice lines and translated subtitles into one ZIP. Players automatically download the files they need.

## Core Features

### Multiplayer

- **Co-op lobby** – Join the same server, pick a saved mission and invite up to three friends. You can start once someone accepts. If the host leaves, the session ends for everyone.
- **Player skins** – Choose guest skins individually or randomize all guests in Co-op and DYOM Legacy. The host keeps the mission character.
- **Vehicle assignments** – Put everyone in one car or assign up to four separate vehicles in a single objective.
- **Shared checkpoints** – Everyone needs to reach a regular checkpoint. Passengers count too, and the game shows who's still on the way.
- **Parallel objectives** – Split up so one player heads to the docks while another drives to the airport. The mission continues once both tasks are done. Solo players can tackle them in either order.
- **Personal pickups** – Each player gets their own copy of an item. For collection objectives, everyone has to collect theirs.
- **Rejoining a mission** – Guests have ten minutes to sign back in on the same device with the same account and select **Rejoin**. The rest of the team can keep playing.

### Editing and Testing

- **Classic editor** – Switch to the keyboard controls and menus familiar to players of the original DYOM.
- **Editor tools** – Fly around the map, teleport to a street and save up to eight locations for quick trips back.
- **Mission testing** – Start a test at any objective and show its trigger area to check where players need to stand.
- **Automatic backups** – The editor checks for changes every 30 seconds and keeps your five latest drafts across all missions on your computer.
- **Mission library** – Search by title or author. To try a different ending to someone else's mission, save a copy under a new name.

### Characters and Vehicles

- **Combat AI** – Set a fighting style independently of the actor's job. Choose Enhanced or Classic combat for the whole mission and limit how many attackers can surround each target. See the [combat guide](GUIDE.md#combat-ai).

- **Character customization** – Choose CJ's clothes, build and walk style. Give each actor who uses CJ's model a different outfit.
- **Animated characters** – Search for an animation and preview it on your character before you pick one.
- **Changing sides** – Choose the moment a rival joins your crew by tying the switch to a mission objective.
- **Vehicle workshop** – Change the paint job, rims and license plate. Available upgrades depend on the model.
- **Vehicle attachments** – Position cargo on a flatbed and attach it to the truck so it stays in place on the road.
- **Vehicle trunks** – Fill up to six slots with supplies such as health packs and armor, then set the refill time.

### Locations and Scenery

- **Interior browser** – Jump into a shop, apartment or casino to place characters and objectives, then return to the spot you left outside.
- **Time and weather** – Start a race on a sunny afternoon and bring in the rain as the drivers reach the hills.
- **Moving objects** – Make a gate slide open or a platform travel between rooftops. Set its speed and stopping points.
- **Breakable objects** – Mark crates as breakable and make clearing a path through them part of the mission.
- **3D sound** – Place a radio on the beach and hear the music fade as you walk away.

### Objectives and Gameplay

- **Phone calls and pager messages** – Have a contact call the player on the way to a job, then send a new meeting spot by pager.
- **Passwords** – Leave a clue in the dialogue and hide the on-screen hints so players have to work out which word to type.
- **Photo assignments** – Describe a car and ask players to find it and take a picture with the in-game camera.
- **Item drops and respawns** – Have a character drop a keycard or set how long it takes a health pack to reappear.
- **Mission timers** – Give players two minutes to catch a train or use a stopwatch to time a trip across town.
- **Wanted levels** – Start a getaway with three stars and set a cap on how high the wanted level can go.
- **Retry points** – Let players retry a tricky jump without repeating the drive up the mountain.
- **Mission payouts** – Add a delivery bonus or deduct a rental fee from the final reward. Players keep the cash they already had.
- **HUD and field of view** – Switch to a smaller HUD and widen your view of the road. The game remembers both settings.

## Download and Documentation

[What changed in 0.9.8](CHANGELOG.md#098---legacy-vehicles-and-mission-fixes)

[Download 0.9.8 (ZIP)](https://github.com/ok1wwa/mtasa-dyom/archive/refs/heads/main.zip) · [Server installation](GUIDE.md#install-or-update-a-server) · [Full changelog](CHANGELOG.md)

[English guide](GUIDE.md) · [Polska instrukcja](README_PL.txt) · [Poradnik powtórek (PL)](REPLAY_PL.md)

## Getting Started

1. [Download the gamemode](https://github.com/ok1wwa/mtasa-dyom/archive/refs/heads/main.zip) from GitHub, unzip it and put the folder containing `meta.xml` in your MTA server's `resources` folder. Rename it to `dyom_mta`.
2. Choose a mission from the server’s list or [open the editor](GUIDE.md#create-your-first-mission) and see what you can come up with.
3. Go solo or grab a few friends and jump in together.

## Credits

Compact HUD uses the radar rim, fist and clock glyphs from the supplied Improved HD HUD pack (`uluchshennyjj-hd-hud_1696282378_500755.zip`). The archive contains no author or license information.

The help window uses the [Poppins](https://github.com/itfoundry/Poppins) font under the [SIL Open Font License 1.1](client/ui/Poppins-OFL.txt). The main menu and the developer tools use a cut-down [Inter](https://github.com/rsms/inter) under the [SIL Open Font License 1.1](client/ui/dyom-fonts-OFL.txt).
