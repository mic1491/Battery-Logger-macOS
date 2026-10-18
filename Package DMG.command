#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
zsh "./scripts/package_dmg.sh"
