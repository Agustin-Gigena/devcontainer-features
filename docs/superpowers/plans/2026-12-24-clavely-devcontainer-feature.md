# clavely Dev Container Feature Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a `clavely` Dev Container Feature to `Agustin-Gigena/devcontainer-features` that installs the CLI and optionally configures the clavely skill and MCP server inside the project workspace.

**Architecture:** One feature under `src/clavely/`. `install.sh` runs at build time, installs `clavely` from npm, and stores non-secret options plus a Node helper under `/usr/local/share/clavely/`. `devcontainer-feature.json` contributes a `postCreateCommand` that runs in the project workspace as the remote user and applies optional skill/symlink and MCP configuration to project-local files only.

**Tech Stack:** POSIX sh, Node.js 18+, Dev Container Feature specification, GitHub Actions, GHCR.

**Spec:** `docs/superpowers/specs/2026-12-24-clavely-devcontainer-feature-design.md`

## Global Constraints

- Feature id is `clavely`; source lives in `src/clavely/`; feature version starts at `1.0.0`.
- `dependsOn` is `ghcr.io/devcontainers/features/node:1`; the npm package requires Node 18+.
- Build-time `install.sh` installs `clavely@${CLAVELYVERSION:-latest}` with npm, resolves the absolute binary path, copies `apply-project-config.sh` and `apply-project-config.js` to `/usr/local/share/clavely/`, and stores non-secret options in `/usr/local/share/clavely/config.env`. It never writes to `$HOME` or the project workspace.
- `postCreateCommand` is `/usr/local/share/clavely/apply-project-config.sh`; it runs in the project workspace as `remoteUser` and only writes project-local files. Never write `$HOME` files.
- Options: `clavelyVersion` default `latest`; `installAgentSkill` default `false`; `installMCPServer` default `false`; `mcpHarnesses` default `""`. Empty `mcpHarnesses` with `installMCPServer=true` means `agents`; `all` means `agents` plus `claude,codex,opencode,gemini,copilot,cursor,qwen`; unknown tokens fail.
- Never initialize a vault, create/read secrets, create API keys, or write `CLAVELY_API_KEY` into freshly generated config. Preserve an existing `env` or `environment` field on an existing `clavely` entry.
- Canonical project skill is `.agents/skills/clavely/SKILL.md`; relative symlinks in `.claude/skills/clavely/SKILL.md` and `.opencode/skills/clavely/SKILL.md`. Do not overwrite a pre-existing regular file at a symlink destination; warn instead.
- MCP project paths: `agents` -> `.agents/mcp.json`; `claude` -> `.mcp.json`; `codex` -> `.codex/config.toml`; `opencode` -> `opencode.json`; `gemini` -> `.gemini/settings.json`; `copilot` -> `.github/mcp.json`; `cursor` -> `.cursor/mcp.json`; `qwen` -> `.qwen/settings.json`.
- MCP entry command is the absolute resolved `clavely` binary and args are `["mcp"]`. Codex uses a marked `[mcp_servers.clavely]` block; if an unmanaged table exists preserve it and warn.
- JSON config edits must preserve unrelated keys/servers and existing `clavely` fields; invalid JSON, unsupported OpenCode JSONC, or unknown harnesses must fail before writing partial changes.
- Tests must cover default CLI-only behavior, skill/symlink behavior, all MCP targets, generic empty `mcpHarnesses`, JSON merge/idempotence/invalid input, OpenCode JSONC refusal, Codex managed/unmanaged behavior, unknown harnesses, and scenarios/CI.
- Verification commands: `node --check src/clavely/apply-project-config.js`, `node --check test/clavely/helper_tests.js`, `bash -n src/clavely/install.sh test/clavely/test.sh test/clavely/*.sh`, and `devcontainer features test --features clavely --base-image mcr.microsoft.com/devcontainers/javascript-node:1-20-bookworm .`.
- Documentation updates: `src/clavely/README.md`, root `README.md` feature list and example.

---

## Task 1: Feature metadata, npm installer, lifecycle wrapper, and default test

**Files:**
- Create: `src/clavely/devcontainer-feature.json`
- Create: `src/clavely/install.sh`
- Create: `src/clavely/apply-project-config.sh`
- Create: `src/clavely/apply-project-config.js` (initial no-op; replaced in Task 2)
- Create: `test/clavely/test.sh`

**Interfaces:**
- Produces feature options `CLAVELYVERSION`, `INSTALLAGENTSKILL`, `INSTALLMCPSERVER`, `MCPHARNESSES`.
- Produces `/usr/local/share/clavely/config.env` with `CLAVELY_BINARY`, `INSTALL_AGENT_SKILL`, `INSTALL_MCP_SERVER`, `MCP_HARNESSES`.
- Produces `/usr/local/share/clavely/apply-project-config.{sh,js}` and `postCreateCommand`.

