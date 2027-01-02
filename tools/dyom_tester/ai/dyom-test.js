#!/usr/bin/env node
// DYOM tester for AIs and for people. Needs Node.js 18 or newer, nothing else.
//   node dyom-test.js mcp                      tool server for Claude, Gemini CLI and other MCP programs
//   node dyom-test.js status                   is the game ready?
//   node dyom-test.js play <mission>           play a whole mission and write a report
//   node dyom-test.js legacy                   the original DYOM missions (.dat) of the server
//   node dyom-test.js random [count] [local]   test random original missions from the DYOM website (or the server's own)
//   node dyom-test.js run steps.json           run steps from a file (or "-" for standard input)
//   node dyom-test.js setup                    print the settings to paste into Claude or Gemini
// A mission is a folder name from the server's missions folder, io:name for io/missions/name.json, legacy:name for an
// original DYOM .dat, or random (a random original mission from the website) or random:local.
"use strict";
const fs = require("fs");
const path = require("path");
const readline = require("readline");

const IO = process.env.DYOM_TESTER_IO || path.join(__dirname, "..", "io");
const GUIDE = path.join(__dirname, "AI_GUIDE.md");
const sleep = (ms) => new Promise((done) => setTimeout(done, ms));
let serial = 0;

// MTA writes JSON inside one more list: [ {...} ]
function readJson(file) {
  const value = JSON.parse(fs.readFileSync(file, "utf8"));
  return Array.isArray(value) && value.length === 1 ? value[0] : value;
}

function alive() {
  const file = path.join(IO, "alive.json");
  let info;
  try {
    if (Date.now() - fs.statSync(file).mtimeMs > 15000) throw new Error("old");
    info = readJson(file);
  } catch {
    return { ready: false, problem: "The MTA server is not running the dyom_tester resource. Start the server and type: start dyom_tester" };
  }
  if (!info.dyom) return { ready: false, problem: "MTA DYOM is not running on the server, or its version has no test support.", ...info };
  if (!info.player) return { ready: false, problem: "No test player. Join the server, log in to DYOM and type /dyomtester on.", ...info };
  return { ready: true, ...info };
}

async function run(steps, options = {}) {
  const now = alive();
  if (now.problem && now.dyom === undefined) throw new Error(now.problem);
  const agent = String(options.agent || process.env.DYOM_TESTER_AGENT || "ai").replace(/[^\w-]/g, "") || "ai";
  const name = `${Date.now()}-${agent}-${process.pid}-${++serial}.json`;
  const inbox = path.join(IO, "in");
  const out = path.join(IO, "out", name);
  // written under another name first, so the server never reads half a file
  const part = path.join(inbox, name + ".part");
  fs.mkdirSync(inbox, { recursive: true });
  fs.writeFileSync(part, JSON.stringify({ agent, keepGoing: options.keepGoing === true, steps }));
  fs.renameSync(part, path.join(inbox, name));
  const ends = Date.now() + (options.timeoutSeconds || 900) * 1000;
  let misses = 0;
  while (Date.now() < ends) {
    await sleep(200);
    if (fs.existsSync(out)) {
      let answer;
      try { answer = readJson(out); } catch { if (++misses < 50) continue; throw new Error("The answer of the server could not be read."); }
      fs.unlinkSync(out);
      return answer;
    }
    if (alive().dyom === undefined && ++misses > 75) break;
  }
  try { fs.unlinkSync(path.join(inbox, name)); } catch {}
  throw new Error("The server did not answer in time. Is another test still running?");
}

// the pictures named anywhere in an answer
function images(value, found = []) {
  if (typeof value === "string") {
    if (/^io\/shots\/[\w.-]+\.jpg$/.test(value)) found.push(path.join(IO, value.slice(3)));
  } else if (value && typeof value === "object") Object.values(value).forEach((part) => images(part, found));
  return found;
}

