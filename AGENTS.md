# Roblox Devkit (Mobile Cloud) — Agent Instructions

## Wayfinding & Guardrails

- **Live roots**: Devkit Plugin lives in `plugins/roblox-devkit/`, Starter Kit template in `starter-kit/`, and Linux setup/scaffolder scripts in `scripts/`.
- **Canonical architecture**: Read [docs/architecture/environment-spec.md](docs/architecture/environment-spec.md) for the Studio-free mobile cloud architecture; vocabulary lives in [GLOSSARY.md](GLOSSARY.md) and ADRs in `docs/adr/` (see [ADR 0008](docs/adr/0008-studio-free-cloud-and-phone-first-workflow.md)).
- **Verification**: Run `bash scripts/check-repo.sh` after any repo edit, and `bash scripts/test-starter-kit.sh` after editing `starter-kit/` or `scripts/new-mvp.sh`.

## Standing Constraints

- **Platform**: Roblox only, **Studio-free & phone-first** (Antigravity Linux VM builds/tests/deploys via Roblox Open Cloud; the user directs and playtests on a phone).
- **Budget**: Strictly \$0 — free/open-source Linux CLI tools, free Roblox Open Cloud APIs, and CC0/scrubbed assets only (hard ban on `.mp4`/`.mov` video uploads).
- **Lean Kit Rule**: Build or install only kits, tools, skills, subagents, hooks, packages, and `Devkit/` modules needed by the active **1-Week MVP**; graduate extra pillars from shipped games.
- **Operating Model**: Agent-first, human-sign-off on phone (Antigravity executes code, declarative worlds, lighting, VFX, offline audits, Open Cloud server tests, and test-place deploys autonomously while the user handles creative direction and real-phone playtesting).
- **Shell (Linux bash)**:
  - Keep all scripts POSIX/bash (`set -euo pipefail`, LF line endings, UTF-8 without BOM).
  - Never add Windows `.ps1` scripts or local Studio/Blender GUI MCP assumptions to this mobile repo.
