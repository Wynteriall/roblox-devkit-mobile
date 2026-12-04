#!/usr/bin/env node
/**
 * Zero-dependency Roblox Open Cloud CLI for phone-first development.
 *
 * Subcommands:
 *   publish      Build & upload .rbxl to a Private Test Place or Public Release Place
 *   test-server  Execute a Luau smoke/integration test on Roblox cloud servers
 *   upload-mesh  Upload a headless Blender .glb/.fbx/.rbxm model and update Meshes.luau
 *   quotas       Inspect remaining free monthly Roblox asset upload quotas
 *
 * Environment:
 *   ROBLOX_OPEN_CLOUD_API_KEY  Required for all non-dry-run API calls (never commit to Git)
 *   ROBLOX_CREATOR_ID          Optional override for roblox-cloud.json creatorId
 *   ROBLOX_UNIVERSE_ID         Optional override for roblox-cloud.json universeId
 *   ROBLOX_TEST_PLACE_ID       Optional override for roblox-cloud.json testPlaceId
 *   ROBLOX_PROD_PLACE_ID       Optional override for roblox-cloud.json prodPlaceId
 */

import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const PROJECT_ROOT = path.resolve(__dirname, "..", "..");

function printHelp() {
  console.log(`Usage: node scripts/cloud/open-cloud.mjs <command> [options]

Commands:
  publish [--target test|prod] [--skip-build] [--rbxl PATH] [--dry-run]
  test-server [SCRIPT_PATH] [--target test|prod] [--version N] [--timeout 60] [--dry-run]
  upload-mesh <FILE_PATH> --name <NAME> [--description TEXT] [--dry-run]
  quotas [--dry-run]

Common overrides:
  --universe-id ID    --place-id ID    --creator-id ID    --creator-type user|group
`);
}

function parseArgs(argv) {
  const positionals = [];
  const flags = {};
  for (let i = 0; i < argv.length; i++) {
    const token = argv[i];
    if (token === "-h" || token === "--help") {
      flags.help = true;
    } else if (token.startsWith("--")) {
      const key = token.slice(2);
      const next = argv[i + 1];
      if (next !== undefined && !next.startsWith("--")) {
        flags[key] = next;
        i++;
      } else {
        flags[key] = true;
      }
    } else {
      positionals.push(token);
    }
  }
  return { command: positionals[0] || "", args: positionals.slice(1), flags };
}

function loadConfig(flags) {
  const cfgPath = path.join(PROJECT_ROOT, "roblox-cloud.json");
  let fileCfg = {};
  if (fs.existsSync(cfgPath)) {
    fileCfg = JSON.parse(fs.readFileSync(cfgPath, "utf8"));
  }
  const num = (val, fallback = 0) => {
    const n = Number(val);
    return Number.isFinite(n) && n > 0 ? Math.trunc(n) : fallback;
  };
  return {
    creatorType: String(flags["creator-type"] || process.env.ROBLOX_CREATOR_TYPE || fileCfg.creatorType || "user"),
    creatorId: num(flags["creator-id"] || process.env.ROBLOX_CREATOR_ID, num(fileCfg.creatorId, 0)),
    universeId: num(flags["universe-id"] || process.env.ROBLOX_UNIVERSE_ID, num(fileCfg.universeId, 0)),
    testPlaceId: num(flags["place-id"] || process.env.ROBLOX_TEST_PLACE_ID, num(fileCfg.testPlaceId, 0)),
    prodPlaceId: num(flags["place-id"] || process.env.ROBLOX_PROD_PLACE_ID, num(fileCfg.prodPlaceId, 0)),
  };
}

function requireApiKey() {
  const key = process.env.ROBLOX_OPEN_CLOUD_API_KEY || process.env.ASPHALT_API_KEY || "";
  if (!key.trim()) {
    console.error("FAIL: Missing ROBLOX_OPEN_CLOUD_API_KEY environment variable.");
    process.exit(1);
  }
  return key.trim();
}

function runShell(scriptRelPath) {
  const scriptPath = path.join(PROJECT_ROOT, scriptRelPath);
  const res = spawnSync("bash", [scriptPath], { cwd: PROJECT_ROOT, stdio: "inherit" });
  if (res.status !== 0) {
    console.error(`FAIL: ${scriptRelPath} exited with status ${res.status}`);
    process.exit(res.status || 1);
  }
}