const point = { type: "number" };
const tools = [
  { name: "game_status", description: "Check that the game is ready: server, MTA DYOM, test player, position and running mission. Call this first.",
    inputSchema: { type: "object", properties: {} }, steps: () => [{ do: "status" }, { do: "missions" }] },
  { name: "play_mission", description: "Play a whole mission automatically, objective by objective, with a screenshot of each. Reports stuck objectives, failures and script errors. It takes shortcuts (moves to the goal, targets die at once), so judge looks from the pictures and real play with run_steps.",
    inputSchema: { type: "object", required: ["mission"], properties: {
      mission: { type: "string", description: "Folder name of a saved mission, io:name for one written with write_mission, legacy:name for an original DYOM mission (see legacy_missions), random for a random one from the DYOM website, or random:local" },
      objective: { type: "integer", description: "Start at this objective (default 1)" },
      screenshots: { type: "boolean", description: "Default true" },
      maxSeconds: { type: "number", description: "Stop after this long (default 600)" } } },
    steps: (a) => [{ do: "autoplay", ...a }] },
  { name: "legacy_missions", description: "The original DYOM missions (.dat) on the server: key, name, author, number of objectives, notes (values adjusted or features not supported) and error when one does not load. Use check in run_steps with mission legacy:<name> to read the notes.",
    inputSchema: { type: "object", properties: {} }, steps: () => [{ do: "legacy" }] },
  { name: "test_random_missions", description: "DYOM Legacy: download random original missions from the DYOM website one after another, play each automatically and report every one, with a summary. About 1 to 5 minutes a mission.",
    inputSchema: { type: "object", properties: {
      count: { type: "integer", minimum: 1, maximum: 20, description: "How many (default 3). Ask for a few at a time: some AI programs stop waiting after 15 minutes; the test then goes on and the summary is in io/reports." },
      from: { type: "string", enum: ["online", "local"], description: "The DYOM website (default) or the .dat files already on the server" },
      maxSeconds: { type: "number", description: "Longest time for one mission (default 240)" },
      screenshots: { type: "boolean", description: "A picture of every objective (default true)" } } },
    timeout: (a) => (a.count || 3) * ((a.maxSeconds || 240) + 330) + 60, steps: (a) => [{ do: "test_random", ...a }] },
  { name: "menu", description: "Use the main menu of MTA DYOM like a player. open: go to a page (menu, legacy, missions, coop, replay, settings, sounds, cj). read: what is on it. click: a number, id or words from read. type: fill a field such as the search. Every answer has the page afterwards. Signing out, deleting, publishing and posting reviews are blocked. Example: open legacy, then click \"Random online\".",
    inputSchema: { type: "object", required: ["action"], properties: {
      action: { type: "string", enum: ["open", "read", "click", "type"] },
      page: { type: "string", description: "For open (default legacy)" },
      what: { type: ["string", "integer"], description: "For click" },
      field: { type: ["string", "integer"], description: "For type: number or part of the field's name; the first field when left out" },
      text: { type: "string", description: "For type" },
      seconds: { type: "number", description: "Wait this long before reading the page again (default 1; more for lists from the website)" },
      screenshot: { type: "boolean", description: "Also take a picture" } } },
    steps: (a) => [{ do: "menu", ...a }] },
  { name: "run_steps", description: "Run steps in the game, in order: legacy, test_random, menu, start, stop, state, next, wait, wait_for, screenshot, view, probe, teleport, walk, press, key, shoot, enter, leave, give, heal, command, check, log. Call read_guide for their fields. Pictures come back as images.",
    inputSchema: { type: "object", required: ["steps"], properties: {
      steps: { type: "array", minItems: 1, maxItems: 200, items: { type: "object", required: ["do"], properties: { do: { type: "string" } }, additionalProperties: true } },
      keepGoing: { type: "boolean", description: "Go on after a step that failed (default false)" } } },
    steps: (a) => a.steps },
  { name: "take_screenshot", description: "A picture of what the test player sees now.",
    inputSchema: { type: "object", properties: {} }, steps: () => [{ do: "screenshot" }] },
  { name: "look_at", description: "A picture from a free camera: from x,y,z towards toX,toY,toZ. The player does not move.",
    inputSchema: { type: "object", required: ["x", "y", "z", "toX", "toY", "toZ"], properties: { x: point, y: point, z: point, toX: point, toY: point, toZ: point,
      fov: point, interior: { type: "integer" } } }, steps: (a) => [{ do: "view", ...a }] },
  { name: "probe_points", description: "Ask the game what is at map points: floor height, water, roof and metres of free space to each side. Use it before placing mission items.",
    inputSchema: { type: "object", required: ["points"], properties: { interior: { type: "integer" },
      points: { type: "array", minItems: 1, maxItems: 100, items: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3 } } } },
    steps: (a) => [{ do: "probe", ...a }] },
  { name: "write_mission", description: "Save a mission (MTA DYOM mission.json content) as io/missions/<name>.json and check it with DYOM's own rules. Play it with play_mission and mission \"io:<name>\". Saved missions of the server are never changed.",
    inputSchema: { type: "object", required: ["name", "mission"], properties: { name: { type: "string" }, mission: { type: "object" } } } },
  { name: "read_guide", description: "How to use the tester: every step with its fields, and how to test well.", inputSchema: { type: "object", properties: {} } },
];

function missionFile(name) {
  const clean = String(name || "").replace(/\.json$/i, "").replace(/[^\w-]/g, "_").slice(0, 60);
  if (!clean) throw new Error("Give the mission a name.");
  return clean;
}

