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
    pi: { file: '.pi/mcp.json', kind: 'json' },
    'oh-my-pi': { file: '.omp/mcp.json', kind: 'json' },
};
const HARNESS_ALIASES = { omp: 'oh-my-pi' };
const ALL_HARNESSES = ['agents', 'claude', 'codex', 'opencode', 'gemini', 'copilot', 'cursor', 'qwen', 'pi', 'oh-my-pi'];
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
        } else {
            const normalized = HARNESS_ALIASES[token] || token;
            if (Object.prototype.hasOwnProperty.call(HARNESSES, normalized)) {
                if (!result.includes(normalized)) result.push(normalized);
            } else {
                fail(`unknown mcpHarnesses value: ${token}`);
            }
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