- [ ] **Step 1: Write the failing default feature test**

Create `test/clavely/test.sh`:

```bash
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

reportResults
```

- [ ] **Step 2: Run the test to verify failure**

Run:

```sh
devcontainer features test --features clavely --base-image mcr.microsoft.com/devcontainers/javascript-node:1-20-bookworm .
```

Expected: FAIL because `src/clavely` does not exist and `clavely` is not installed.

- [ ] **Step 3: Add feature metadata and installer**

Create `src/clavely/devcontainer-feature.json`:

```json
{
    "name": "clavely",
    "id": "clavely",
    "version": "1.0.0",
    "description": "Install the clavely secret broker CLI and optionally configure its agent skill and MCP server for the project workspace.",
    "documentationURL": "https://github.com/Agustin-Gigena/devcontainer-features/tree/main/src/clavely",
    "licenseURL": "https://github.com/Agustin-Gigena/devcontainer-features/blob/main/LICENSE",
    "dependsOn": {
        "ghcr.io/devcontainers/features/node:1": {}
    },
    "options": {
        "clavelyVersion": {
            "type": "string",
            "default": "latest",
            "description": "Version or dist-tag of the clavely npm package to install."
        },
        "installAgentSkill": {
            "type": "boolean",
            "default": false,
            "description": "Install the clavely agent skill into the project workspace (.agents/skills/clavely) with symlinks for Claude Code and OpenCode."
        },
        "installMCPServer": {
            "type": "boolean",
            "default": false,
            "description": "Configure the clavely MCP server in project-level harness config files."
        },
        "mcpHarnesses": {
            "type": "string",
            "default": "",
            "description": "Comma-separated MCP harnesses (agents, claude, codex, opencode, gemini, copilot, cursor, qwen, all). Empty with installMCPServer=true writes only .agents/mcp.json."
        }
    },
    "postCreateCommand": "/usr/local/share/clavely/apply-project-config.sh"
}
```

Create `src/clavely/install.sh`:

```sh
#!/bin/sh
set -eu

CLAVELY_VERSION="${CLAVELYVERSION:-latest}"
[ -n "$CLAVELY_VERSION" ] || CLAVELY_VERSION=latest
INSTALL_AGENT_SKILL="${INSTALLAGENTSKILL:-false}"
INSTALL_MCP_SERVER="${INSTALLMCPSERVER:-false}"
MCP_HARNESSES="${MCPHARNESSES:-}"

case "$INSTALL_AGENT_SKILL" in
    true|false) ;;
    *) echo "clavely: installAgentSkill must be true or false" >&2; exit 1 ;;
esac
case "$INSTALL_MCP_SERVER" in
    true|false) ;;
    *) echo "clavely: installMCPServer must be true or false" >&2; exit 1 ;;
esac

command -v node >/dev/null 2>&1 || { echo "clavely: node is required" >&2; exit 1; }
command -v npm >/dev/null 2>&1 || { echo "clavely: npm is required" >&2; exit 1; }

echo "Installing clavely@${CLAVELY_VERSION}..."
npm install -g --no-audit --no-fund "clavely@${CLAVELY_VERSION}"

CLAVELY_BINARY="$(command -v clavely 2>/dev/null || true)"
if [ -z "$CLAVELY_BINARY" ] || [ ! -x "$CLAVELY_BINARY" ]; then
    NPM_PREFIX="$(npm config get prefix 2>/dev/null || true)"
    for candidate in "$NPM_PREFIX/bin/clavely" "$NPM_PREFIX/clavely"; do
        if [ -n "$candidate" ] && [ -x "$candidate" ]; then
            CLAVELY_BINARY="$candidate"
            break
        fi
    done
fi
if [ -z "$CLAVELY_BINARY" ] || [ ! -x "$CLAVELY_BINARY" ]; then
    echo "clavely: installed binary not found" >&2
    exit 1
fi
echo "clavely binary: $CLAVELY_BINARY"
"$CLAVELY_BINARY" --version

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALL_DIR="/usr/local/share/clavely"
mkdir -p "$INSTALL_DIR"
cp "$SCRIPT_DIR/apply-project-config.sh" "$INSTALL_DIR/apply-project-config.sh"
cp "$SCRIPT_DIR/apply-project-config.js" "$INSTALL_DIR/apply-project-config.js"
chmod 0755 "$INSTALL_DIR/apply-project-config.sh"
chmod 0644 "$INSTALL_DIR/apply-project-config.js"

node - "$INSTALL_DIR/config.env" "$CLAVELY_BINARY" "$INSTALL_AGENT_SKILL" "$INSTALL_MCP_SERVER" "$MCP_HARNESSES" <<'NODE'
const fs = require('node:fs');
const [file, binary, skill, mcp, harnesses] = process.argv.slice(2);
const quote = (value) => "'" + String(value).replace(/'/g, "'\\''") + "'";
const content = [
    `CLAVELY_BINARY=${quote(binary)}`,
    `INSTALL_AGENT_SKILL=${quote(skill)}`,
    `INSTALL_MCP_SERVER=${quote(mcp)}`,
    `MCP_HARNESSES=${quote(harnesses)}`,
    '',
].join('\n');
fs.writeFileSync(file, content, { mode: 0o644 });
NODE
chmod 0644 "$INSTALL_DIR/config.env"
echo "clavely feature installed."
```

