# clavely Dev Container Feature Design

**Date:** 2026-12-24

**Repository:** `devcontainer-features`

**Status:** Approved design; implementation plan pending

## Goal

Add a `clavely` Dev Container Feature to `Agustin-Gigena/devcontainer-features` that installs the `clavely` CLI and can optionally configure the clavely agent skill and MCP server inside the **project workspace** (not the user's home directory).

The feature is a single Dev Container Feature named `clavely` in `src/clavely/`, published through the repository's existing GHCR release workflow.

## Non-goals

- Do not initialize a vault, set an owner password, create or read secrets, or create API keys during container build or lifecycle scripts.
- Do not write any skill or MCP configuration to `$HOME` or any user-level harness directory.
- Do not modify the clavely CLI or its npm package in this repository.
- Do not add support for harnesses outside the seven listed below.
- Do not automatically configure `CLAVELY_API_KEY`; the user supplies their own scoped key after installation.
- Do not add a second feature or split CLI/skill/MCP into separate features.

## Feature Metadata

File: `src/clavely/devcontainer-feature.json`

- `id`: `clavely` (must match folder name)
- `name`: `clavely`
- `version`: `1.0.0`
- `description`: Install the clavely secret broker CLI and optionally configure its agent skill and MCP server for the workspace.
- `documentationURL`: `https://github.com/Agustin-Gigena/devcontainer-features/tree/main/src/clavely`
- `licenseURL`: `https://github.com/Agustin-Gigena/devcontainer-features/blob/main/LICENSE`
- `dependsOn`: `ghcr.io/devcontainers/features/node:1` (ensures `node`/`npm` are available; clavely npm package requires Node 18+)
- `options`:
  - `clavelyVersion` — string, default `latest`. Passed to npm as `clavely@<value>`.
  - `installAgentSkill` — boolean, default `false`.
  - `installMCPServer` — boolean, default `false`.
  - `mcpHarnesses` — string, default `""`. Comma-separated harness names or `all`; validated only when `installMCPServer` is true.
- `postCreateCommand`: `/usr/local/share/clavely/apply-project-config.sh`

The lifecycle hook is part of the Feature specification and runs in the project workspace as the container's `remoteUser`. `install.sh` runs at image build time and must not attempt to write to the workspace.

## Files

Feature source:

- `src/clavely/devcontainer-feature.json`
- `src/clavely/install.sh` — POSIX sh build-time installer
- `src/clavely/apply-project-config.sh` — lifecycle wrapper
- `src/clavely/apply-project-config.js` — Node helper for skill/MCP configuration
- `src/clavely/README.md` — feature documentation and examples

Tests:

- `test/clavely/test.sh` — default CLI checks and helper/merge checks
- `test/clavely/scenarios.json` — skill and MCP option scenarios

Repository updates:

- `.github/workflows/test.yaml` — add a `clavely` feature test invocation
- `README.md` — add the feature to the feature list and usage examples

## Options and Validation

Dev Container Feature options are exposed to `install.sh` as uppercase environment variables:

| Option | Env variable | Type | Default |
| --- | --- | --- | --- |
| `clavelyVersion` | `CLAVELYVERSION` | string | `latest` |
| `installAgentSkill` | `INSTALLAGENTSKILL` | boolean | `false` |
| `installMCPServer` | `INSTALLMCPSERVER` | boolean | `false` |
| `mcpHarnesses` | `MCPHARNESSES` | string | `""` |

Validation rules:

- Boolean values are interpreted exactly as the Feature CLI provides them (`true`/`false`).
- `clavelyVersion` is trimmed; empty means `latest`. It is passed as one npm argument, never through shell interpolation.
- `mcpHarnesses` is trimmed, split on commas, and each token is trimmed and lowercased. Empty tokens are discarded. Duplicate tokens are deduplicated.
- Allowed tokens: `agents`, `claude`, `codex`, `opencode`, `gemini`, `copilot`, `cursor`, `qwen`, `all`.
- `all` expands to `agents` plus the seven harnesses. An unknown token is a hard error when `installMCPServer=true`.
- If `installMCPServer=true` and the effective token list is empty, it is equivalent to `agents`.
- If `installMCPServer=false`, `mcpHarnesses` is ignored.
- If `installAgentSkill=false` and `installMCPServer=false`, the post-create hook exits successfully without creating or changing project files.

## Build-Time Installation (`install.sh`)

`install.sh` runs as root during the Dev Container build:

1. Require `node` and `npm`; fail with a clear error if unavailable. The declared Node Feature dependency normally satisfies this.
2. Install clavely globally:

   ```sh
   npm install -g --no-audit --no-fund "clavely@${CLAVELYVERSION:-latest}"
   ```

3. Resolve the installed executable (`command -v clavely`, with a fallback to the npm global bin directory) and verify `clavely --version` succeeds.
4. Copy `apply-project-config.sh` and `apply-project-config.js` into `/usr/local/share/clavely/` and make the shell wrapper executable.
5. Persist non-secret runtime configuration in `/usr/local/share/clavely/config.env`:
   - `CLAVELY_BINARY` — absolute path to the installed CLI
   - `INSTALL_AGENT_SKILL` — normalized `true`/`false`
   - `INSTALL_MCP_SERVER` — normalized `true`/`false`
   - `MCP_HARNESSES` — normalized comma-separated token list (empty when not enabled)
   Values are serialized with shell-safe quoting.
6. Do not create a vault, write to `$HOME`, write project files, or configure MCP/skill during build.

## Project Lifecycle Hook (`postCreateCommand`)

`devcontainer-feature.json` contributes `/usr/local/share/clavely/apply-project-config.sh` as `postCreateCommand`.

- The hook runs from the project workspace root as the configured `remoteUser`.
- `apply-project-config.sh` sources `/usr/local/share/clavely/config.env`, exports the values to the Node helper, and invokes the helper with the current working directory as the project root.
- The hook never reads or writes `$HOME`; all outputs are relative to the project root passed by the workspace.
- The hook is idempotent: running it again produces the same managed files and entries without duplicating configuration.
- The helper supports an explicit project directory argument so tests can exercise it against temporary workspaces.

## Agent Skill Installation

Enabled by `installAgentSkill=true`.

Canonical file:

```text
<project>/.agents/skills/clavely/SKILL.md
```

- Generate content with `<clavely binary> skill` and write it to the canonical path. The command must succeed and produce non-empty output.
- Create parent directories as needed.
- Create or refresh these relative symlinks pointing to the canonical file:
  - `<project>/.claude/skills/clavely/SKILL.md`
  - `<project>/.opencode/skills/clavely/SKILL.md`
- The other supported harnesses already read project-level `.agents/skills` directly:
  - Codex CLI, Gemini CLI, GitHub Copilot CLI, Cursor CLI, and Qwen Code.
- Do not modify or remove other skill directories or files.
- If a symlink destination is missing, create the symlink. If it is a symlink, repoint it to the canonical file. If a regular file or directory exists at the harness destination, leave it untouched and print a warning instead of overwriting user content.
- The canonical `SKILL.md` is managed by the feature and may be replaced with the installed clavely version's skill.

## MCP Configuration

Enabled by `installMCPServer=true` (or the default `agents` target when `mcpHarnesses` is empty).

All MCP entries use:

- command: the absolute resolved `clavely` binary path (`CLAVELY_BINARY`)
- args: `["mcp"]`
- no `CLAVELY_API_KEY`, no secret value, and no placeholder token

If an existing `clavely` entry is merged, preserve unrelated fields in that entry (for example an existing `env` containing `CLAVELY_API_KEY` or a `disabled` flag).

| Token | Project file | Managed shape |
| --- | --- | --- |
| `agents` | `.agents/mcp.json` | JSON, top-level `mcpServers.clavely` |
| `claude` | `.mcp.json` | JSON, top-level `mcpServers.clavely` |
| `codex` | `.codex/config.toml` | TOML managed table `[mcp_servers.clavely]` |
| `opencode` | `opencode.json` | JSON, `mcp.servers.clavely` local server |
| `gemini` | `.gemini/settings.json` | JSON, top-level `mcpServers.clavely` |
| `copilot` | `.github/mcp.json` | JSON, top-level `mcpServers.clavely` |
| `cursor` | `.cursor/mcp.json` | JSON, top-level `mcpServers.clavely` |
| `qwen` | `.qwen/settings.json` | JSON, top-level `mcpServers.clavely` |

### JSON merge rules

For all JSON targets:

1. Create parent directories if missing.
2. If the file does not exist, create a new object with only the managed entry.
3. If the file exists, parse it as strict JSON. If parsing fails, abort before writing any changes for the selected targets.
4. Preserve every unrelated top-level key and every unrelated MCP server entry.
5. Ensure `mcpServers.clavely` is an object with `command` set to `CLAVELY_BINARY` and `args` set to `["mcp"]`. Preserve all other properties on an existing `clavely` object, including `env`.
6. Write pretty-printed JSON with a trailing newline using an atomic temp-file-and-rename write in the same directory.

OpenCode JSON shape:

```json
{
  "mcp": {
    "servers": {
      "clavely": {
        "type": "local",
        "command": ["/usr/local/bin/clavely", "mcp"]
      }
    }
  }
}
```

- Preserve other keys under `mcp`, other servers under `mcp.servers`, and all unrelated top-level keys.
- Preserve other properties on an existing `clavely` object (for example `environment` or `disabled`), updating only `type` and `command`.
- If `opencode.jsonc` exists, do not rewrite or corrupt it; abort the OpenCode target with a clear message explaining that JSONC is not edited by the feature. If `opencode.jsonc` is present alongside `opencode.json`, the same safe abort applies.

### Codex TOML merge rules

Use a clearly marked managed block appended to `.codex/config.toml`:

```toml
# >>> devcontainer-features/clavely >>>
[mcp_servers.clavely]
command = "/usr/local/bin/clavely"
args = ["mcp"]
# <<< devcontainer-features/clavely <<<
```

- If the managed markers exist, replace only the managed block and preserve all other TOML content.
- If an unmanaged `[mcp_servers.clavely]` table already exists, leave the file untouched and print a warning; do not create a duplicate table.
- If the markers are malformed (for example one marker without its pair), abort with a clear error without writing the file.
- Preserve existing unrelated tables, comments, and settings.

## Error Handling and Safety

- The helper validates all requested targets before writing; an invalid JSON config, malformed Codex marker, unsupported OpenCode JSONC layout, or failed `clavely skill` call aborts with a non-zero exit code and does not leave partially written files.
- File writes are atomic per target (temporary file in the same directory, then rename).
- Existing file permissions are preserved where possible; newly created files use normal user-readable/writable permissions.
- The hook must never create, read, or print a secret. It must not write `CLAVELY_API_KEY`.
- The hook must not modify `$HOME`, user-level harness files, the repository's other projects, or unrelated project directories.
- Generated project files are normal workspace files (not automatically committed or ignored); the user may commit them or add them to their own ignore rules.
- If the selected harness config cannot be safely merged, the hook fails with a message naming the file and reason.

## Testing and CI

Feature tests follow the repository's `test/<feature>/test.sh` and `scenarios.json` pattern.

### Default test

`test/clavely/test.sh` checks:

- `clavely --version` succeeds and the binary is on `PATH`.
- `node`/`npm` are present in the test image.
- With default options, no `.agents`, `.claude`, `.opencode`, or MCP config files are created in the workspace.
- Direct helper tests in temporary project directories cover:
  - JSON merge preserves unrelated server entries and an existing `clavely.env.CLAVELY_API_KEY`.
  - Repeated runs are idempotent.
  - Invalid JSON aborts without modifying the existing file.
  - JSONC OpenCode config aborts safely without modification.
  - Codex managed block creation/update and unmanaged `[mcp_servers.clavely]` preservation.
  - Skill canonical file plus relative symlinks; a pre-existing regular destination file is preserved with a warning.
  - Freshly generated MCP configuration files do not include `CLAVELY_API_KEY` (the skill file may mention the variable name in its instructions); an existing `env`/`environment` field on a pre-existing `clavely` entry is preserved.

### Scenarios

`test/clavely/scenarios.json` covers at least:

- `skill_only`: `installAgentSkill=true`, `installMCPServer=false`; verifies canonical skill, symlinks, and no MCP config.
- `mcp_generic`: `installMCPServer=true`, empty `mcpHarnesses`; verifies `.agents/mcp.json` only.
- `mcp_all`: `installMCPServer=true`, `mcpHarnesses="all"`; verifies all eight project config targets.
- `mcp_subset`: `installMCPServer=true`, `mcpHarnesses="claude,codex,opencode,cursor"`; verifies only selected targets are written.

CI in `.github/workflows/test.yaml` adds a `clavely` test run using a base image that already includes Node/npm, because local feature tests do not resolve `dependsOn` automatically. For example:

```sh
devcontainer features test --features clavely \
  --base-image mcr.microsoft.com/devcontainers/javascript-node:1-20-bookworm .
```

The existing `validate.yml` validates `devcontainer-feature.json`; the existing manual `release.yaml` publishes the feature and generated documentation to GHCR.

## Documentation

- Add `src/clavely/README.md` with feature description, options table, project-file behavior, examples, and the manual `CLAVELY_API_KEY` step.
- Update root `README.md` feature list and add a `devcontainer.json` example:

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

- Document that the feature writes project-level files during `postCreateCommand` (not at image build), that the user must create a scoped API key separately with `clavely key create ...`, and that the feature does not create a vault or secret.
- Note that `mcpHarnesses` empty means the generic `.agents/mcp.json` target.

## Release and Versioning

- The feature starts at `1.0.0`; future releases follow SemVer and use the repository's existing GHCR release workflow (`release.yaml`).
- The `clavelyVersion` option defaults to `latest`; users pin a specific clavely version for reproducible builds.
- This spec is stored at `docs/superpowers/specs/2026-12-24-clavely-devcontainer-feature-design.md` and committed with the feature work.
