import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, "..");

const targetArg = process.argv[2];
const PLUGIN_ROOT = targetArg
  ? path.resolve(process.cwd(), targetArg)
  : path.join(REPO_ROOT, "plugins", "roblox-devkit");

const failures = [];
let checkCount = 0;

function fail(scope, message) {
  failures.push(`[${scope}] ${message}`);
}

function readUtf8NoBom(filePath, scope) {
  const buf = fs.readFileSync(filePath);
  if (buf.length >= 3 && buf[0] === 0xef && buf[1] === 0xbb && buf[2] === 0xbf) {
    fail(scope, `UTF-8 BOM detected in ${path.relative(PLUGIN_ROOT, filePath)}`);
  }
  return buf.toString("utf8");
}

function parseJsonFile(filePath, scope) {
  if (!fs.existsSync(filePath)) {
    fail(scope, `Missing required file: ${path.relative(PLUGIN_ROOT, filePath)}`);
    return null;
  }
  const raw = readUtf8NoBom(filePath, scope);
  try {
    return JSON.parse(raw);
  } catch (err) {
    fail(scope, `Invalid JSON in ${path.relative(PLUGIN_ROOT, filePath)}: ${err.message}`);
    return null;
  }
}

function walkFiles(dir) {
  const out = [];
  if (!fs.existsSync(dir)) {
    return out;
  }
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      out.push(...walkFiles(full));
    } else if (entry.isFile()) {
      out.push(full);
    }
  }
  return out;
}

function stripQuotes(str) {
  if ((str.startsWith('"') && str.endsWith('"')) || (str.startsWith("'") && str.endsWith("'"))) {
    return str.slice(1, -1);
  }
  return str;
}

function parseSimpleYamlFrontmatter(text) {
  const normalized = text.replace(/\r\n/g, "\n");
  if (!normalized.startsWith("---\n")) {
    return { hasFrontmatter: false, data: {}, body: normalized };
  }
  const endIdx = normalized.indexOf("\n---\n", 4);
  if (endIdx === -1) {
    return { hasFrontmatter: true, parseError: "Unterminated YAML frontmatter", data: {}, body: "" };
  }
  const yamlBlock = normalized.slice(4, endIdx);
  const body = normalized.slice(endIdx + 5);
  const lines = yamlBlock.split("\n");
  const data = {};

  let i = 0;
  while (i < lines.length) {
    const line = lines[i];
    if (!line.trim() || line.trim().startsWith("#")) {
      i++;
      continue;
    }
    const keyMatch = /^([A-Za-z0-9_-]+):(.*)$/.exec(line);
    if (!keyMatch) {
      i++;
      continue;
    }
    const key = keyMatch[1];
    const rest = keyMatch[2].trim();

    if (rest === "" || rest === ">-" || rest === "|-" || rest === ">" || rest === "|") {
      if (rest === "" && i + 1 < lines.length && /^\s+-\s+/.test(lines[i + 1])) {
        const items = [];
        i++;
        while (i < lines.length && /^\s+-\s+(.*)$/.test(lines[i])) {
          const itemMatch = /^\s+-\s+(.*)$/.exec(lines[i]);
          items.push(stripQuotes(itemMatch[1].trim()));
          i++;
        }
        data[key] = items;
        continue;
      }

      const blockLines = [];
      i++;
      while (i < lines.length && (/^\s+/.test(lines[i]) || lines[i].trim() === "")) {
        blockLines.push(lines[i].trim());
        i++;
      }
      data[key] = blockLines.filter(Boolean).join(" ").trim();
      continue;
    }

    if (rest.startsWith("[") && rest.endsWith("]")) {
      const inner = rest.slice(1, -1).trim();
      data[key] = inner ? inner.split(",").map((v) => stripQuotes(v.trim())).filter(Boolean) : [];
      i++;
      continue;
    }

    if (rest === "true") {
      data[key] = true;
    } else if (rest === "false") {
      data[key] = false;
    } else {
      data[key] = stripQuotes(rest);
    }
    i++;
  }

  return { hasFrontmatter: true, data, body };
}

function lineCount(text) {
  const normalized = text.replace(/\r\n/g, "\n");
  if (normalized.length === 0) {
    return 0;
  }
  const stripped = normalized.endsWith("\n") ? normalized.slice(0, -1) : normalized;
  return stripped.split("\n").length;
}

