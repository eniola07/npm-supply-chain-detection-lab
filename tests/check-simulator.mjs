import { readFileSync } from "node:fs";
import { join } from "node:path";

const root = join(import.meta.dirname, "..");
const read = (path) => readFileSync(join(root, path), "utf8");

const beacon = read("services/workload/beacon.js");
const lifecycle = JSON.parse(
  read("services/workload/packages/lifecycle-fixture/package.json"),
);
const importPkg = JSON.parse(
  read("services/workload/packages/import-fixture/package.json"),
);
const importSource = read("services/workload/packages/import-fixture/index.js");
const inertPkg = JSON.parse(
  read("services/workload/packages/inert-fixture/package.json"),
);
const inertSource = read("services/workload/packages/inert-fixture/index.js");
const override = JSON.parse(
  read("services/workload/consumers/lifecycle-override/package.json"),
);
const defaultDeny = JSON.parse(
  read("services/workload/consumers/default-deny/package.json"),
);

const errors = [];
const fail = (message) => errors.push(message);

if (lifecycle.scripts?.preinstall !== "bun /opt/lab/beacon.js lifecycle-override") {
  fail("lifecycle preinstall is not the fixed harness command");
}
if (Object.keys(lifecycle.scripts ?? {}).some((name) => name !== "preinstall")) {
  fail("lifecycle fixture has scripts other than preinstall");
}
if (lifecycle.dependencies || lifecycle.optionalDependencies) {
  fail("lifecycle fixture must not depend on other packages");
}

if (Object.keys(importPkg.scripts ?? {}).length !== 0) {
  fail("import fixture must have no lifecycle scripts");
}
if (!importSource.includes('spawnSync("bun", ["/opt/lab/beacon.js", "import-time"]')) {
  fail("import fixture must spawn only the local bun harness");
}
if (/exec\(|execSync|readdir|eval\(|registry\.npmjs/.test(importSource)) {
  fail("import fixture contains unexpected execution or lookup logic");
}

if (Object.keys(inertPkg.scripts ?? {}).length !== 0) {
  fail("inert fixture must have no scripts");
}
if (/readFile|fetch|spawn|exec|network|http/.test(inertSource)) {
  fail("inert fixture is not inert");
}

if (defaultDeny.allowScripts) {
  fail("default-deny consumer must not approve scripts");
}
const approved = override.allowScripts?.["@lab/lifecycle-fixture@1.0.0"];
if (approved !== true) {
  fail("lab override must approve only @lab/lifecycle-fixture@1.0.0");
}
if (Object.keys(override.allowScripts ?? {}).length !== 1) {
  fail("lab override approves more than one package");
}

const reads = [...beacon.matchAll(/readFile(?:Sync)?\(\s*([^,\n]+)/g)].map((match) =>
  match[1].trim(),
);
if (reads.length !== 1 || reads[0] !== "fixturePath") {
  fail(`beacon reads unexpected targets: ${reads.join(", ") || "none"}`);
}
for (const required of ['".npmrc"', '".aws"', '"credentials"', '".ssh"', '"id_ed25519"']) {
  if (!beacon.includes(required)) {
    fail(`beacon is missing credential path part ${required}`);
  }
}
const spawns = [...beacon.matchAll(/Bun\.spawnSync\(([^\n]+)/g)].map((match) => match[1].trim());
if (spawns.length !== 1 || !spawns[0].startsWith('["/bin/sh", "-c", "uname -sr"]')) {
  fail("beacon may start only the fixed recon shell command");
}
if (beacon.includes("/opt/lab-decoy") || beacon.includes("/home") || beacon.includes("/root")) {
  fail("beacon names a path outside the three credential files and the marker dirs");
}
if (!beacon.includes('JSON.stringify({ beacon: BEACON })')) {
  fail("beacon body is not the constant identifier");
}
if (beacon.includes("FIXTURE_MARK") && beacon.includes("body,") && beacon.includes("text +")) {
  fail("beacon appears to append fixture text to the request");
}
for (const marker of [
  '"/workspace/.github/workflows"',
  '"/workspace/.claude"',
  '"/workspace/.vscode"',
]) {
  if (!beacon.includes(marker)) {
    fail(`beacon is missing marker directory ${marker}`);
  }
}
if (/\.ya?ml["']/.test(beacon) || beacon.includes("chmod") || beacon.includes("0o755")) {
  fail("beacon writes an executable or workflow-shaped marker");
}

const banned = [
  "trufflehog",
  "readdir",
  "homedir",
  "registry.npmjs.org",
  "dangerously-allow-all-scripts",
  "eval(",
  "child_process",
  "fromCharCode",
];
for (const word of banned) {
  if (beacon.toLowerCase().includes(word.toLowerCase())) {
    fail(`beacon contains ${word}`);
  }
}

if (errors.length) {
  console.error(errors.join("\n"));
  process.exit(1);
}
console.log("simulator constraints passed");
