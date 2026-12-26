#!/bin/bash
set -e
source dev-container-features-test-lib

for f in .agents/mcp.json .mcp.json .codex/config.toml opencode.json .gemini/settings.json .github/mcp.json .cursor/mcp.json .qwen/settings.json .pi/mcp.json .omp/mcp.json; do
    check "mcp file exists: $f" test -f "$f"
done
check "all generated json configs avoid API key value" node -e 'const fs=require("fs");for(const f of [".agents/mcp.json",".mcp.json","opencode.json",".gemini/settings.json",".github/mcp.json",".cursor/mcp.json",".qwen/settings.json",".pi/mcp.json",".omp/mcp.json"]){if(fs.readFileSync(f,"utf8").includes("CLAVELY_API_KEY"))process.exit(1)}'
check "opencode mcp has local clavely server" node -e 'const fs=require("fs");const p=JSON.parse(fs.readFileSync("opencode.json","utf8"));const c=p.mcp?.servers?.clavely;if(c?.type!=="local"||!Array.isArray(c.command)||c.command.length!==2||c.command[1]!=="mcp")process.exit(1)'
check "codex managed table present" grep -q '^\[mcp_servers\.clavely\]$' .codex/config.toml
check "codex marker present" grep -q '^# >>> devcontainer-features/clavely >>>$' .codex/config.toml
check "claude skill symlink exists" test -L .claude/skills/clavely/SKILL.md

reportResults
