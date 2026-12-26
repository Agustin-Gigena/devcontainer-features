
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

## Overview

Installs the [clavely](https://github.com/Agustin-Gigena/clavely) secret broker CLI into the Dev Container and can optionally configure the clavely agent skill and MCP server in the project workspace.

The feature installs the CLI from npm with `clavely@<clavelyVersion>` (default `latest`). Project files are written by the feature's `postCreateCommand` after the workspace is mounted; they are never written to `$HOME`.

## Example

```json
{
  "image": "mcr.microsoft.com/devcontainers/javascript-node:1-20-bookworm",
  "features": {
    "ghcr.io/Agustin-Gigena/devcontainer-features/clavely:1": {
      "clavelyVersion": "latest",
      "installAgentSkill": true,
      "installMCPServer": true,
      "mcpHarnesses": "claude,codex"
    }
  }
}
```

## Importing a local vault

A Dev Container cannot read the host filesystem directly. To import an existing local `vault.db`, mount your host clavely config directory into the container and enable `importLocalConfig`:

```json
{
  "image": "mcr.microsoft.com/devcontainers/base:ubuntu",
  "remoteUser": "vscode",
  "features": {
    "ghcr.io/Agustin-Gigena/devcontainer-features/clavely:1": {
      "importLocalConfig": true
    }
  },
  "mounts": [
    "source=${localEnv:HOME}/.config/clavely,target=/mnt/clavely,type=bind,readonly"
  ]
}
```

On macOS use `${localEnv:HOME}/Library/Application Support/clavely` and on Windows use `${localEnv:APPDATA}/clavely` as the host source. You can mount the directory anywhere and set `localConfigPath` to that container path; otherwise the feature checks common locations under `/mnt`, `/host`, `/host-home`, and `/run/host`.

The import copies `vault.db` once into `CLAVELY_HOME` with mode `0600` and does not overwrite an existing container vault. Close clavely on the host (or use a consistent copy) before creating the container so the copied SQLite file is not caught mid-write. **The master key is not in `vault.db`:** clavely stores it in the host OS keyring, and the feature cannot import it. Local-encrypted secrets therefore still require the same master key (`clavely` / `master-key`) in the container keyring; headless containers without a usable Secret Service cannot decrypt them. The feature prints a warning with this limitation when it imports a vault.

## Project files

- `.agents/skills/clavely/SKILL.md` (canonical skill) plus relative symlinks in `.claude/skills/clavely/SKILL.md` and `.opencode/skills/clavely/SKILL.md`.
- MCP config: `.agents/mcp.json`, `.mcp.json`, `.codex/config.toml`, `opencode.json`, `.gemini/settings.json`, `.github/mcp.json`, `.cursor/mcp.json`, `.qwen/settings.json`, `.pi/mcp.json`, or `.omp/mcp.json` depending on `mcpHarnesses`.

The feature does not create a vault, password, API key, or secret. After the container is created, use `clavely init`, `clavely set`, and `clavely key create` yourself, then add `CLAVELY_API_KEY` to the relevant MCP `env` configuration. Until a key is configured, `clavely mcp` requires owner authentication on `/dev/tty`.

---

_Note: This file was auto-generated from the [devcontainer-feature.json](https://github.com/Agustin-Gigena/devcontainer-features/blob/main/src/clavely/devcontainer-feature.json).  Add additional notes to a `NOTES.md`._