Create `src/clavely/apply-project-config.sh`:

```sh
#!/bin/sh
set -eu

. /usr/local/share/clavely/config.env

if [ "${INSTALL_AGENT_SKILL:-false}" != "true" ] && [ "${INSTALL_MCP_SERVER:-false}" != "true" ]; then
    exit 0
fi

exec node /usr/local/share/clavely/apply-project-config.js \
    "$PWD" \
    "$CLAVELY_BINARY" \
    "${INSTALL_AGENT_SKILL:-false}" \
    "${INSTALL_MCP_SERVER:-false}" \
    "${MCP_HARNESSES:-}"
```

Create initial `src/clavely/apply-project-config.js`:

```js
#!/usr/bin/env node
'use strict';

// Full project configuration is implemented in Task 2.
```

- [ ] **Step 4: Run the default feature test to verify it passes**

Run:

```sh
devcontainer features test --features clavely --base-image mcr.microsoft.com/devcontainers/javascript-node:1-20-bookworm .
node --check src/clavely/apply-project-config.js
bash -n src/clavely/install.sh src/clavely/apply-project-config.sh test/clavely/test.sh
```

Expected: feature test PASS; syntax checks exit 0.

- [ ] **Step 5: Commit Task 1**

```sh
git add src/clavely test/clavely
git commit -m "feat(clavely): add devcontainer feature installer"
```

---

## Task 2: Project skill and MCP configuration helper with focused tests

**Files:**
- Modify: `src/clavely/apply-project-config.js`
- Create: `test/clavely/helper_tests.js`
- Modify: `test/clavely/test.sh`

**Interfaces:**
- `node /usr/local/share/clavely/apply-project-config.js <project-dir> <clavely-binary> <install-agent-skill-true|false> <install-mcp-true|false> [mcp-harnesses]`
- Writes only project-relative files and symlinks; never `$HOME`.

- [ ] **Step 1: Add helper tests and wire them into the feature test**

Create `test/clavely/helper_tests.js`:

