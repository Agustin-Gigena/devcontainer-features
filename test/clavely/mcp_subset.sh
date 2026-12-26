#!/bin/bash
set -e
source dev-container-features-test-lib

for f in .mcp.json .codex/config.toml opencode.json .cursor/mcp.json; do
    check "selected mcp file exists: $f" test -f "$f"
done
for f in .agents/mcp.json .gemini/settings.json .github/mcp.json .qwen/settings.json .pi/mcp.json .omp/mcp.json; do
    check "unselected mcp file absent: $f" test ! -e "$f"
done

reportResults
