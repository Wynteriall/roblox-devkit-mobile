const ASK_RESPONSE = JSON.stringify({ decision: "ask" }) + "\n";

function emit(result) {
  process.stdout.write(JSON.stringify(result) + "\n");
}

function parseMaybeJson(value) {
  if (value && typeof value === "object") {
    return value;
  }
  if (typeof value === "string") {
    try {
      const parsed = JSON.parse(value);
      return parsed && typeof parsed === "object" ? parsed : {};
    } catch {
      return {};
    }
  }
  return {};
}

const PAID_GEMINI_MEDIA_RE =
  /\b(imagen|veo|lyria|genie-4|nano-banana|flash-image|pro-image|gemini-omni|generate_image|generate_video|generate_music)\b/i;

const PAID_GEMINI_CLI_RE =
  /\b(imagen|veo|lyria|genie-4|nano-banana|gemini-[0-9.]+-(?:flash|pro)-image|gemini-omni)\b/i;

function evaluateMcpTool(args) {
  const serverName = String(args.ServerName ?? "");
  const toolName = String(args.ToolName ?? "");
  const mcpArgs = parseMaybeJson(args.Arguments);

  if (/gemini-api/i.test(serverName)) {
    const serialized = `${toolName} ${JSON.stringify(mcpArgs)}`;
    if (PAID_GEMINI_MEDIA_RE.test(serialized)) {
      return {
        decision: "deny",
        reason: "Blocked: Paid Gemini media models (image/video/music) violate the $0 constraint.",
      };
    }
  }

  return null;
}

function evaluateRunCommand(args) {
  const cmd = String(args.CommandLine ?? "");

  if (
    (/\b(open-cloud\.mjs|open_cloud|apis\.roblox\.com\/assets|asphalt)\b/i.test(cmd) &&
      (/\.(mp4|mov)\b/i.test(cmd) || /"assetType"\s*:\s*"Video"/i.test(cmd))) ||
    (/assetType\s*=\s*["']?Video\b/i.test(cmd) && /\.(mp4|mov)\b/i.test(cmd))
  ) {
    return {
      decision: "deny",
      reason: "Blocked: Roblox .mp4/.mov Video uploads cost 2,000 Robux each and violate the $0 constraint.",
    };
  }

  if (PAID_GEMINI_CLI_RE.test(cmd)) {
    return {
      decision: "deny",
      reason: "Blocked: Paid Gemini media model invocation violates the $0 constraint.",
    };
  }

  if (/\bopen-cloud\.mjs\b/i.test(cmd) && !/--dry-run\b/i.test(cmd)) {
    if (/\bpublish\b/i.test(cmd) && /--target\s+prod\b/i.test(cmd)) {
      return {
        decision: "force_ask",
        reason: "Confirm production Open Cloud publish (--target prod): updates the public Roblox place.",
      };
    }
    if (/\bupload-mesh\b/i.test(cmd)) {
      return {
        decision: "force_ask",
        reason: "Confirm Open Cloud mesh upload: consumes Roblox monthly asset upload quota.",
      };
    }
  }

  if (/\basphalt\s+sync\s+cloud\b/i.test(cmd) && !/--dry-run\b/i.test(cmd)) {
    return {
      decision: "force_ask",
      reason: "Confirm 'asphalt sync cloud': uploads assets and consumes Roblox Cloud quota.",
    };
  }

  if (/\bgit\s+push\b/i.test(cmd) && /(--force\b|--force-with-lease\b|(?:\s|^)-f\b)/.test(cmd)) {
    return {
      decision: "force_ask",
      reason: "Confirm force git push: rewrites remote Git history.",
    };
  }

  return null;
}

async function main() {
  const chunks = [];
  for await (const chunk of process.stdin) {
    chunks.push(chunk);
  }
  const raw = Buffer.concat(chunks).toString("utf8").trim();
  if (!raw) {
    process.stdout.write(ASK_RESPONSE);
    return;
  }

  let payload;
  try {
    payload = JSON.parse(raw);
  } catch {
    process.stdout.write(ASK_RESPONSE);
    return;
  }

  const toolCall = payload && typeof payload === "object" ? payload.toolCall : null;
  const toolName = toolCall && typeof toolCall.name === "string" ? toolCall.name : "";
  const args = toolCall && toolCall.args && typeof toolCall.args === "object" ? toolCall.args : {};

  let decision = null;
  if (toolName === "call_mcp_tool") {
    decision = evaluateMcpTool(args);
  } else if (toolName === "run_command") {
    decision = evaluateRunCommand(args);
  }

  if (decision) {
    emit(decision);
  } else {
    process.stdout.write(ASK_RESPONSE);
  }
}

main().catch(() => {
  process.stdout.write(ASK_RESPONSE);
});