```js
#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const cp = require('node:child_process');

const HELPER = '/usr/local/share/clavely/apply-project-config.js';
const CLAVELY = process.argv[2] || 'clavely';
const root = fs.mkdtempSync(path.join(os.tmpdir(), 'clavely-helper-tests-'));

function project(name) {
    const dir = path.join(root, name);
    fs.mkdirSync(dir, { recursive: true });
    return dir;
}

function run(dir, skill, mcp, harnesses) {
    return cp.spawnSync(process.execPath, [
        HELPER,
        dir,
        CLAVELY,
        skill ? 'true' : 'false',
        mcp ? 'true' : 'false',
        harnesses || '',
    ], { encoding: 'utf8' });
}

function ok(result, label) {
    assert.equal(result.status, 0, `${label}: ${result.stderr}\n${result.stdout}`);
}

function bad(result, label) {
    assert.notEqual(result.status, 0, `${label}: expected failure`);
}

function readJson(file) {
    return JSON.parse(fs.readFileSync(file, 'utf8'));
}

try {
    const noop = project('noop');
    ok(run(noop, false, false, ''), 'noop');
    assert.deepEqual(fs.readdirSync(noop), []);

    const skill = project('skill');
    ok(run(skill, true, false, ''), 'skill');
    const skillFile = path.join(skill, '.agents/skills/clavely/SKILL.md');
    const skillText = fs.readFileSync(skillFile, 'utf8');
    assert.match(skillText, /^---\n/);
    assert.match(skillText, /\nname: clavely\n/);
    for (const rel of ['.claude/skills/clavely/SKILL.md', '.opencode/skills/clavely/SKILL.md']) {
        const link = path.join(skill, rel);
        assert.equal(fs.lstatSync(link).isSymbolicLink(), true, rel);
        assert.equal(fs.readlinkSync(link), '../../../.agents/skills/clavely/SKILL.md', rel);
    }
    ok(run(skill, true, false, ''), 'skill idempotent');

    const conflict = project('skill-conflict');
    const conflictFile = path.join(conflict, '.claude/skills/clavely/SKILL.md');
    fs.mkdirSync(path.dirname(conflictFile), { recursive: true });
    fs.writeFileSync(conflictFile, 'keep\n');
    const conflictRun = run(conflict, true, false, '');
    ok(conflictRun, 'skill conflict');
    assert.equal(fs.readFileSync(conflictFile, 'utf8'), 'keep\n');
    assert.match(conflictRun.stderr, /warning/i);

    const merge = project('merge');
    fs.writeFileSync(path.join(merge, '.mcp.json'), JSON.stringify({
        mcpServers: {
            other: { command: 'other' },
            clavely: {
                command: 'old',
                args: ['old'],
                env: { CLAVELY_API_KEY: 'keep' },
                disabled: true,
            },
        },
        keep: true,
    }));
    ok(run(merge, false, true, 'claude'), 'merge');
    const merged = readJson(path.join(merge, '.mcp.json'));
    assert.equal(merged.keep, true);
    assert.deepEqual(merged.mcpServers.other, { command: 'other' });
    assert.equal(merged.mcpServers.clavely.command, CLAVELY);
    assert.deepEqual(merged.mcpServers.clavely.args, ['mcp']);
    assert.equal(merged.mcpServers.clavely.env.CLAVELY_API_KEY, 'keep');
    assert.equal(merged.mcpServers.clavely.disabled, true);

    const all = project('all');
    ok(run(all, false, true, 'all'), 'all');
    const mcpFiles = [
        '.agents/mcp.json',
        '.mcp.json',
        '.codex/config.toml',
        'opencode.json',
        '.gemini/settings.json',
        '.github/mcp.json',
        '.cursor/mcp.json',
        '.qwen/settings.json',
    ];
    for (const rel of mcpFiles) {
        assert.equal(fs.existsSync(path.join(all, rel)), true, rel);
    }
    const codex1 = fs.readFileSync(path.join(all, '.codex/config.toml'), 'utf8');
    assert.match(codex1, /# >>> devcontainer-features\/clavely >>>/);
    assert.match(codex1, /\[mcp_servers\.clavely\]/);
    const opencode = readJson(path.join(all, 'opencode.json'));
    assert.equal(opencode.mcp.servers.clavely.type, 'local');
    assert.deepEqual(opencode.mcp.servers.clavely.command, [CLAVELY, 'mcp']);
    for (const rel of mcpFiles.filter((f) => f.endsWith('.json'))) {
        assert.equal(fs.readFileSync(path.join(all, rel), 'utf8').includes('CLAVELY_API_KEY'), false, rel);
    }
    ok(run(all, false, true, 'all'), 'all idempotent');
    const codex2 = fs.readFileSync(path.join(all, '.codex/config.toml'), 'utf8');
    assert.equal((codex2.match(/\[mcp_servers\.clavely\]/g) || []).length, 1);

    const generic = project('generic');
    ok(run(generic, false, true, ''), 'generic');
    assert.equal(fs.existsSync(path.join(generic, '.agents/mcp.json')), true);
    assert.equal(fs.existsSync(path.join(generic, '.mcp.json')), false);

    const jsonc = project('jsonc');
    fs.writeFileSync(path.join(jsonc, 'opencode.jsonc'), '{}\n');
    bad(run(jsonc, false, true, 'opencode'), 'opencode jsonc');
    assert.equal(fs.readFileSync(path.join(jsonc, 'opencode.jsonc'), 'utf8'), '{}\n');
    assert.equal(fs.existsSync(path.join(jsonc, 'opencode.json')), false);

    const invalid = project('invalid');
    fs.writeFileSync(path.join(invalid, '.mcp.json'), '{');
    bad(run(invalid, false, true, 'claude'), 'invalid json');
    assert.equal(fs.readFileSync(path.join(invalid, '.mcp.json'), 'utf8'), '{');

    const unmanaged = project('codex-unmanaged');
    const codexPath = path.join(unmanaged, '.codex/config.toml');
    fs.mkdirSync(path.dirname(codexPath), { recursive: true });
    fs.writeFileSync(codexPath, '[mcp_servers.clavely]\ncommand = "custom"\n');
    const unmanagedRun = run(unmanaged, false, true, 'codex');
    ok(unmanagedRun, 'codex unmanaged');
    assert.equal(fs.readFileSync(codexPath, 'utf8'), '[mcp_servers.clavely]\ncommand = "custom"\n');
    assert.match(unmanagedRun.stderr, /warning/i);

    const unknown = project('unknown');
    bad(run(unknown, false, true, 'no-such-harness'), 'unknown harness');

    console.log('helper tests passed');
} finally {
    fs.rmSync(root, { recursive: true, force: true });
}
```

Modify `test/clavely/test.sh` to add:

