#!/usr/bin/env bash
# bigbox installer for ClockworkPi uConsole (CM4 / CM5).
#
# The uConsole's CM4 image (ClockworkOS) is built on top of Raspberry Pi OS
# Lite, so this script is the standard apt + venv + systemd dance with the
# Pi-specific GPIO bits stripped out — the uConsole's built-in keyboard
# replaces the GamePi43's GPIO button matrix.
#
# Idempotent: re-running is safe. Logs everything it changes so you can roll
# back by inspecting /etc/bigbox.installed.
#
# Run as root (sudo ./scripts/install.sh) on the uConsole.
set -euo pipefail

if [[ "${1:-}" == "--appliance" ]]; then
    shift
elif [[ "${BIGBOX_APPLIANCE:-0}" == "1" ]]; then
    :
else
    cat <<'MSG'
This installer is the APPLIANCE/BOOT-TAKEOVER mode (starts BigB0X on boot and disables the desktop manager).

If you want BigB0X as a normal app (open/close, NO takeover), run:
  ./run.sh
  # or: ./scripts/install-app.sh   (adds a desktop launcher)

If you REALLY want appliance/boot mode, run:
  sudo ./scripts/install.sh --appliance
MSG
    exit 2
fi

if [[ $EUID -ne 0 ]]; then
    echo "must run as root: sudo $0 --appliance"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
INSTALL_DIR="/opt/bigbox"
LOG="/etc/bigbox.installed"

echo "==> bigbox install (uConsole)"
echo "    repo:    $REPO_DIR"
echo "    target:  $INSTALL_DIR"

# --- 1. apt packages ----------------------------------------------------------
echo "==> apt packages"
apt-get update || true

# Required for bigbox + its X session to run. If these fail we want to know.
apt-get install -y --no-install-recommends \
    python3 python3-venv python3-pip python3-dev build-essential libffi-dev libssl-dev \
    python3-pygame python3-serial python3-evdev python3-pil \
    alsa-utils libturbojpeg0 rfkill \
    xserver-xorg xinit x11-xserver-utils xterm xdotool unclutter dbus-x11 \
    curl ca-certificates fonts-dejavu-core unzip \
    git rsync iw iproute2 network-manager bluez psmisc procps usbutils

# Optional tools/emulators, installed best-effort. Several are missing on some
# repos/images (mgba-sdl / pcsxr / mednafen are absent on Kali arm64; tor and
# bettercap can be absent on RPiOS-Lite); a single batch apt-get fails
# atomically on the first missing one and aborts the whole install.
# Per-package + best-effort means available packages install and unavailable
# ones are simply skipped.
for pkg in \
    nmap arp-scan \
    aircrack-ng iw wireless-tools \
    tcpdump mdk4 wifite reaver bully pixiewps tshark \
    hashcat macchanger \
    cryptsetup bettercap \
    bluez \
    mpv mgba-sdl mednafen pcsxr; do
    apt-get install -y --no-install-recommends "$pkg" \
        || echo "  (skipping unavailable package: $pkg)"
done

# Tool-support packages bigbox views exec directly. Same best-effort rules.
for pkg in \
    hostapd dnsmasq \
    tor \
    ffmpeg exiftool whois \
    hcxtools hcxdumptool \
    wordlists \
    pulseaudio-utils sqlite3 traceroute dnsutils iputils-ping \
    net-tools; do
    apt-get install -y --no-install-recommends "$pkg" \
        || echo "  (skipping unavailable package: $pkg)"
done

# SDR suite (Waveform section). Needs an RTL-SDR dongle to be useful, so
# strictly optional, but install the tooling so the section runs when one is
# plugged in. rtlamr / dump1090 / gpredict ship as source in some repos and
# are simply skipped here if apt can't provide them.
for pkg in \
    rtl-sdr rtl-433 rtl-ais rtlsdr-scanner \
    multimon-ng dump1090-mutability gpredict \
    sox; do
    apt-get install -y --no-install-recommends "$pkg" \
        || echo "  (skipping unavailable package: $pkg)"
