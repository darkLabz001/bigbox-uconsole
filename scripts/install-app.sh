#!/usr/bin/env bash
# Install BigB0X as a normal desktop app (NO boot takeover, no systemd service).
# Safe for any uConsole (Kali/Bookworm/ClockworkOS/Debian).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "==> BigB0X app install (no system takeover)"
BIGBOX_SKIP_LAUNCH=1 "$ROOT/run.sh"

# Desktop launcher (user-local)
APPDIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
mkdir -p "$APPDIR"
cat > "$APPDIR/bigbox.desktop" << DESK
[Desktop Entry]
Type=Application
Name=BigB0X
Comment=BigB0X toolkit (opens as an app, no system takeover)
Exec=$ROOT/run.sh
Path=$ROOT
Terminal=false
Categories=Security;Utility;Game;
Icon=utilities-terminal
DESK
chmod +x "$APPDIR/bigbox.desktop" "$ROOT/run.sh"
echo "==> Installed launcher: $APPDIR/bigbox.desktop"
echo "==> Run anytime by opening BigB0X, or: $ROOT/run.sh"
echo "    Close the window to exit. No boot service / no takeover."