// 1. Plugin root & BOM check
checkCount++;
if (!fs.existsSync(PLUGIN_ROOT) || !fs.statSync(PLUGIN_ROOT).isDirectory()) {
  fail("root", `Plugin directory does not exist: ${PLUGIN_ROOT}`);
} else {
  const checkedExts = new Set([".json", ".md", ".mjs", ".js", ".cjs"]);
  for (const filePath of walkFiles(PLUGIN_ROOT)) {
    if (checkedExts.has(path.extname(filePath).toLowerCase())) {
      readUtf8NoBom(filePath, "bom");
    }
  }
}

// 2. plugin.json
checkCount++;
const ALLOWED_PLUGIN_KEYS = new Set([
  "name",
  "description",
  "logo",
  "suggestedPrompts",
  "displayName",
  "version",
  "author",
  "homepage",
  "repository",
  "disabled",
]);
const pluginJson = parseJsonFile(path.join(PLUGIN_ROOT, "plugin.json"), "plugin.json");
if (pluginJson && typeof pluginJson === "object" && !Array.isArray(pluginJson)) {
  for (const key of Object.keys(pluginJson)) {
    if (!ALLOWED_PLUGIN_KEYS.has(key)) {
      fail("plugin.json", `Disallowed top-level key '${key}'`);
    }
  }
  const dirName = path.basename(PLUGIN_ROOT);
  if (typeof pluginJson.name !== "string" || !/^[a-z0-9]+(-[a-z0-9]+)*$/.test(pluginJson.name)) {
    fail("plugin.json", "name must be lowercase kebab-case matching ^[a-z0-9]+(-[a-z0-9]+)*$");
  } else if (pluginJson.name !== dirName) {
    fail("plugin.json", `name '${pluginJson.name}' should match directory name '${dirName}'`);
  }
  if (typeof pluginJson.description !== "string" || pluginJson.description.trim().length === 0) {
    fail("plugin.json", "description must be a non-empty string");
  }
  if (pluginJson.suggestedPrompts !== undefined) {
    if (
      !Array.isArray(pluginJson.suggestedPrompts) ||
      pluginJson.suggestedPrompts.length < 1 ||
      pluginJson.suggestedPrompts.length > 3 ||
      pluginJson.suggestedPrompts.some((p) => typeof p !== "string" || p.trim().length === 0)
    ) {
      fail("plugin.json", "suggestedPrompts must be an array of 1..3 non-empty strings");
    }
  }
}

// 3. No Windows-only mcp_config.json (optional in mobile cloud edition)
checkCount++;
const mcpPath = path.join(PLUGIN_ROOT, "mcp_config.json");
if (fs.existsSync(mcpPath)) {
  const rawMcp = readUtf8NoBom(mcpPath, "mcp_config.json");
  if (/cmd\.exe|LOCALAPPDATA|mcp\.bat/i.test(rawMcp)) {
    fail("mcp_config.json", "Windows-only Studio MCP entries are not allowed in roblox-devkit-mobile");
  }
}

// 4. hooks.json & safety-gate.mjs
checkCount++;
if (fs.existsSync(path.join(PLUGIN_ROOT, "hooks", "hooks.json"))) {
  fail("hooks.json", "Found hooks/hooks.json; native plugins MUST place hooks.json at plugin root");
}
const hooksJson = parseJsonFile(path.join(PLUGIN_ROOT, "hooks.json"), "hooks.json");
const VALID_HOOK_EVENTS = new Set([
  "SessionStart",
  "PreToolUse",
  "PostToolUse",
  "PreInvocation",
  "PostInvocation",
  "Stop",
]);
const referencedHookScripts = new Set();

