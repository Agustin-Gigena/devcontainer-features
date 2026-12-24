#!/bin/bash
set -e
source dev-container-features-test-lib

check "generic mcp config exists" test -f .agents/mcp.json
check "generic mcp config is valid" node -e 'const fs=require("fs");const p=JSON.parse(fs.readFileSync(".agents/mcp.json","utf8"));if(!p.mcpServers||!p.mcpServers.clavely||!Array.isArray(p.mcpServers.clavely.args))process.exit(1);if(p.mcpServers.clavely.args.join(",")!=="mcp")process.exit(1);if(JSON.stringify(p).includes("CLAVELY_API_KEY"))process.exit(1)'
check "no claude mcp config" test ! -e .mcp.json
check "no codex config" test ! -e .codex/config.toml

reportResults