done

# wordlists ships compressed as rockyou.txt.gz on Kali — expand it so
# wifite/crack-handshake find the dictionary at /usr/share/wordlists/rockyou.txt.
if [[ -f /usr/share/wordlists/rockyou.txt.gz ]] && \
   [[ ! -f /usr/share/wordlists/rockyou.txt ]]; then
    echo "==> expanding rockyou wordlist"
    zcat /usr/share/wordlists/rockyou.txt.gz > /usr/share/wordlists/rockyou.txt \
        || echo "  (couldn't expand rockyou — install wordlists manually)"
fi

# --- 1b. tailscale ------------------------------------------------------------
if ! command -v tailscale >/dev/null 2>&1; then
    echo "==> tailscale"
    curl -fsSL https://tailscale.com/install.sh | sh || echo "  (tailscale install skipped)"
fi

# --- 2. deploy source to /opt/bigbox -----------------------------------------
# The deployed copy MUST be a git checkout of $REPO_URL so OTA's `git fetch
# origin` has somewhere to fetch from. Set BIGBOX_REPO_URL to point at a
# fork.
REPO_URL="${BIGBOX_REPO_URL:-https://github.com/darkLabz001/bigbox-uconsole.git}"
echo "==> deploy source -> $INSTALL_DIR (origin: $REPO_URL)"
mkdir -p "$INSTALL_DIR"

# Mirror source -> /opt/bigbox. Preserve .git when the source has one so the
# deployed copy is also a git checkout. (Skip the copy if we're already
# running from $INSTALL_DIR — sdcard-prepare pre-stages source there and we
# would self-copy.)
if [[ "$REPO_DIR" != "$INSTALL_DIR" ]]; then
    EXCLUDES=(--exclude='.venv' --exclude='__pycache__'
              --exclude='.claude' --exclude='.vscode' --exclude='.idea'
              --exclude='memory')
    [[ -d "$REPO_DIR/.git" ]] || EXCLUDES+=(--exclude='.git')
    rsync -a --delete "${EXCLUDES[@]}" "$REPO_DIR"/ "$INSTALL_DIR"/
fi

# Make sure /opt/bigbox is a git checkout pointing at the right remote.
# safe.directory: lets root operate on the tree even if the working copy
# was checked out by another user.
git config --global --add safe.directory "$INSTALL_DIR" 2>/dev/null || true

if [[ ! -d "$INSTALL_DIR/.git" ]]; then
    echo "==> initializing git checkout for OTA"
    pushd "$INSTALL_DIR" >/dev/null
    git init -q
    git remote add origin "$REPO_URL"
    if git fetch --quiet origin main 2>/dev/null; then
        git reset --hard origin/main || true
        git branch --set-upstream-to=origin/main main 2>/dev/null \
            || git checkout -B main --track origin/main || true
    else
        echo "  (git fetch skipped/offline - OTA will work once online)"
    fi
    popd >/dev/null
else
    # Already a git checkout — make sure origin points at the expected
    # remote (lets a user retarget by re-running install.sh with a
    # BIGBOX_REPO_URL override).
    CUR_ORIGIN="$(git -C "$INSTALL_DIR" remote get-url origin 2>/dev/null || true)"
    if [[ "$CUR_ORIGIN" != "$REPO_URL" ]]; then
        echo "==> retargeting origin: $CUR_ORIGIN -> $REPO_URL"
        if [[ -n "$CUR_ORIGIN" ]]; then
            git -C "$INSTALL_DIR" remote set-url origin "$REPO_URL"
        else
            git -C "$INSTALL_DIR" remote add origin "$REPO_URL"
        fi
    fi
fi

# --- 3. python venv (system pygame is fine; venv keeps deps isolated) --------
echo "==> python venv"
if [[ ! -d "$INSTALL_DIR/.venv" ]]; then
    python3 -m venv --system-site-packages "$INSTALL_DIR/.venv"
