# clavely

Installs the [clavely](https://github.com/Agustin-Gigena/clavely) secret broker CLI into the Dev Container and can optionally configure the clavely agent skill and MCP server in the project workspace.

The feature installs the CLI from npm with `clavely@<clavelyVersion>` (default `latest`). Project files are written by the feature's `postCreateCommand` after the workspace is mounted; they are never written to `$HOME`.

## Options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `clavelyVersion` | string | `latest` | npm version or dist-tag of clavely to install. |
| `installAgentSkill` | boolean | `false` | Write `.agents/skills/clavely/SKILL.md` and symlinks under `.claude/skills` and `.opencode/skills`. |
| `installMCPServer` | boolean | `false` | Configure the clavely MCP server in project-level harness config files. |
| `mcpHarnesses` | string | `""` | Comma-separated targets: `agents`, `claude`, `codex`, `opencode`, `gemini`, `copilot`, `cursor`, `qwen`, `pi`, `oh-my-pi`, or `all`. Empty writes only `.agents/mcp.json`. |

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

## Project files

- `.agents/skills/clavely/SKILL.md` (canonical skill) plus relative symlinks in `.claude/skills/clavely/SKILL.md` and `.opencode/skills/clavely/SKILL.md`.
- MCP config: `.agents/mcp.json`, `.mcp.json`, `.codex/config.toml`, `opencode.json`, `.gemini/settings.json`, `.github/mcp.json`, `.cursor/mcp.json`, `.qwen/settings.json`, `.pi/mcp.json`, or `.omp/mcp.json` depending on `mcpHarnesses`.

The feature does not create a vault, password, API key, or secret. After the container is created, use `clavely init`, `clavely set`, and `clavely key create` yourself, then add `CLAVELY_API_KEY` to the relevant MCP `env` configuration. Until a key is configured, `clavely mcp` requires owner authentication on `/dev/tty`.

## Documentation

- Feature metadata: `devcontainer-feature.json`
- Lifecycle hook: `/usr/local/share/clavely/apply-project-config.sh` (runs in the project workspace as `remoteUser`)
- Non-secret runtime configuration: `/usr/local/share/clavely/config.env`