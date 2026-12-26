#!/bin/bash
set -e

source dev-container-features-test-lib

check "config records importLocalConfig" grep -q "^IMPORT_LOCAL_CONFIG='true'$" /usr/local/share/clavely/config.env
check "config records localConfigPath" grep -q "^LOCAL_CONFIG_PATH='/mnt/clavely'$" /usr/local/share/clavely/config.env
check "clavely binary still available" clavely --version

reportResults