```bash
node "$(dirname "$0")/helper_tests.js" "$(command -v clavely)"
```

before `reportResults`.

- [ ] **Step 2: Run helper tests to verify failure**

Run:

```sh
devcontainer features test --features clavely --base-image mcr.microsoft.com/devcontainers/javascript-node:1-20-bookworm .
```

Expected: FAIL in `helper_tests.js` because the helper is still the no-op stub.

- [ ] **Step 3: Implement the full helper**

Replace `src/clavely/apply-project-config.js` with:

```js
#!/usr/bin/env node
'use strict';

const fs = require('node:fs');
const path = require('node:path');
const cp = require('node:child_process');

const HARNESSES = {
    agents: { file: '.agents/mcp.json', kind: 'json' },
    claude: { file: '.mcp.json', kind: 'json' },
    codex: { file: '.codex/config.toml', kind: 'codex' },
    opencode: { file: 'opencode.json', kind: 'opencode' },
    gemini: { file: '.gemini/settings.json', kind: 'json' },
    copilot: { file: '.github/mcp.json', kind: 'json' },
    cursor: { file: '.cursor/mcp.json', kind: 'json' },
    qwen: { file: '.qwen/settings.json', kind: 'json' },
};
const ALL_HARNESSES = ['agents', 'claude', 'codex', 'opencode', 'gemini', 'copilot', 'cursor', 'qwen'];
const SKILL_LINKS = ['.claude/skills/clavely/SKILL.md', '.opencode/skills/clavely/SKILL.md'];
const CODEX_START = '# >>> devcontainer-features/clavely >>>';
const CODEX_END = '# <<< devcontainer-features/clavely <<<';

function fail(message) {
    throw new Error(message);
}

function parseHarnesses(raw) {
    const value = String(raw || '').trim();
    if (!value) return ['agents'];
    const tokens = value.split(',').map((token) => token.trim().toLowerCase()).filter(Boolean);
    if (tokens.length === 0) return ['agents'];
    const result = [];
    for (const token of tokens) {
        if (token === 'all') {
            for (const harness of ALL_HARNESSES) {
                if (!result.includes(harness)) result.push(harness);
            }
        } else if (Object.prototype.hasOwnProperty.call(HARNESSES, token)) {
            if (!result.includes(token)) result.push(token);
        } else {
            fail(`unknown mcpHarnesses value: ${token}`);
        }
    }
    return result;
}

function readJson(file) {
    if (!fs.existsSync(file)) return {};
    let parsed;
    try {
        parsed = JSON.parse(fs.readFileSync(file, 'utf8'));
    } catch (error) {
        fail(`${file}: invalid JSON: ${error.message}`);
    }
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
        fail(`${file}: expected a JSON object`);
    }
    return parsed;
}

function ensureObject(parent, key, file) {
    if (parent[key] === undefined) {
        parent[key] = {};
        return parent[key];
    }
    if (!parent[key] || typeof parent[key] !== 'object' || Array.isArray(parent[key])) {
        fail(`${file}: ${key} must be an object`);
    }
    return parent[key];
}

function ensureClavelyObject(container, file) {
    if (container.clavely === undefined) return {};
    if (!container.clavely || typeof container.clavely !== 'object' || Array.isArray(container.clavely)) {
        fail(`${file}: clavely entry must be an object`);
    }
    return container.clavely;
}

function mergeStandardJson(file, binary) {
    const obj = readJson(file);
    const servers = ensureObject(obj, 'mcpServers', file);
    const existing = ensureClavelyObject(servers, file);
    servers.clavely = { ...existing, command: binary, args: ['mcp'] };
    return JSON.stringify(obj, null, 2) + '\n';
}

function mergeOpenCodeJson(file, binary) {
    const obj = readJson(file);
    const mcp = ensureObject(obj, 'mcp', file);
    const servers = ensureObject(mcp, 'servers', file);
    const existing = ensureClavelyObject(servers, file);
    servers.clavely = { ...existing, type: 'local', command: [binary, 'mcp'] };
    return JSON.stringify(obj, null, 2) + '\n';
}

function codexBlock(binary) {
    return [
        CODEX_START,
        '[mcp_servers.clavely]',
        `command = ${JSON.stringify(binary)}`,
        'args = ["mcp"]',
        CODEX_END,
        '',
    ].join('\n');
}

function mergeCodex(file, binary) {
    const text = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : '';
    const startCount = (text.match(new RegExp(CODEX_START, 'g')) || []).length;
    const endCount = (text.match(new RegExp(CODEX_END, 'g')) || []).length;
    const block = codexBlock(binary);
    if (startCount > 0 || endCount > 0) {
        if (startCount !== 1 || endCount !== 1) {
            fail(`${file}: malformed clavely managed Codex block`);
        }
        const start = text.indexOf(CODEX_START);
        const end = text.indexOf(CODEX_END);
        if (start < 0 || end < 0 || end < start) {
            fail(`${file}: malformed clavely managed Codex block`);
        }
        const after = end + CODEX_END.length;
        return { content: text.slice(0, start) + block.slice(0, -1) + text.slice(after) };
    }
    if (/^\[mcp_servers\.clavely\]\s*$/m.test(text)) {
        return { skip: true, warning: `${file}: existing unmanaged [mcp_servers.clavely] left untouched` };
    }
    let prefix = text;
    if (prefix && !prefix.endsWith('\n')) prefix += '\n';
    if (prefix && !prefix.endsWith('\n\n')) prefix += '\n';
    return { content: prefix + block };
}

function buildSkill(binary) {
    let output;
    try {
        output = cp.execFileSync(binary, ['skill'], {
            encoding: 'utf8',
            stdio: ['ignore', 'pipe', 'pipe'],
            maxBuffer: 10 * 1024 * 1024,
        });
    } catch (error) {
        fail(`failed to generate skill with ${binary} skill: ${error.stderr || error.message}`);
    }
    if (!output.trim()) fail('clavely skill produced empty output');
    return output.endsWith('\n') ? output : output + '\n';
}

function planSymlink(projectDir, relativePath, canonical) {
    const dst = path.join(projectDir, relativePath);
    const target = path.relative(path.dirname(dst), canonical);
    try {
        const stat = fs.lstatSync(dst);
        if (stat.isSymbolicLink()) {
            return fs.readlinkSync(dst) === target
                ? { dst, target, action: 'none' }
                : { dst, target, action: 'replace' };
        }
        return { dst, target, action: 'warn' };
    } catch (error) {
        if (error.code === 'ENOENT') return { dst, target, action: 'create' };
        throw error;
    }
}

function writeFileAtomic(file, content) {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    let mode = 0o644;
    try {
        mode = fs.statSync(file).mode & 0o777;
    } catch (error) {
        if (error.code !== 'ENOENT') throw error;
    }
    const tmp = path.join(path.dirname(file), `.${path.basename(file)}.clavely-${process.pid}.tmp`);
    fs.writeFileSync(tmp, content, { mode });
    fs.chmodSync(tmp, mode);
    fs.renameSync(tmp, file);
}

function applySymlink(link) {
    fs.mkdirSync(path.dirname(link.dst), { recursive: true });
    if (link.action === 'replace') fs.unlinkSync(link.dst);
    fs.symlinkSync(link.target, link.dst);
}

function main() {
    const [projectDir, binary, installSkillRaw, installMcpRaw, harnessesRaw] = process.argv.slice(2);
    if (!projectDir || !binary) {
        fail('usage: apply-project-config.js <project-dir> <clavely-binary> <install-agent-skill> <install-mcp-server> [mcp-harnesses]');
    }
    const root = path.resolve(projectDir);
    if (!fs.existsSync(root) || !fs.statSync(root).isDirectory()) fail(`project directory not found: ${root}`);
    try {
        fs.accessSync(binary, fs.constants.X_OK);
    } catch (error) {
        fail(`clavely binary is not executable: ${binary}`);
    }
    const installSkill = installSkillRaw === 'true';
    const installMcp = installMcpRaw === 'true';
    if (!installSkill && !installMcp) return;

    const writes = [];
    const links = [];
    const warnings = [];

    if (installSkill) {
        const content = buildSkill(binary);
        const canonical = path.join(root, '.agents/skills/clavely/SKILL.md');
        writes.push({ file: canonical, content });
        for (const rel of SKILL_LINKS) {
            const link = planSymlink(root, rel, canonical);
            if (link.action === 'warn') {
                warnings.push(`${path.join(root, rel)} exists as a non-symlink; left untouched`);
            } else if (link.action !== 'none') {
                links.push(link);
            }
        }
    }

    if (installMcp) {
        for (const harness of parseHarnesses(harnessesRaw)) {
            const spec = HARNESSES[harness];
            const file = path.join(root, spec.file);
            if (spec.kind === 'json') {
                writes.push({ file, content: mergeStandardJson(file, binary) });
            } else if (spec.kind === 'opencode') {
                if (fs.existsSync(path.join(root, 'opencode.jsonc'))) {
                    fail(`${path.join(root, 'opencode.jsonc')}: JSONC config is not modified by this feature; merge the clavely server manually`);
                }
                writes.push({ file, content: mergeOpenCodeJson(file, binary) });
            } else {
                const result = mergeCodex(file, binary);
                if (result.skip) warnings.push(result.warning);
                else writes.push({ file, content: result.content });
            }
        }
    }

    for (const item of writes) writeFileAtomic(item.file, item.content);
    for (const link of links) applySymlink(link);
    for (const warning of warnings) console.error(`clavely: warning: ${warning}`);
    console.log('clavely: project configuration applied');
}

try {
    main();
} catch (error) {
    console.error(`clavely: error: ${error.message}`);
    process.exit(1);
}
```

