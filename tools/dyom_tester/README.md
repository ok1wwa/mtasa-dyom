# DYOM tester

Lets an AI (Claude, Gemini or another one) test MTA DYOM inside the game: it plays missions, walks, shoots, takes
pictures and collects script errors. **For a test server only**, not for a public one.

## Install

1. Copy this `dyom_tester` folder into the server's `resources` folder, beside MTA DYOM.
2. Update MTA DYOM to a version that has `server/server_tester.lua`.
3. In the server console: `refresh`, then `start dyom_tester`.
4. Join the server, log in to DYOM with an admin account and type `/dyomtester on`.

`/dyomtester off` stops it. While it is on, "AI TESTER ON" is in the top right corner and the AI may move your character
and take pictures of the game (only of MTA, not of your screen). In MTA, Settings > Multiplayer > Allow screen upload must be on.

## Connect an AI

You need Node.js 18 or newer. `node ai/dyom-test.js setup` prints the exact lines for your computer.

- **Gemini CLI:** `gemini mcp add -s user --timeout 960000 dyom-tester node "<path>/ai/dyom-test.js" mcp`
- **Claude Code:** `claude mcp add dyom-tester -- node "<path>/ai/dyom-test.js" mcp`
- **Claude Desktop:** Settings > Developer > Edit config, paste what `setup` printed, restart.
- **Another AI that can use files or a command line:** give it the folder and tell it to read `ai/AI_GUIDE.md`.

**AIs that can only watch or read** (the Gemini app, Gemini Live and Project Astra, chats in a browser) cannot press
anything here. Type `/dyomtester play <mission folder>` in the game: the mission plays by itself. Share your screen
with the AI while it runs, or give it the report from `io/reports` and the pictures from `io/shots` afterwards.

**DYOM Legacy:** the tester lists and plays original DYOM missions too, also random ones from the DYOM website:
`/dyomtester play random` in the game, `node ai/dyom-test.js random 5` on the command line, or ask the AI to
"test 3 random DYOM Legacy missions". The reports and a summary are in `io/reports`.

Then ask, for example: "Use the dyom-tester tools. Play the mission Mikul_Demo and tell me what is broken."
