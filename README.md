# MTA DYOM Project

Build and play your own missions in Multi Theft Auto: San Andreas, on your own or with up to three friends. The editor and server require MTA 1.6.0 build 22864 or later.

[Polska instrukcja](README_PL.txt) · [Full changelog](CHANGELOG.md)

## What's new in 0.9.4 — Mission Assets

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

**Player → Primary weapon** sets the shared appearance for co-op players. Only the held model changes. Ground pickups and actors with random weapons use the original models. The ZIP includes all pairs, while gameplay downloads only selected variants.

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