async function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function cmdPublish(cfg, flags) {
  const target = String(flags.target || "test").toLowerCase();
  if (target !== "test" && target !== "prod") {
    console.error(`FAIL: --target must be 'test' or 'prod' (got '${target}')`);
    process.exit(1);
  }

  const placeId = target === "prod" ? cfg.prodPlaceId : cfg.testPlaceId;
  const rbxlPath = flags.rbxl
    ? path.resolve(PROJECT_ROOT, String(flags.rbxl))
    : path.join(PROJECT_ROOT, "dist", target === "prod" ? "release.rbxl" : "dev.rbxl");

  if (!flags["skip-build"]) {
    runShell("scripts/verify.sh");
    runShell(target === "prod" ? "scripts/build-release.sh" : "scripts/build-dev.sh");
  }

  if (!fs.existsSync(rbxlPath)) {
    console.error(`FAIL: Place file not found at ${rbxlPath}`);
    process.exit(1);
  }

  const url = `https://apis.roblox.com/universes/v1/${cfg.universeId}/places/${placeId}/versions?versionType=Published`;
  if (flags["dry-run"]) {
    console.log(`DRY-RUN publish -> POST ${url}`);
    console.log(`  target=${target} rbxl=${path.relative(PROJECT_ROOT, rbxlPath)} bytes=${fs.statSync(rbxlPath).size}`);
    return;
  }

  if (!cfg.universeId || !placeId) {
    console.error(`FAIL: Set universeId and ${target}PlaceId in roblox-cloud.json (or pass --universe-id/--place-id).`);
    process.exit(1);
  }

  const apiKey = requireApiKey();
  const body = fs.readFileSync(rbxlPath);
  const res = await fetch(url, {
    method: "POST",
    headers: {
      "x-api-key": apiKey,
      "Content-Type": "application/octet-stream",
    },
    body,
  });

  const text = await res.text();
  if (!res.ok) {
    console.error(`FAIL: Open Cloud publish HTTP ${res.status}: ${text}`);
    process.exit(1);
  }

  let parsed = {};
  try {
    parsed = JSON.parse(text);
  } catch {
    parsed = { raw: text };
  }

  const version = parsed.versionNumber ?? "unknown";
  console.log(`PASS: Published ${target} build -> version ${version}`);
  console.log(`Play on phone: https://www.roblox.com/games/${placeId}`);
}

async function cmdTestServer(cfg, args, flags) {
  const target = String(flags.target || "test").toLowerCase();
  const placeId = target === "prod" ? cfg.prodPlaceId : cfg.testPlaceId;
  const scriptRel = args[0] || "scripts/cloud/smoke_test.luau";
  const scriptPath = path.resolve(PROJECT_ROOT, scriptRel);

  if (!fs.existsSync(scriptPath)) {
    console.error(`FAIL: Luau test script not found: ${scriptPath}`);
    process.exit(1);
  }

  const scriptSource = fs.readFileSync(scriptPath, "utf8");
  const timeoutSec = Math.max(5, Math.min(300, Number(flags.timeout || 60)));
  const versionPart = flags.version ? `/versions/${Number(flags.version)}` : "";
  const url = `https://apis.roblox.com/cloud/v2/universes/${cfg.universeId}/places/${placeId}${versionPart}/luau-execution-session-tasks`;

  if (flags["dry-run"]) {
    console.log(`DRY-RUN test-server -> POST ${url}`);
    console.log(`  script=${scriptRel} timeout=${timeoutSec}s`);
    return;
  }

  if (!cfg.universeId || !placeId) {
    console.error(`FAIL: Set universeId and ${target}PlaceId in roblox-cloud.json before test-server.`);
    process.exit(1);
  }

  const apiKey = requireApiKey();
  const createRes = await fetch(url, {
    method: "POST",
    headers: {
      "x-api-key": apiKey,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      script: scriptSource,
      timeout: `${timeoutSec}s`,
    }),
  });

  const createText = await createRes.text();
  if (!createRes.ok) {
    console.error(`FAIL: Luau Execution submit HTTP ${createRes.status}: ${createText}`);
    process.exit(1);
  }

  const created = JSON.parse(createText);
  const taskPath = created.path;
  if (!taskPath) {
    console.error(`FAIL: Missing task path in Open Cloud response: ${createText}`);
    process.exit(1);
  }

  const deadline = Date.now() + (timeoutSec + 30) * 1000;
  let taskState = created;
  while (Date.now() < deadline) {
    if (taskState.state === "COMPLETE" || taskState.state === "FAILED") {
      break;
    }
    await sleep(2000);
    const pollRes = await fetch(`https://apis.roblox.com/cloud/v2/${taskPath}`, {
      headers: { "x-api-key": apiKey },
    });
    if (!pollRes.ok) {
      console.error(`FAIL: Luau Execution poll HTTP ${pollRes.status}: ${await pollRes.text()}`);
      process.exit(1);
    }
    taskState = await pollRes.json();
  }

  const logsRes = await fetch(`https://apis.roblox.com/cloud/v2/${taskPath}/logs?view=FLAT`, {
    headers: { "x-api-key": apiKey },
  });
  if (logsRes.ok) {
    const logsJson = await logsRes.json();
    const entries = Array.isArray(logsJson.luauExecutionSessionTaskLogs)
      ? logsJson.luauExecutionSessionTaskLogs
      : [];
    for (const chunk of entries) {
      for (const msg of chunk.messages || []) {
        console.log(`  [cloud] ${msg}`);
      }
    }
  }

  if (taskState.state !== "COMPLETE") {
    console.error(`FAIL: Server test ended in state=${taskState.state}: ${JSON.stringify(taskState.error || {})}`);
    process.exit(1);
  }

  console.log(`PASS: Open Cloud Luau Execution complete (${scriptRel}).`);
  if (taskState.output && taskState.output.results) {
    console.log(`  results: ${JSON.stringify(taskState.output.results)}`);
  }
}