- [ ] **Step 4: Run focused tests to verify they pass**

Run:

```sh
devcontainer features test --features clavely --base-image mcr.microsoft.com/devcontainers/javascript-node:1-20-bookworm .
node --check src/clavely/apply-project-config.js
node --check test/clavely/helper_tests.js
bash -n test/clavely/test.sh
```

Expected: all helper assertions and default feature checks pass; syntax checks exit 0.

- [ ] **Step 5: Commit Task 2**

```sh
git add src/clavely/apply-project-config.js test/clavely
git commit -m "feat(clavely): configure project skill and MCP files"
```

---

## Task 3: Feature scenarios and CI

**Files:**
- Create: `test/clavely/scenarios.json`
- Create: `test/clavely/skill_only.sh`
- Create: `test/clavely/mcp_generic.sh`
- Create: `test/clavely/mcp_all.sh`
- Create: `test/clavely/mcp_subset.sh`
- Modify: `.github/workflows/test.yaml`

- [ ] **Step 1: Add scenario definitions and assertion scripts**

Create `test/clavely/scenarios.json`:

```json
{
    "skill_only": {
        "image": "mcr.microsoft.com/devcontainers/javascript-node:1-20-bookworm",
        "features": {
            "clavely": {
                "installAgentSkill": true
            }
        }
    },
    "mcp_generic": {
        "image": "mcr.microsoft.com/devcontainers/javascript-node:1-20-bookworm",
        "features": {
            "clavely": {
                "installMCPServer": true
            }
        }
    },
    "mcp_all": {
        "image": "mcr.microsoft.com/devcontainers/javascript-node:1-20-bookworm",
        "features": {
            "clavely": {
                "installAgentSkill": true,
                "installMCPServer": true,
                "mcpHarnesses": "all"
            }
        }
    },
    "mcp_subset": {
        "image": "mcr.microsoft.com/devcontainers/javascript-node:1-20-bookworm",
        "features": {
            "clavely": {
                "installMCPServer": true,
                "mcpHarnesses": "claude,codex,opencode,cursor"
            }
        }
    }
}
```