fi
"$INSTALL_DIR/.venv/bin/pip" install --upgrade pip wheel setuptools
"$INSTALL_DIR/.venv/bin/pip" install --prefer-binary -r "$INSTALL_DIR/requirements.txt" || {
    echo "!! pip install had errors; retrying without optional-heavy packages"
    grep -vE '^(pandas|numpy|openai|sqlalchemy|python-nmap|flask|flask-socketio|flask-cors)$' "$INSTALL_DIR/requirements.txt" > /tmp/bigbox-reqs-min.txt
    "$INSTALL_DIR/.venv/bin/pip" install --prefer-binary -r /tmp/bigbox-reqs-min.txt || echo "!! pip deps incomplete (will still work for core tools; rerun install when online)"
}

# NOTE: we intentionally do NOT touch /boot/firmware/config.txt — ClockworkOS
# ships with the right MIPI panel + audio config for the uConsole, and the
# uConsole keyboard handles its own backlight/audio routing via the STM32
# firmware. Edits here have historically broken the display on first boot.

# --- 4. OSINT tools (sherlock + theHarvester + phoneinfoga) ------------------
# Idempotent installer — see scripts/install-osint.sh for what it does.
if [[ -x "$REPO_DIR/scripts/install-osint.sh" ]]; then
    echo "==> OSINT tools"
    "$REPO_DIR/scripts/install-osint.sh" || echo "  (OSINT tools install failed/skipped)"
fi

# --- 5. systemd service + OTA update timer (timer is installed but disabled) -
echo "==> systemd units"
install -m 0644 "$REPO_DIR/scripts/bigbox.service" /etc/systemd/system/bigbox.service
install -m 0644 "$REPO_DIR/scripts/bigbox-update.service" /etc/systemd/system/bigbox-update.service
install -m 0644 "$REPO_DIR/scripts/bigbox-update.timer"   /etc/systemd/system/bigbox-update.timer
systemctl daemon-reload

# BigB0X owns vt1 via xinit; a display manager would fight it for the display.
if [[ "${BIGBOX_KEEP_DM:-0}" != "1" ]]; then
    for dm in lightdm gdm3 sddm lxdm display-manager; do
        if systemctl is-enabled --quiet "$dm" 2>/dev/null || systemctl is-active --quiet "$dm" 2>/dev/null; then
            echo "==> disabling display manager: $dm (set BIGBOX_KEEP_DM=1 to keep it)"
            systemctl disable --now "$dm" 2>/dev/null || true
        fi
    done
fi

systemctl enable bigbox.service

# /etc/bigbox is the config-override directory — buttons.toml lives here so
# OTA git resets never touch user-tuned keymaps.
install -d -m 0755 /etc/bigbox

# --- 6. record what we did ----------------------------------------------------
{
    echo "# bigbox install log (uConsole)"
    echo "installed_at=$(date -Iseconds)"
    echo "repo=$REPO_DIR"
    echo "target=$INSTALL_DIR"
} > "$LOG"

cat <<EOF

==> done.

Next steps:
  - reboot, or:  sudo systemctl start bigbox
  - inspect logs with:  journalctl -u bigbox -f
  - to stop autostart:  sudo systemctl disable bigbox

OTA updates:
  - one-shot now:    sudo systemctl start bigbox-update.service
  - hourly auto:     sudo systemctl enable --now bigbox-update.timer
  - manual via UI:   Settings -> Check for updates (OTA)
  - your keymap:     /etc/bigbox/buttons.toml (overrides bundled default; survives updates)

Tip: the uConsole's gamepad keys map to A=j B=k X=u Y=i, Start=Enter,
Select=Space, L/R=Shift (rear switch up). With the switch down the same
keys arrive as a USB joystick (D-pad = X/Y axes, X/A/B/Y = buttons 1..4)
— bigbox reads those natively too, so both switch positions work. If a
specific button still doesn't respond, run bigbox with BIGBOX_JOY_DEBUG=1
(set it for the service via `sudo systemctl edit bigbox`) to see the raw
evdev/keysym events it actually receives.
EOF
