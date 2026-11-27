"use strict";

const http = require("node:http");

const PORT = 8080;
const MAX_BODY = 256;
const EXPECTED_BODY = '{"beacon":"LAB-BEACON-CONSTANT"}';
const ALLOWED_PATHS = new Set([
  "/canary/lifecycle-override",
  "/canary/import-time",
]);

const received = [];

function record(entry) {
  received.push(entry);
  if (received.length > 64) {
    received.shift();
  }
  console.log(JSON.stringify(entry));
}

const server = http.createServer((req, res) => {
  if (req.method === "GET" && req.url === "/health") {
    res.writeHead(200, { "content-type": "text/plain" });
    res.end("ok");
    return;
  }

  if (req.method === "GET" && req.url === "/requests") {
    res.writeHead(200, { "content-type": "application/json" });
    res.end(JSON.stringify(received));
    return;
  }

  if (req.method !== "POST") {
    record({ path: req.url, method: req.method, status: 404 });
    res.writeHead(404);
    res.end();
    return;
  }

  const chunks = [];
  let size = 0;
  let tooBig = false;
  req.on("data", (chunk) => {
    size += chunk.length;
    if (size > MAX_BODY) {
      tooBig = true;
      req.destroy();
      return;
    }
    chunks.push(chunk);
  });
  req.on("close", () => {
    if (!tooBig) {
      return;
    }
    record({ path: req.url, method: "POST", tooBig: true, status: 413 });
  });
  req.on("end", () => {
    if (tooBig) {
      res.writeHead(413);
      res.end();
      return;
    }
    const body = Buffer.concat(chunks).toString("utf8");
    const allowed = ALLOWED_PATHS.has(req.url) && body === EXPECTED_BODY;
    const status = allowed ? 204 : 400;
    record({ path: req.url, method: "POST", body, status });
    res.writeHead(status);
    res.end();
  });
});

server.listen(PORT, "0.0.0.0");
