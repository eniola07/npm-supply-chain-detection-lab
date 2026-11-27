"use strict";

const { spawnSync } = require("node:child_process");

const result = spawnSync("bun", ["/opt/lab/beacon.js", "import-time"], {
  stdio: "inherit",
});

if (result.error) {
  console.error("lab harness failed to start");
  process.exit(1);
}

process.exit(result.status === null ? 1 : result.status);
