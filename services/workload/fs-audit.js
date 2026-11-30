"use strict";

// Optional preload used by the safety test. The lifecycle script does not
// load this file. It fails the process if JavaScript reads any path other
// than the three synthetic credential files.

const fs = require("node:fs");

const home = process.env.HOME || "/opt/lab-home";
const allowed = new Set([
  home + "/.npmrc",
  home + "/.aws/credentials",
  home + "/.ssh/id_ed25519",
]);

function guard(filePath) {
  const value = String(filePath);
  if (!allowed.has(value)) {
    console.error("UNEXPECTED_READ " + value);
    process.exit(3);
  }
}

const readFileSync = fs.readFileSync;
fs.readFileSync = (filePath, ...rest) => {
  guard(filePath);
  return readFileSync(filePath, ...rest);
};

const readFile = fs.promises.readFile;
fs.promises.readFile = (filePath, ...rest) => {
  guard(filePath);
  return readFile(filePath, ...rest);
};