Create `test/clavely/skill_only.sh`:

```bash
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
```

Create `test/clavely/mcp_generic.sh`:

```bash
#!/bin/bash
set -e
source dev-container-features-test-lib

check "generic mcp config exists" test -f .agents/mcp.json
check "generic mcp config is valid" node -e 'const fs=require("fs");const p=JSON.parse(fs.readFileSync(".agents/mcp.json","utf8"));if(!p.mcpServers||!p.mcpServers.clavely||!Array.isArray(p.mcpServers.clavely.args))process.exit(1);if(p.mcpServers.clavely.args.join(",")!=="mcp")process.exit(1);if(JSON.stringify(p).includes("CLAVELY_API_KEY"))process.exit(1)'
check "no claude mcp config" test ! -e .mcp.json
check "no codex config" test ! -e .codex/config.toml

reportResults
```

Create `test/clavely/mcp_all.sh`:

```bash
#!/bin/bash
set -e
source dev-container-features-test-lib

for f in .agents/mcp.json .mcp.json .codex/config.toml opencode.json .gemini/settings.json .github/mcp.json .cursor/mcp.json .qwen/settings.json; do
    check "mcp file exists: $f" test -f "$f"
done
check "all generated json configs avoid API key value" node -e 'const fs=require("fs");for(const f of [".agents/mcp.json",".mcp.json","opencode.json",".gemini/settings.json",".github/mcp.json",".cursor/mcp.json",".qwen/settings.json"]){if(fs.readFileSync(f,"utf8").includes("CLAVELY_API_KEY"))process.exit(1)}'
check "opencode mcp has local clavely server" node -e 'const fs=require("fs");const p=JSON.parse(fs.readFileSync("opencode.json","utf8"));const c=p.mcp?.servers?.clavely;if(c?.type!=="local"||!Array.isArray(c.command)||c.command.length!==2||c.command[1]!=="mcp")process.exit(1)'
check "codex managed table present" grep -q '^\[mcp_servers\.clavely\]$' .codex/config.toml
check "codex marker present" grep -q '^# >>> devcontainer-features/clavely >>>$' .codex/config.toml
check "claude skill symlink exists" test -L .claude/skills/clavely/SKILL.md

reportResults
```

Create `test/clavely/mcp_subset.sh`:

