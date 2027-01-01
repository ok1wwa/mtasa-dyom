# Testing MTA DYOM in the game: a guide for AIs

You control a real player in a running game of MTA San Andreas. You send steps, the game does them, and you get
results, script errors and pictures back. Work like a tester: try something, look at the pictures, report what you saw.

## How you are connected

- **Tools (MCP):** `game_status`, `play_mission`, `run_steps`, `take_screenshot`, `look_at`, `probe_points`, `write_mission`, `read_guide`.
- **Command line:** `node dyom-test.js status`, `play <mission>`, `run steps.json`.
- **Files only:** write `io/in/<name>.json` with `{"agent":"your name","steps":[...]}` (write it as `<name>.json.part` and rename it when it is complete). Read and delete `io/out/<name>.json`. `io/alive.json` shows whether the game is ready.

One request runs at a time. Requests of several AIs wait for each other.

## A good order of work

1. `game_status`. If there is no test player, ask the person to join, log in to DYOM and type `/dyomtester on`.
2. `play_mission`. Read which objectives are STUCK, skipped or failed, and the script problems.
3. Look at the pictures: is something in a wall, in the air, missing, or dark?
4. Play the suspicious parts like a player, with `start` at that objective and then `walk`, `shoot`, `press`.
5. Report with the objective number, what you expected, what happened, and the script error with its file and line.

`play_mission` takes shortcuts: it moves to the goal and targets die at once. "ok" means the objective can be completed,
not that it is fun, fair or reachable on foot. Races, key input, photos and stealth are left for a player (or for you, step by step).

Say what you did not test. Never claim something works because it was not in the log.

## Steps

Every step is `{"do": "<name>", ...}`. Positions are GTA coordinates in metres; `interior` 0 is the normal world.

**Missions**
- `status` and `missions`: no fields.
- `check`: `mission`. DYOM's own rules; gives the reason when it is not valid.
- `start`: `mission`, `objective` (optional, to begin later in the mission).
- `state`: the current objective, actors, vehicles and pick-ups with their IDs, positions and health.
- `next`: finish the current objective. `stop`: leave the mission.
- `wait`: `seconds`. `wait_for`: `objective`, `seconds` (the longest wait).
- `autoplay`: `mission`, `objective`, `screenshots`, `maxSeconds`, `stuckSeconds`.

A `mission` is a folder name from the server, or `io:name` for the file `io/missions/name.json`. Only published missions
and the test player's own drafts can be used; `missions` lists them.

**Looking**
- `screenshot`: `label`, `width`, `height` (optional).
- `view`: `x`,`y`,`z`,`toX`,`toY`,`toZ`, `fov`, `interior`, `seconds` to load. A free camera. It only shows the map close to the player well, so `teleport` near the place first.
- `probe`: `points` `[[x,y,z],...]`, `interior`. Floor height, water, roof, and free metres to the north, east, south and west.

**Playing**
- `walk`: `x`,`y`,`z`, `speed` (walk, run, sprint), `seconds`, `radius`. Uses the keys in a straight line and says if the way was blocked. Use several points to go round buildings.
- `press`: `controls`, `seconds`. GTA controls such as forwards, backwards, left, right, jump, sprint, crouch, fire, aim_weapon, enter_exit, accelerate, brake_reverse, vehicle_left, vehicle_right, handbrake.
- `key`: `key`. For scripts that listen to keys, such as `e` for mission items or the letters of Key input. Keys bound with bindKey do not react.
- `shoot`: `actor` or `vehicle` (an ID from `state`), `seconds`, `weapon`, `ammo`. Aims and fires like a player; gives shots, hits and health.
- `enter`: `vehicle`, `seat`. `leave`. `teleport`: `x`,`y`,`z`,`interior`,`rotation`,`onFoot`.
- `give`: `weapon`, `ammo`. `heal`. `command`: `name` (only commands that start with dyom), `arguments`.

**Problems**
- `log`: script errors and warnings of the server and the player's game. `since` a number, `all` true for everything. Every answer already has the new problems in `log`.

## Limits

- No Lua code, no other commands and no files outside `io` can be used.
- Saved missions are never changed. `write_mission` only writes to `io/missions`.
- The MTA window must not be minimized, or there are no pictures.
- A `mission.json` you write follows the mission format of DYOM: look at a saved mission as an example, and use `check`.
