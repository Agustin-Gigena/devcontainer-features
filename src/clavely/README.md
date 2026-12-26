
# clavely (clavely)

Install the clavely secret broker CLI and optionally configure the clavely agent skill and MCP server in the project workspace.

## Example Usage

```json
"features": {
    "ghcr.io/Agustin-Gigena/devcontainer-features/clavely:1": {}
}
```

## Options

| Options Id | Description | Type | Default Value |
|-----|-----|-----|-----|
| clavelyVersion | Version or dist-tag of the clavely npm package to install. | string | latest |
| installAgentSkill | Install the clavely agent skill into the project workspace (.agents/skills/clavely) with symlinks for Claude Code and OpenCode. | boolean | false |
| installMCPServer | Configure the clavely MCP server in project-level harness config files. | boolean | false |
| mcpHarnesses | Comma-separated MCP harnesses (agents, claude, codex, opencode, gemini, copilot, cursor, qwen, pi, oh-my-pi, all). Empty with installMCPServer=true writes only .agents/mcp.json. | string | - |
| importLocalConfig | Import vault.db from a locally mounted clavely config directory into the container's CLAVELY_HOME. Mount the host config directory into the container first (for example at /mnt/clavely). | boolean | false |
| localConfigPath | Container path to the mounted local clavely config directory (or vault.db). Empty auto-detects common mount locations. | string | - |



---

_Note: This file was auto-generated from the [devcontainer-feature.json](https://github.com/Agustin-Gigena/devcontainer-features/blob/main/src/clavely/devcontainer-feature.json).  Add additional notes to a `NOTES.md`._