function updateMeshesManifest(assetName, assetId) {
  const manifestPath = path.join(PROJECT_ROOT, "src", "shared", "Generated", "Meshes.luau");
  fs.mkdirSync(path.dirname(manifestPath), { recursive: true });

  const entries = {};
  if (fs.existsSync(manifestPath)) {
    const existing = fs.readFileSync(manifestPath, "utf8");
    const re = /^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*"(rbxassetid:\/\/\d+)"/gm;
    let m;
    while ((m = re.exec(existing)) !== null) {
      entries[m[1]] = m[2];
    }
  }

  const safeKey = assetName.replace(/[^A-Za-z0-9_]/g, "_").replace(/^(\d)/, "_$1");
  entries[safeKey] = `rbxassetid://${assetId}`;

  const keys = Object.keys(entries).sort();
  const lines = [
    "--!strict",
    "-- Generated by scripts/cloud/open-cloud.mjs upload-mesh. Do not edit manually.",
    "",
    "local Meshes = {",
    ...keys.map((k) => `\t${k} = "${entries[k]}",`),
    "}",
    "",
    "return table.freeze(Meshes)",
    "",
  ];
  fs.writeFileSync(manifestPath, lines.join("\n"), "utf8");
  return safeKey;
}

async function cmdUploadMesh(cfg, args, flags) {
  const rawFile = args[0];
  const displayName = String(flags.name || "").trim();
  if (!rawFile || !displayName) {
    console.error("FAIL: Usage: upload-mesh <file.glb|fbx|rbxm> --name <DisplayName>");
    process.exit(1);
  }

  const filePath = path.resolve(PROJECT_ROOT, rawFile);
  const ext = path.extname(filePath).toLowerCase();
  if (ext === ".mp4" || ext === ".mov") {
    console.error("BLOCKED: .mp4/.mov Video uploads cost 2,000 Robux and violate the $0 constraint.");
    process.exit(1);
  }
  const mimeByExt = {
    ".glb": "model/gltf-binary",
    ".fbx": "model/fbx",
    ".rbxm": "model/x-rbxm",
    ".rbxmx": "model/x-rbxmx",
  };
  const contentType = mimeByExt[ext];
  if (!contentType) {
    console.error(`FAIL: Unsupported mesh extension '${ext}'. Use .glb, .fbx, .rbxm, or .rbxmx.`);
    process.exit(1);
  }
  if (!fs.existsSync(filePath)) {
    console.error(`FAIL: File not found: ${filePath}`);
    process.exit(1);
  }

  const creationContext =
    cfg.creatorType === "group"
      ? { creator: { groupId: String(cfg.creatorId) } }
      : { creator: { userId: String(cfg.creatorId) } };

  const requestPayload = {
    assetType: "Model",
    displayName,
    description: String(flags.description || "Uploaded via roblox-devkit-mobile Open Cloud CLI"),
    creationContext,
  };

  if (flags["dry-run"]) {
    console.log("DRY-RUN upload-mesh -> POST https://apis.roblox.com/assets/v1/assets");
    console.log(`  file=${path.relative(PROJECT_ROOT, filePath)} contentType=${contentType}`);
    console.log(`  request=${JSON.stringify(requestPayload)}`);
    return;
  }

  if (!cfg.creatorId) {
    console.error("FAIL: Set creatorId in roblox-cloud.json before upload-mesh.");
    process.exit(1);
  }

  const apiKey = requireApiKey();
  const form = new FormData();
  form.append("request", JSON.stringify(requestPayload));
  form.append("fileContent", new Blob([fs.readFileSync(filePath)], { type: contentType }), path.basename(filePath));

  const uploadRes = await fetch("https://apis.roblox.com/assets/v1/assets", {
    method: "POST",
    headers: { "x-api-key": apiKey },
    body: form,
  });

  const uploadText = await uploadRes.text();
  if (!uploadRes.ok) {
    console.error(`FAIL: Asset upload HTTP ${uploadRes.status}: ${uploadText}`);
    process.exit(1);
  }

  const op = JSON.parse(uploadText);
  const opPath = op.path || (op.operationId ? `operations/${op.operationId}` : "");
  if (!opPath) {
    console.error(`FAIL: Missing operation path in upload response: ${uploadText}`);
    process.exit(1);
  }

  let status = op;
  for (let attempt = 0; attempt < 40; attempt++) {
    if (status.done) break;
    await sleep(2000);
    const pollRes = await fetch(`https://apis.roblox.com/assets/v1/${opPath.replace(/^\/+/, "")}`, {
      headers: { "x-api-key": apiKey },
    });
    if (!pollRes.ok) {
      console.error(`FAIL: Asset poll HTTP ${pollRes.status}: ${await pollRes.text()}`);
      process.exit(1);
    }
    status = await pollRes.json();
  }

  const assetId = status.response && status.response.assetId;
  if (!status.done || !assetId) {
    console.error(`FAIL: Asset upload did not complete cleanly: ${JSON.stringify(status)}`);
    process.exit(1);
  }

  const manifestKey = updateMeshesManifest(displayName, assetId);
  console.log(`PASS: Uploaded '${displayName}' -> rbxassetid://${assetId} (Meshes.${manifestKey})`);
}

