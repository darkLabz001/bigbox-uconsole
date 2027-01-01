#!/usr/bin/env bash
# Install BigB0X as a normal desktop app (NO boot takeover, no systemd service).
# Safe for any uConsole (Kali/Bookworm/ClockworkOS/Debian).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "==> BigBox app install (no system takeover)"
BIGBOX_SKIP_LAUNCH=1 "$ROOT/run.sh"

# Desktop launcher + icon (user-local, no system takeover)
APPDIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
ICONDIR="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/256x256/apps"
mkdir -p "$APPDIR" "$ICONDIR"
if [ -f "$ROOT/assets/demon.png" ]; then
  cp "$ROOT/assets/demon.png" "$ICONDIR/bigbox.png"
fi
cat > "$APPDIR/bigbox.desktop" << DESK
[Desktop Entry]
Type=Application
Name=BigBox
Comment=BigBox app (opens/closes normally, no system takeover)
Exec=$ROOT/run.sh
Path=$ROOT
Terminal=false
Categories=Security;Utility;Game;
Icon=bigbox
StartupNotify=false
DESK
chmod +x "$APPDIR/bigbox.desktop" "$ROOT/run.sh"
echo "==> Installed launcher: $APPDIR/bigbox.desktop"
echo "==> Run anytime by opening BigBox, or: $ROOT/run.sh"
echo "    Close the window to exit. No boot service / no takeover."
