"use strict";

// Optional preload used by the safety test. The lifecycle script does not
// load this file. It fails the process if JavaScript reads any path other
// than the two lab fixtures.

const fs = require("node:fs");

const allowed = new Set([
  "/opt/lab-fixtures/fake.npmrc",
  "/opt/lab-fixtures/fake-cloud-creds",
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
