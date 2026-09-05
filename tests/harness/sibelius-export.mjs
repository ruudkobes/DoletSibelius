#!/usr/bin/env node
// Drive Sibelius over Sibelius Connect (WebSocket, default ws://127.0.0.1:1898)
// and export .sib files to MusicXML via the Dolet8Test harness plug-in.
//
// Usage: sibelius-export.mjs <out-dir> <case.sib> [<case2.sib> ...]
//   Writes <out-dir>/<case-basename>.musicxml for each input.
//   Env: SIBELIUS_CONNECT_URL (default ws://127.0.0.1:1898)
//        SIBELIUS_TOKEN_FILE  (default <out-dir>/.sibelius-session-token)
//
// Requirements: Node >= 22 (built-in WebSocket); Sibelius running with
// Preferences > Input Devices > Sibelius Connect enabled; Dolet8*.plg and
// tests/harness/Dolet8Test.plg installed in the user plug-ins folder.
// The first connection in a Sibelius session shows an approval prompt in
// Sibelius; the returned session token is cached so later runs are silent.
// On macOS the prompt is clicked automatically via sibelius-ui.sh (needs
// Accessibility permission); set SIBELIUS_AUTO_APPROVE=0 to click it yourself.

import { readFileSync, writeFileSync, existsSync, mkdirSync } from "node:fs";
import { basename, resolve, join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { spawn } from "node:child_process";

const [outDir, ...sibFiles] = process.argv.slice(2);
if (!outDir || sibFiles.length === 0) {
  console.error("usage: sibelius-export.mjs <out-dir> <case.sib> [...]");
  process.exit(2);
}
mkdirSync(outDir, { recursive: true });
const url = process.env.SIBELIUS_CONNECT_URL || "ws://127.0.0.1:1898";
const tokenFile = process.env.SIBELIUS_TOKEN_FILE || join(outDir, ".sibelius-session-token");

// Sibelius answers a handshake with a fresh approval prompt only after the user
// clicks, so that attempt may wait minutes; a stale cached token is simply never
// answered, so that attempt must give up quickly (see openSession).
function connect(handshake, timeoutMs) {
  return new Promise((ok, fail) => {
    const ws = new WebSocket(url);
    const timer = setTimeout(() => fail(new Error(`timeout connecting to ${url}`)), timeoutMs);
    ws.onerror = () => fail(new Error(`cannot connect to ${url}. Is Sibelius running with Sibelius Connect enabled?`));
    ws.onopen = () => ws.send(JSON.stringify(handshake));
    ws.onmessage = (ev) => {
      clearTimeout(timer);
      const msg = JSON.parse(ev.data);
      if (msg.sessionToken) ok({ ws, token: msg.sessionToken });
      else fail(new Error(`handshake rejected: ${ev.data}`));
    };
    ws.onclose = () => { clearTimeout(timer); fail(new Error("connection closed during handshake (user declined, or bad token)")); };
  });
}

const clientName = "Dolet8Tests";
const uiScript = join(dirname(fileURLToPath(import.meta.url)), "sibelius-ui.sh");
const autoApprove = process.platform === "darwin" && process.env.SIBELIUS_AUTO_APPROVE !== "0";

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function openSession() {
  const base = { message: "connect", clientName, handshakeVersion: "1.0" };
  if (existsSync(tokenFile)) {
    try {
      return await connect({ ...base, sessionToken: readFileSync(tokenFile, "utf8").trim() }, 5000);
    } catch (e) {
      console.error(`cached token rejected (${e.message}); reconnecting with approval prompt`);
    }
  }
  console.error(autoApprove
    ? `Connecting to Sibelius; the ${clientName} approval prompt will be clicked for you.`
    : `Connecting to Sibelius: approve the ${clientName} connection in Sibelius if prompted.`);
  const approver = autoApprove ? spawn(uiScript, ["approve", clientName], { stdio: ["ignore", "inherit", "inherit"] }) : null;
  try {
    // Just after launch Sibelius accepts the socket but closes it without showing
    // the prompt; retry those quick closes for a while before giving up.
    const deadline = Date.now() + 120000;
    for (;;) {
      const t0 = Date.now();
      try {
        const s = await connect({ ...base, plugins: ["Dolet8Test", "Dolet8"] }, 120000);
        writeFileSync(tokenFile, s.token);
        return s;
      } catch (e) {
        if (Date.now() - t0 > 3000 || Date.now() > deadline) throw e;
        console.error(`handshake dropped (${e.message}); Sibelius may still be starting, retrying`);
        await sleep(3000);
      }
    }
  } finally {
    approver?.kill();
  }
}

function invoke(ws, name, method, args = []) {
  return new Promise((ok, fail) => {
    const timer = setTimeout(() => fail(new Error(`timeout waiting for ${name}.${method}`)), 30 * 60 * 1000);
    ws.onmessage = (ev) => {
      clearTimeout(timer);
      const msg = JSON.parse(ev.data);
      if (msg.message !== "invokePluginResponse") return fail(new Error(`unexpected: ${ev.data}`));
      if (!msg.result) return fail(new Error(`Sibelius could not call ${name}.${method}. Is Dolet8Test.plg installed and loaded?`));
      ok(msg.return_value ?? msg.returnValue ?? "");
    };
    ws.send(JSON.stringify({ message: "invokePlugin", name, method, args }));
  });
}

let session;
try { session = await openSession(); } catch (e) { console.error(e.message); process.exit(1); }
const { ws } = session;
let failures = 0;
try {
  // Dolet8 is always loaded when Dolet is installed: proves invokePlugin works
  // before blaming the harness plug-in.
  const ver = await invoke(ws, "Dolet8", "VersionString");
  console.error(`Sibelius Connect OK, Dolet8 reports host: ${ver}`);
  const pong = await invoke(ws, "Dolet8Test", "Ping");
  if (pong !== "pong") throw new Error(`Dolet8Test.Ping returned ${JSON.stringify(pong)}`);
  for (const sib of sibFiles) {
    const sibAbs = resolve(sib);
    const xmlAbs = resolve(outDir, basename(sib).replace(/\.sib$/i, "") + ".musicxml");
    process.stderr.write(`exporting ${basename(sib)} ... `);
    const t0 = Date.now();
    const err = await invoke(ws, "Dolet8Test", "ExportFile", [sibAbs, xmlAbs]);
    if (err) { failures++; console.error(`FAILED: ${err}`); }
    else console.error(`ok (${((Date.now() - t0) / 1000).toFixed(1)}s)`);
  }
} catch (e) {
  console.error(e.message);
  failures++;
} finally {
  ws.close();
}
process.exit(failures ? 1 : 0);
