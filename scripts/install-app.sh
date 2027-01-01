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
ICON_NAME="utilities-terminal"
if [ -f "$ROOT/assets/demon.png" ]; then
  cp "$ROOT/assets/demon.png" "$ICONDIR/bigbox.png"
  ICON_NAME="bigbox"
fi
DESKTOP_FILE="$APPDIR/bigbox.desktop"
cat > "$DESKTOP_FILE" << DESK
[Desktop Entry]
Type=Application
Version=1.0
Name=BigBox
Comment=BigBox app (opens/closes normally, no system takeover)
Exec=$ROOT/run.sh
Path=$ROOT
Terminal=false
Categories=Utility;Security;
Icon=$ICON_NAME
StartupNotify=false
DESK
chmod +x "$DESKTOP_FILE" "$ROOT/run.sh"

# Also place on Desktop (common names) so it's visible immediately.
for d in "$HOME/Desktop" "$HOME/desktop" "$(xdg-user-dir DESKTOP 2>/dev/null || true)"; do
  [ -n "$d" ] && [ -d "$d" ] || continue
  cp "$DESKTOP_FILE" "$d/BigBox.desktop"
  chmod +x "$d/BigBox.desktop" || true
  # Mark trusted on GNOME-based desktops when possible.
  gio set "$d/BigBox.desktop" metadata::trusted true 2>/dev/null || true
  echo "==> Desktop icon: $d/BigBox.desktop"
done

update-desktop-database "$APPDIR" 2>/dev/null || true
gtk-update-icon-cache -f -t "${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor" 2>/dev/null || true
echo "==> Applications launcher: $DESKTOP_FILE"
echo "==> Run anytime by opening BigBox, or: $ROOT/run.sh"
echo "    Close the window to exit. No boot service / no takeover."
