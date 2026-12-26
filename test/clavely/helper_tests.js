#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const cp = require('node:child_process');

const HELPER = process.env.CLAVELY_HELPER || '/usr/local/share/clavely/apply-project-config.js';
const CLAVELY = process.argv[2] || 'clavely';
const root = fs.mkdtempSync(path.join(os.tmpdir(), 'clavely-helper-tests-'));

function project(name) {
    const dir = path.join(root, name);
    fs.mkdirSync(dir, { recursive: true });
    return dir;
}

function run(dir, skill, mcp, harnesses, importLocal, localConfigPath, extraEnv) {
    return cp.spawnSync(process.execPath, [
        HELPER,
        dir,
        CLAVELY,
        skill ? 'true' : 'false',
        mcp ? 'true' : 'false',
        harnesses || '',
        importLocal ? 'true' : 'false',
        localConfigPath || '',
    ], { encoding: 'utf8', env: { ...process.env, ...(extraEnv || {}) } });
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
        '.pi/mcp.json',
        '.omp/mcp.json',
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

    const omp = project('omp');
    ok(run(omp, false, true, 'omp'), 'omp');
    assert.equal(fs.existsSync(path.join(omp, '.omp/mcp.json')), true);

    const legacyOmp = project('omp-legacy');
    bad(run(legacyOmp, false, true, 'oh-my-pi'), 'oh-my-pi is not a valid harness');
    assert.equal(fs.existsSync(path.join(legacyOmp, '.omp/mcp.json')), false);

    const pi = project('pi');
    ok(run(pi, false, true, 'pi'), 'pi');
    assert.equal(fs.existsSync(path.join(pi, '.pi/mcp.json')), true);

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

    const sourceDir = path.join(root, 'host-config');
    fs.mkdirSync(sourceDir, { recursive: true });
    fs.writeFileSync(path.join(sourceDir, 'vault.db'), 'test-vault');

    const importProject = project('import');
    const importDest = path.join(root, 'container-config');
    const importRun = run(importProject, false, false, '', true, sourceDir, { CLAVELY_HOME: importDest });
    ok(importRun, 'import local config');
    assert.equal(fs.readFileSync(path.join(importDest, 'vault.db'), 'utf8'), 'test-vault');
    assert.equal(fs.statSync(path.join(importDest, 'vault.db')).mode & 0o777, 0o600);
    assert.match(importRun.stderr, /master key/i);
    const importAgain = run(importProject, false, false, '', true, sourceDir, { CLAVELY_HOME: importDest });
    ok(importAgain, 'import idempotent');
    assert.match(importAgain.stderr, /already exists/i);

    const importEnvDest = path.join(root, 'container-config-env');
    const importEnvRun = run(project('import-env'), false, false, '', true, '', {
        CLAVELY_HOME: importEnvDest,
        CLAVELY_IMPORT_PATH: sourceDir,
    });
    ok(importEnvRun, 'import via CLAVELY_IMPORT_PATH');
    assert.equal(fs.readFileSync(path.join(importEnvDest, 'vault.db'), 'utf8'), 'test-vault');

    const importMissing = run(project('import-missing'), false, false, '', true, path.join(root, 'does-not-exist'), {
        CLAVELY_HOME: path.join(root, 'missing-dest'),
    });
    ok(importMissing, 'import missing explicit path');
    assert.match(importMissing.stderr, /no readable vault\.db/i);

    console.log('helper tests passed');
} finally {
    fs.rmSync(root, { recursive: true, force: true });
}