```bash
#!/bin/bash
set -e
source dev-container-features-test-lib

for f in .mcp.json .codex/config.toml opencode.json .cursor/mcp.json; do
    check "selected mcp file exists: $f" test -f "$f"
done
for f in .agents/mcp.json .gemini/settings.json .github/mcp.json .qwen/settings.json; do
    check "unselected mcp file absent: $f" test ! -e "$f"
done

reportResults
```

- [ ] **Step 2: Add the CI step**

Modify `.github/workflows/test.yaml` by adding after the dotnet-tools step:

```yaml
      - name: "Test clavely"
        run: devcontainer features test --features clavely --base-image mcr.microsoft.com/devcontainers/javascript-node:1-20-bookworm .
```

- [ ] **Step 3: Run all feature tests and scenarios**

Run:

```sh
bash -n test/clavely/test.sh test/clavely/skill_only.sh test/clavely/mcp_generic.sh test/clavely/mcp_all.sh test/clavely/mcp_subset.sh
devcontainer features test --features clavely --base-image mcr.microsoft.com/devcontainers/javascript-node:1-20-bookworm .
```

Expected: default test and all four scenario scripts pass.

- [ ] **Step 4: Commit Task 3**

```sh
git add test/clavely .github/workflows/test.yaml
git commit -m "test(clavely): add feature scenarios and CI coverage"
```

---

## Task 4: Feature documentation and repository README

**Files:**
- Create: `src/clavely/README.md`
- Modify: `README.md`

- [ ] **Step 1: Write feature documentation**

Create `src/clavely/README.md` with:

```markdown
# clavely

Installs the [clavely](https://github.com/Agustin-Gigena/clavely) secret broker CLI into the Dev Container and can optionally configure the clavely agent skill and MCP server in the project workspace.

The feature installs the CLI from npm with `clavely@<clavelyVersion>` (default `latest`). Project files are written by the feature's `postCreateCommand` after the workspace is mounted; they are never written to `$HOME`.

## Options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `clavelyVersion` | string | `latest` | npm version or dist-tag of clavely to install. |
| `installAgentSkill` | boolean | `false` | Write `.agents/skills/clavely/SKILL.md` and symlinks under `.claude/skills` and `.opencode/skills`. |
| `installMCPServer` | boolean | `false` | Configure the clavely MCP server in project-level harness config files. |
| `mcpHarnesses` | string | `""` | Comma-separated targets: `agents`, `claude`, `codex`, `opencode`, `gemini`, `copilot`, `cursor`, `qwen`, or `all`. Empty writes only `.agents/mcp.json`. |

## Example

```json
{
  "image": "mcr.microsoft.com/devcontainers/javascript-node:1-20-bookworm",
  "features": {
    "ghcr.io/Agustin-Gigena/devcontainer-features/clavely:1": {
      "installAgentSkill": true,
      "installMCPServer": true,
      "mcpHarnesses": "claude,codex"
    }
  }
}
```

## Project files

- `.agents/skills/clavely/SKILL.md` (canonical skill) plus relative symlinks in `.claude/skills/clavely/SKILL.md` and `.opencode/skills/clavely/SKILL.md`.
- MCP config: `.agents/mcp.json`, `.mcp.json`, `.codex/config.toml`, `opencode.json`, `.gemini/settings.json`, `.github/mcp.json`, `.cursor/mcp.json`, or `.qwen/settings.json` depending on `mcpHarnesses`.

The feature does not create a vault, password, API key, or secret. After the container is created, use `clavely init`, `clavely set`, and `clavely key create` yourself, then add `CLAVELY_API_KEY` to the relevant MCP `env` configuration. Until a key is configured, `clavely mcp` requires owner authentication on `/dev/tty`.
```

- [ ] **Step 2: Update the root README**

Add a `clavely` bullet to `## Features in this repository`:

```markdown
- clavely (`clavely`) — installs the clavely CLI and optionally configures the project-local agent skill and MCP server for supported harnesses.
```

Add a usage example to the "Using published features" section:

```jsonc
"ghcr.io/Agustin-Gigena/devcontainer-features/clavely:1": {
  "installAgentSkill": true,
  "installMCPServer": true,
  "mcpHarnesses": "claude,codex"
}
```

- [ ] **Step 3: Verify documentation and commit**

Run:

```sh
rg -n "clavely" README.md src/clavely/README.md
git diff --check
git add README.md src/clavely/README.md
git commit -m "docs(clavely): document feature options and usage"
```

Expected: references present and diff check exits 0.

- [ ] **Step 4: After merge, run the existing manual release workflow**

Once the branch is merged and reviewed, trigger `.github/workflows/release.yaml` via GitHub Actions workflow dispatch to publish `clavely:1.0.0` to GHCR and generate the feature README. Do not create or change the release workflow itself.
