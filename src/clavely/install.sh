#!/bin/sh
set -eu

CLAVELY_VERSION="${CLAVELYVERSION:-latest}"
[ -n "$CLAVELY_VERSION" ] || CLAVELY_VERSION=latest
INSTALL_AGENT_SKILL="${INSTALLAGENTSKILL:-false}"
INSTALL_MCP_SERVER="${INSTALLMCPSERVER:-false}"
MCP_HARNESSES="${MCPHARNESSES:-}"
IMPORT_LOCAL_CONFIG="${IMPORTLOCALCONFIG:-false}"
LOCAL_CONFIG_PATH="${LOCALCONFIGPATH:-}"

case "$INSTALL_AGENT_SKILL" in
    true|false) ;;
    *) echo "clavely: installAgentSkill must be true or false" >&2; exit 1 ;;
esac
case "$INSTALL_MCP_SERVER" in
    true|false) ;;
    *) echo "clavely: installMCPServer must be true or false" >&2; exit 1 ;;
esac
case "$IMPORT_LOCAL_CONFIG" in
    true|false) ;;
    *) echo "clavely: importLocalConfig must be true or false" >&2; exit 1 ;;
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

node - "$INSTALL_DIR/config.env" "$CLAVELY_BINARY" "$INSTALL_AGENT_SKILL" "$INSTALL_MCP_SERVER" "$MCP_HARNESSES" "$IMPORT_LOCAL_CONFIG" "$LOCAL_CONFIG_PATH" <<'NODE'
const fs = require('node:fs');
const [file, binary, skill, mcp, harnesses, importLocal, localPath] = process.argv.slice(2);
const quote = (value) => "'" + String(value).replace(/'/g, "'\\''") + "'";
const content = [
    `CLAVELY_BINARY=${quote(binary)}`,
    `INSTALL_AGENT_SKILL=${quote(skill)}`,
    `INSTALL_MCP_SERVER=${quote(mcp)}`,
    `MCP_HARNESSES=${quote(harnesses)}`,
    `IMPORT_LOCAL_CONFIG=${quote(importLocal)}`,
    `LOCAL_CONFIG_PATH=${quote(localPath)}`,
    '',
].join('\n');
fs.writeFileSync(file, content, { mode: 0o644 });
NODE
chmod 0644 "$INSTALL_DIR/config.env"
echo "clavely feature installed."
