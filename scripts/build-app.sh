#!/usr/bin/env bash
set -euo pipefail
T=${HARMONYOS_CLT:-/home/Black/Applications/harmonyos-clt/command-line-tools}
cd "$(dirname "$0")/../app"
"$T/bin/ohpm" install --all
"$T/bin/hvigorw" assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon
