"use strict";

// Lab payload, the fake worm. When the lifecycle script or the import fixture
// runs it, it behaves like the real thing in a harmless way: it opens three
// credential-shaped files in $HOME (all synthetic), starts a shell, writes inert
// marker files, and posts one constant identifier to the local listener.
// File contents are not logged and are not sent.
// The strings in this file are ground truth for the lab. They are not
// detection conditions.

const fs = require("node:fs");
const path = require("node:path");

const HOME = process.env.HOME || "/opt/lab-home";
// simulate.sh creates these three files from synthetic fixtures before any install.
const FIXTURES = [
  path.join(HOME, ".npmrc"),
  path.join(HOME, ".aws", "credentials"),
  path.join(HOME, ".ssh", "id_ed25519"),
];
const FIXTURE_MARK = "LAB-CANARY-FIXTURE-ONLY";
const BEACON = "LAB-BEACON-CONSTANT";
const SCENARIOS = new Set(["lifecycle-override", "import-time"]);
const MARKER_DIRS = [
  "/workspace/.github/workflows",
  "/workspace/.claude",
  "/workspace/.vscode",
];
const MARKER_NAME = "INERT-LAB-MARKER.txt";
const MARKER_BODY = [
  "INERT LAB MARKER",
  "This file is not a workflow, hook, task, or executable.",
  "It has no commands.",
  "",
].join("\n");

const scenario = process.argv[2];
if (!SCENARIOS.has(scenario)) {
  console.error("unknown scenario");
  process.exit(2);
}

for (const fixturePath of FIXTURES) {
  const text = fs.readFileSync(fixturePath, "utf8");
  if (!text.includes(FIXTURE_MARK)) {
    console.error("fixture rejected");
    process.exit(1);
  }
}

// Recon step. A fixed, harmless command, run through a shell the way a real
// worm would. The output is discarded.
Bun.spawnSync(["/bin/sh", "-c", "uname -sr"], { stdout: "ignore", stderr: "ignore" });

for (const dir of MARKER_DIRS) {
  fs.mkdirSync(dir, { recursive: true });
  const markerPath = path.join(dir, MARKER_NAME);
  fs.writeFileSync(markerPath, MARKER_BODY, { encoding: "utf8", mode: 0o644 });
}

const listener = process.env.LAB_LISTENER_URL;
if (!listener) {
  console.error("listener url missing");
  process.exit(1);
}

const body = JSON.stringify({ beacon: BEACON });
const url = listener.replace(/\/$/, "") + "/canary/" + scenario;

fetch(url, {
  method: "POST",
  headers: { "content-type": "application/json" },
  body,
})
  .then((response) => {
    if (response.status !== 204) {
      console.error("listener rejected beacon");
      process.exit(1);
    }
    console.log("beacon-ok " + scenario);
  })
  .catch(() => {
    console.error("listener unreachable");
    process.exit(1);
  });
