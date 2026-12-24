#!/bin/bash
set -e
source dev-container-features-test-lib

check "canonical skill exists" test -f .agents/skills/clavely/SKILL.md
check "canonical skill has clavely name" grep -q '^name: clavely$' .agents/skills/clavely/SKILL.md
check "claude skill symlink exists" test -L .claude/skills/clavely/SKILL.md
check "opencode skill symlink exists" test -L .opencode/skills/clavely/SKILL.md
check "claude symlink is relative" test "$(readlink .claude/skills/clavely/SKILL.md)" = '../../../.agents/skills/clavely/SKILL.md'
check "opencode symlink is relative" test "$(readlink .opencode/skills/clavely/SKILL.md)" = '../../../.agents/skills/clavely/SKILL.md'
check "no generic mcp config" test ! -e .agents/mcp.json

reportResults
