#!/bin/sh
set -eu

. /usr/local/share/clavely/config.env

if [ "${INSTALL_AGENT_SKILL:-false}" != "true" ] && [ "${INSTALL_MCP_SERVER:-false}" != "true" ] && [ "${IMPORT_LOCAL_CONFIG:-false}" != "true" ]; then
    exit 0
fi

exec node /usr/local/share/clavely/apply-project-config.js \
    "$PWD" \
    "$CLAVELY_BINARY" \
    "${INSTALL_AGENT_SKILL:-false}" \
    "${INSTALL_MCP_SERVER:-false}" \
    "${MCP_HARNESSES:-}" \
    "${IMPORT_LOCAL_CONFIG:-false}" \
    "${LOCAL_CONFIG_PATH:-}"
