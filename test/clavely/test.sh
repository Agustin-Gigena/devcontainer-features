#!/bin/bash
set -e

source dev-container-features-test-lib

check "clavely binary is on PATH" sh -c 'command -v clavely'
check "clavely version runs" clavely --version
check "node is available" node --version
check "npm is available" npm --version
check "default install does not create project skill" test ! -e .agents/skills/clavely/SKILL.md
check "default install does not create project MCP config" test ! -e .agents/mcp.json
check "helper wrapper is installed" test -x /usr/local/share/clavely/apply-project-config.sh
    node "$(dirname "$0")/helper_tests.js" "$(command -v clavely)"

reportResults