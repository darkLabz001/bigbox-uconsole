#!/usr/bin/env bash
# APPLIANCE/BOOT-TAKEOVER mode: boots into BigB0X and disables the desktop manager.
# For the normal no-takeover app, use ./run.sh or ./scripts/install-app.sh instead.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec sudo "$ROOT/scripts/install.sh" --appliance "$@"