function validateHookHandler(handler, label) {
  if (!handler || typeof handler !== "object" || typeof handler.command !== "string" || !handler.command.trim()) {
    fail("hooks.json", `${label} handler requires a non-empty 'command' string`);
    return;
  }
  const match = /\.\/[^\s"']+\.mjs\b/.exec(handler.command);
  if (match) {
    const scriptPath = path.resolve(PLUGIN_ROOT, match[0]);
    if (!fs.existsSync(scriptPath)) {
      fail("hooks.json", `${label} referenced script not found: ${match[0]}`);
    } else {
      referencedHookScripts.add(scriptPath);
    }
  }
}

if (hooksJson && typeof hooksJson === "object" && !Array.isArray(hooksJson)) {
  for (const [hookName, hookCfg] of Object.entries(hooksJson)) {
    if (!hookCfg || typeof hookCfg !== "object") {
      fail("hooks.json", `Hook '${hookName}' must be an object`);
      continue;
    }
    for (const [key, entries] of Object.entries(hookCfg)) {
      if (key === "enabled") continue;
      if (!VALID_HOOK_EVENTS.has(key)) {
        fail("hooks.json", `Unsupported hook event '${key}' in '${hookName}'`);
        continue;
      }
      if (!Array.isArray(entries)) {
        fail("hooks.json", `${hookName}.${key} must be an array`);
        continue;
      }
      if (key === "PreToolUse" || key === "PostToolUse") {
        for (const group of entries) {
          if (!group || typeof group !== "object" || typeof group.matcher !== "string") {
            fail("hooks.json", `${hookName}.${key} entries must have a string 'matcher'`);
            continue;
          }
          if (group.matcher.trim() === "" || group.matcher.trim() === "*") {
            fail("hooks.json", `${hookName}.${key} matcher cannot be empty or "*"`);
          }
          if (!Array.isArray(group.hooks) || group.hooks.length === 0) {
            fail("hooks.json", `${hookName}.${key} group must have non-empty 'hooks' array`);
            continue;
          }
          for (const handler of group.hooks) {
            validateHookHandler(handler, `${hookName}.${key}`);
          }
        }
      } else {
        for (const handler of entries) {
          validateHookHandler(handler, `${hookName}.${key}`);
        }
      }
    }
  }
}

for (const scriptPath of referencedHookScripts) {
  const syntax = spawnSync(process.execPath, ["--check", scriptPath], { encoding: "utf8" });
  if (syntax.status !== 0) {
    fail("hooks.json", `node --check failed for ${path.relative(PLUGIN_ROOT, scriptPath)}: ${syntax.stderr}`);
  }
}

// Live behavioral tests for mobile safety-gate.mjs
checkCount++;
const safetyGatePath = path.join(PLUGIN_ROOT, "scripts", "hooks", "safety-gate.mjs");
if (!fs.existsSync(safetyGatePath)) {
  fail("safety-gate", "Missing scripts/hooks/safety-gate.mjs");
} else {
  const runGate = (stdinText) =>
    spawnSync(process.execPath, [safetyGatePath], {
      input: stdinText,
      encoding: "utf8",
      cwd: PLUGIN_ROOT,
    });

  const assertGate = (label, payload, expectedDecision) => {
    const input = typeof payload === "string" ? payload : JSON.stringify(payload);
    const res = runGate(input);
    if (res.status !== 0) {
      fail("safety-gate", `${label}: expected exit 0, got ${res.status} (${res.stderr})`);
      return;
    }
    let parsed;
    try {
      parsed = JSON.parse((res.stdout || "").trim());
    } catch {
      fail("safety-gate", `${label}: invalid stdout JSON: ${res.stdout}`);
      return;
    }
    if (!parsed || parsed.decision !== expectedDecision) {
      fail("safety-gate", `${label}: expected decision='${expectedDecision}', got ${JSON.stringify(parsed)}`);
    }
  };

  assertGate(
    "benign run_command",
    { hookEventName: "PreToolUse", cwd: REPO_ROOT, toolCall: { name: "run_command", args: { CommandLine: "git status" } } },
    "ask"
  );
  assertGate("malformed stdin", "{bad-json", "ask");
  assertGate(
    "open-cloud doctor ask",
    {
      hookEventName: "PreToolUse",
      cwd: REPO_ROOT,
      toolCall: { name: "run_command", args: { CommandLine: "node scripts/cloud/open-cloud.mjs doctor" } },
    },
    "ask"
  );
  assertGate(
    "open-cloud test publish ask",
    {
      hookEventName: "PreToolUse",
      cwd: REPO_ROOT,
      toolCall: { name: "run_command", args: { CommandLine: "node scripts/cloud/open-cloud.mjs publish --target test" } },
    },
    "ask"
  );
  assertGate(
    "open-cloud prod publish force_ask",
    {
      hookEventName: "PreToolUse",
      cwd: REPO_ROOT,
      toolCall: { name: "run_command", args: { CommandLine: "node scripts/cloud/open-cloud.mjs publish --target prod" } },
    },
    "force_ask"
  );
  assertGate(
    "open-cloud prod publish dry-run ask",
    {
      hookEventName: "PreToolUse",
      cwd: REPO_ROOT,
      toolCall: { name: "run_command", args: { CommandLine: "node scripts/cloud/open-cloud.mjs publish --target prod --dry-run" } },
    },
    "ask"
  );
  assertGate(
    "open-cloud upload-mesh force_ask",
    {
      hookEventName: "PreToolUse",
      cwd: REPO_ROOT,
      toolCall: { name: "run_command", args: { CommandLine: "node scripts/cloud/open-cloud.mjs upload-mesh assets/exports/crate.glb --name Crate" } },
    },
    "force_ask"
  );
  assertGate(
    "open-cloud upload mp4 deny",
    {
      hookEventName: "PreToolUse",
      cwd: REPO_ROOT,
      toolCall: { name: "run_command", args: { CommandLine: "node scripts/cloud/open-cloud.mjs upload-mesh clip.mp4 --name Clip" } },
    },
    "deny"
  );
  assertGate(
    "gemini-api paid media deny",
    {
      hookEventName: "PreToolUse",
      cwd: REPO_ROOT,
      toolCall: {
        name: "call_mcp_tool",
        args: { ServerName: "gemini-api_gemini-api-docs", ToolName: "generate_image", Arguments: { model: "imagen-4" } },
      },
    },
    "deny"
  );
  assertGate(
    "git push --force force_ask",
    { hookEventName: "PreToolUse", cwd: REPO_ROOT, toolCall: { name: "run_command", args: { CommandLine: "git push origin main --force" } } },
    "force_ask"
  );
  assertGate(
    "asphalt sync cloud force_ask",
    { hookEventName: "PreToolUse", cwd: REPO_ROOT, toolCall: { name: "run_command", args: { CommandLine: "asphalt sync cloud" } } },
    "force_ask"
  );
  assertGate(
    "asphalt sync cloud --dry-run ask",
    { hookEventName: "PreToolUse", cwd: REPO_ROOT, toolCall: { name: "run_command", args: { CommandLine: "asphalt sync cloud --dry-run" } } },
    "ask"
  );
}

// 5. rules/
checkCount++;
const rulesDir = path.join(PLUGIN_ROOT, "rules");
const agentsRulePath = path.join(rulesDir, "AGENTS.md");
if (!fs.existsSync(agentsRulePath)) {
  fail("rules", "Missing required rules/AGENTS.md");
} else {
  const raw = readUtf8NoBom(agentsRulePath, "rules");
  const norm = raw.replace(/\r\n/g, "\n");
  if (norm.startsWith("---\n")) {
    fail("rules", "rules/AGENTS.md must not include YAML frontmatter");
  }
  const lines = lineCount(raw);
  if (lines >= 30) {
    fail("rules", `rules/AGENTS.md must be < 30 lines (got ${lines})`);
  }
  const bytes = Buffer.byteLength(raw, "utf8");
  if (bytes >= 24000) {
    fail("rules", `rules/AGENTS.md must be < 24000 bytes (got ${bytes})`);
  }
}

// 6. skills/
checkCount++;
const REQUIRED_SKILLS = ["roblox-dev-loop", "roblox-world-build", "roblox-perf-qa"];
const skillsDir = path.join(PLUGIN_ROOT, "skills");
if (!fs.existsSync(skillsDir)) {
  fail("skills", "Missing skills/ directory");
} else {
  for (const requiredSkill of REQUIRED_SKILLS) {
    if (!fs.existsSync(path.join(skillsDir, requiredSkill, "SKILL.md"))) {
      fail("skills", `Missing required skill: skills/${requiredSkill}/SKILL.md`);
    }
  }

  for (const entry of fs.readdirSync(skillsDir, { withFileTypes: true })) {
    if (!entry.isDirectory()) continue;
    const skillDir = path.join(skillsDir, entry.name);
    const skillMdPath = path.join(skillDir, "SKILL.md");
    if (!fs.existsSync(skillMdPath)) {
      fail("skills", `Skill folder skills/${entry.name} is missing SKILL.md`);
      continue;
    }
    const raw = readUtf8NoBom(skillMdPath, "skills");
    const lines = lineCount(raw);
    if (lines >= 100) {
      fail("skills", `skills/${entry.name}/SKILL.md must be < 100 lines (got ${lines})`);
    }
    const parsed = parseSimpleYamlFrontmatter(raw);
    if (!parsed.hasFrontmatter || parsed.parseError) {
      fail("skills", `skills/${entry.name}/SKILL.md missing or invalid YAML frontmatter`);
    } else {
      if (parsed.data.name !== entry.name) {
        fail("skills", `skills/${entry.name}/SKILL.md frontmatter name '${parsed.data.name}' must match folder '${entry.name}'`);
      }
      if (typeof parsed.data.description !== "string" || parsed.data.description.trim().length === 0) {
        fail("skills", `skills/${entry.name}/SKILL.md frontmatter description must be non-empty`);
      }
    }

    const linkRe = /\[[^\]]+\]\((\.\/[^)#\s]+)(?:#[^)]*)?\)/g;
    let linkMatch;
    while ((linkMatch = linkRe.exec(raw)) !== null) {
      const target = path.resolve(skillDir, linkMatch[1]);
      if (!fs.existsSync(target)) {
        fail("skills", `skills/${entry.name}/SKILL.md broken relative link: ${linkMatch[1]}`);
      }
    }

    for (const mdFile of walkFiles(skillDir).filter((f) => f.endsWith(".md"))) {
      const mdText = readUtf8NoBom(mdFile, "skills");
      const mdLines = mdText.split(/\r?\n/);
      for (const line of mdLines) {
        if (/\bif\s+__DEV_BUILD__\s+then\b/.test(line) && !/never\s+(?:bare|write\s+bare)/i.test(line)) {
          fail("skills", `Bare 'if __DEV_BUILD__ then' found in ${path.relative(PLUGIN_ROOT, mdFile)}`);
        }
        if (/\b__STUDIO_DEV__\b/.test(line)) {
          fail("skills", `Legacy __STUDIO_DEV__ found in ${path.relative(PLUGIN_ROOT, mdFile)}`);
        }
      }
    }
  }
}

// 7. agents/
checkCount++;
const VERIFIED_TOOLS = new Set([
  "read_file",
  "write_file",
  "edit_file",
  "run_command",
  "call_mcp_tool",
  "search_web",
  "list_resources",
  "read_resource",
  "invoke_subagent",
  "send_message",
  "schedule",
  "manage_task",
  "update_focus",
  "update_steps",
  "ask_question",
  "generate_image",
]);
const VALID_MODELS = new Set(["inherit", "flash_lite", "flash", "pro"]);
const VALID_EXEC_POLICIES = new Set(["off", "auto", "eager", "sandbox"]);
const agentsDir = path.join(PLUGIN_ROOT, "agents");
const luauImplPath = path.join(agentsDir, "luau-implementer.md");

if (!fs.existsSync(luauImplPath)) {
  fail("agents", "Missing required agents/luau-implementer.md");
}
if (fs.existsSync(agentsDir)) {
  for (const file of fs.readdirSync(agentsDir)) {
    if (!file.endsWith(".md")) continue;
    const agentPath = path.join(agentsDir, file);
    const raw = readUtf8NoBom(agentPath, "agents");
    const parsed = parseSimpleYamlFrontmatter(raw);
    if (!parsed.hasFrontmatter || parsed.parseError) {
      fail("agents", `agents/${file} missing or invalid YAML frontmatter`);
      continue;
    }
    const { data } = parsed;
    if (typeof data.name !== "string" || !data.name.trim()) {
      fail("agents", `agents/${file} missing frontmatter 'name'`);
    }
    if (typeof data.description !== "string" || !data.description.trim()) {
      fail("agents", `agents/${file} missing frontmatter 'description'`);
    }
    if (data.model !== undefined && !VALID_MODELS.has(data.model)) {
      fail("agents", `agents/${file} invalid model '${data.model}'`);
    }
    if (data.commandExecutionPolicy !== undefined && !VALID_EXEC_POLICIES.has(data.commandExecutionPolicy)) {
      fail("agents", `agents/${file} invalid commandExecutionPolicy '${data.commandExecutionPolicy}'`);
    }
    if (!Array.isArray(data.tools) || data.tools.length === 0) {
      fail("agents", `agents/${file} must declare an explicit non-empty 'tools:' array`);
    } else {
      for (const tool of data.tools) {
        if (!VERIFIED_TOOLS.has(tool)) {
          fail("agents", `agents/${file} declares unverified tool '${tool}'`);
        }
      }
    }

    if (file === "luau-implementer.md") {
      const requiredTools = ["read_file", "write_file", "edit_file", "run_command"];
      for (const reqTool of requiredTools) {
        if (!Array.isArray(data.tools) || !data.tools.includes(reqTool)) {
          fail("agents", `agents/luau-implementer.md must include tool '${reqTool}'`);
        }
      }
      if (data.inheritMcp !== false) {
        fail("agents", "agents/luau-implementer.md must set inheritMcp: false");
      }
      if (data.mainAgent !== false) {
        fail("agents", "agents/luau-implementer.md must set mainAgent: false");
      }
    }
  }
}

if (failures.length > 0) {
  console.error(`FAIL: ${failures.length} plugin validation failure(s) across ${checkCount} checks:`);
  for (const msg of failures) {
    console.error(`  - ${msg}`);
  }
  process.exit(1);
}

console.log(`PASS: ${checkCount} plugin validation checks green (${path.relative(REPO_ROOT, PLUGIN_ROOT) || "."}).`);
process.exit(0);