async function cmdQuotas(cfg, flags) {
  const scope = cfg.creatorType === "group" ? `groups/${cfg.creatorId}` : `users/${cfg.creatorId}`;
  const url = `https://apis.roblox.com/cloud/v2/${scope}/asset-quotas?maxPageSize=20`;
  if (flags["dry-run"]) {
    console.log(`DRY-RUN quotas -> GET ${url}`);
    return;
  }
  if (!cfg.creatorId) {
    console.error("FAIL: Set creatorId in roblox-cloud.json before checking quotas.");
    process.exit(1);
  }
  const apiKey = requireApiKey();
  const res = await fetch(url, { headers: { "x-api-key": apiKey } });
  const text = await res.text();
  if (!res.ok) {
    console.error(`FAIL: Quotas HTTP ${res.status}: ${text}`);
    process.exit(1);
  }
  console.log(text);
}

async function main() {
  const { command, args, flags } = parseArgs(process.argv.slice(2));
  if (!command || flags.help) {
    printHelp();
    process.exit(0);
  }

  const cfg = loadConfig(flags);
  switch (command) {
    case "publish":
      await cmdPublish(cfg, flags);
      break;
    case "test-server":
      await cmdTestServer(cfg, args, flags);
      break;
    case "upload-mesh":
      await cmdUploadMesh(cfg, args, flags);
      break;
    case "quotas":
      await cmdQuotas(cfg, flags);
      break;
    default:
      console.error(`FAIL: Unknown command '${command}'`);
      printHelp();
      process.exit(1);
  }
}

main().catch((err) => {
  console.error(`FAIL: ${err && err.stack ? err.stack : err}`);
  process.exit(1);
});