async function call(name, args, agent) {
  if (name === "read_guide") return [{ type: "text", text: fs.readFileSync(GUIDE, "utf8") }];
  const tool = tools.find((row) => row.name === name);
  if (!tool) throw new Error("Unknown tool " + name);
  let steps;
  if (name === "write_mission") {
    const file = missionFile(args.name);
    fs.mkdirSync(path.join(IO, "missions"), { recursive: true });
    fs.writeFileSync(path.join(IO, "missions", file + ".json"), JSON.stringify(args.mission));
    steps = [{ do: "check", mission: "io:" + file }];
  } else steps = tool.steps(args);
  const answer = await run(steps, { agent, keepGoing: args.keepGoing || name === "game_status", timeoutSeconds: tool.timeout ? tool.timeout(args) : (args.maxSeconds || 840) + 120 });
  const content = [{ type: "text", text: JSON.stringify(answer, null, 1) }];
  // up to 12 pictures an answer; the rest stay in io/shots
  const found = images(answer.results).filter((file) => fs.existsSync(file));
  for (const file of found.slice(0, 12)) content.push({ type: "image", data: fs.readFileSync(file).toString("base64"), mimeType: "image/jpeg" });
  if (found.length > 12) content.push({ type: "text", text: `${found.length - 12} more pictures are in ${path.join(IO, "shots")}.` });
  return content;
}

// MCP over standard input and output: one JSON message a line
function serve() {
  let agent = "ai";
  let waiting = Promise.resolve();
  const send = (message) => process.stdout.write(JSON.stringify({ jsonrpc: "2.0", ...message }) + "\n");
  const handle = async (message) => {
    const { id, method, params = {} } = message;
    if (id === undefined) return;
    try {
      if (method === "initialize") {
        agent = (params.clientInfo && params.clientInfo.name) || agent;
        return send({ id, result: { protocolVersion: params.protocolVersion || "2025-06-18", capabilities: { tools: {} },
          serverInfo: { name: "dyom-tester", version: "1.0.0" },
          instructions: "Tests MTA DYOM missions inside the running game. Start with game_status, then read_guide." } });
      }
      if (method === "ping") return send({ id, result: {} });
      if (method === "tools/list") return send({ id, result: { tools: tools.map(({ steps, timeout, ...row }) => row) } });
      if (method === "tools/call") {
        try { return send({ id, result: { content: await call(params.name, params.arguments || {}, agent) } }); }
        catch (error) { return send({ id, result: { content: [{ type: "text", text: error.message }], isError: true } }); }
      }
      send({ id, error: { code: -32601, message: "Unknown method " + method } });
    } catch (error) { send({ id, error: { code: -32603, message: error.message } }); }
  };
  readline.createInterface({ input: process.stdin }).on("line", (line) => {
    if (!line.trim()) return;
    let message;
    try { message = JSON.parse(line); } catch { return send({ id: null, error: { code: -32700, message: "Not JSON" } }); }
    // the game can only do one thing at a time; pings and lists do not wait for it
    if (message.method === "tools/call") waiting = waiting.then(() => handle(message));
    else handle(message);
  }).on("close", () => waiting.then(() => process.exit(0)));
}

function setup() {
  const script = path.join(__dirname, "dyom-test.js");
  const config = { mcpServers: { "dyom-tester": { command: "node", args: [script, "mcp"], timeout: 960000 } } };
  console.log(`Claude Desktop: Settings > Developer > Edit config. Gemini CLI: ~/.gemini/settings.json.
Put this in the file (next to what is already there) and restart the program. The timeout is for Gemini CLI, because
playing a mission takes minutes; Claude ignores it.

${JSON.stringify(config, null, 2)}

Claude Code:  claude mcp add dyom-tester -- node "${script}" mcp
Gemini CLI:   gemini mcp add -s user --timeout 960000 dyom-tester node "${script}" mcp`);
}

async function main() {
  const [command, argument] = process.argv.slice(2);
  if (command === "mcp") return serve();
  if (command === "setup") return setup();
  let steps;
  if (command === "status") {
    const now = alive();
    if (!now.ready) { console.log(now.problem); process.exitCode = 1; return; }
    steps = [{ do: "status" }, { do: "missions" }];
  } else if (command === "play" && argument) steps = [{ do: "autoplay", mission: argument }];
  else if (command === "legacy") steps = [{ do: "legacy" }];
  else if (command === "random") steps = [{ do: "test_random", count: Number(argument) || 3, from: process.argv.includes("local") ? "local" : "online" }];
  else if (command === "run" && argument) {
    const value = JSON.parse(fs.readFileSync(argument === "-" ? 0 : argument, "utf8"));
    steps = Array.isArray(value) ? value : value.steps;
  } else {
    console.log("Use: node dyom-test.js status | play <mission> | legacy | random [count] [local] | run <steps.json> | setup | mcp");
    process.exitCode = command ? 1 : 0;
    return;
  }
  const answer = await run(steps, { agent: "command-line", timeoutSeconds: command === "random" ? 12000 : 3700 });
  console.log(JSON.stringify(answer, null, 2));
  for (const file of images(answer.results)) console.log("Picture: " + file);
  process.exitCode = answer.ok ? 0 : 1;
}
main().catch((error) => { console.error(error.message); process.exitCode = 1; });
