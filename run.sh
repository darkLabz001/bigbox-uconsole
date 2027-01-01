#!/usr/bin/env bash
# BigB0X launcher (desktop/app mode).
# - Creates/uses a local venv
# - Installs Python deps if needed
# - Installs missing system deps on Debian/Kali (apt) when available
# - Launches BigB0X (windowed by default; set BIGBOX_FULLSCREEN=1 for fullscreen)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"
VENV="$ROOT/.venv"
PY="$VENV/bin/python"
PIP="$VENV/bin/pip"
STAMP="$VENV/.deps-ok"

is_debian_like() {
  [[ -f /etc/os-release ]] && grep -qiE 'debian|kali|ubuntu|raspbian|linuxmint|pop' /etc/os-release
}

have() { command -v "$1" >/dev/null 2>&1; }

install_system_deps() {
  if ! is_debian_like; then
    echo "[BigBox] Non-Debian system detected; skipping apt deps (install equivalents manually)."
    return 0
  fi
  if ! have apt-get; then return 0; fi
  local pkgs=(
    python3 python3-venv python3-pip python3-dev
    python3-pygame python3-evdev python3-pil python3-serial
    alsa-utils libturbojpeg0 rfkill
    xterm xdotool unclutter dbus-x11
    iw iproute2 network-manager bluez
    nmap aircrack-ng hcxdumptool tshark ffmpeg curl hostapd dnsmasq
    wireless-tools ethtool usbutils pciutils psmisc procps
  )
  local missing=()
  for p in "${pkgs[@]}"; do
    dpkg -s "$p" >/dev/null 2>&1 || missing+=("$p")
  done
  if ((${#missing[@]} == 0)); then
    return 0
  fi
  echo "[BigBox] Missing system packages: ${missing[*]}"
  if [[ "${BIGBOX_SKIP_APT:-0}" == "1" ]]; then
    echo "[BigBox] BIGBOX_SKIP_APT=1 set; skipping apt install."
    return 0
  fi
  if [[ "$(id -u)" -eq 0 ]]; then
    apt-get update || true
    for p in "${missing[@]}"; do apt-get install -y --no-install-recommends "$p" || true; done
  elif have sudo; then
    echo "[BigBox] Installing system deps via sudo apt (you may be prompted)..."
    sudo apt-get update || true
    for p in "${missing[@]}"; do sudo apt-get install -y --no-install-recommends "$p" || true; done
  else
    echo "[BigBox] sudo not available; run as root or install deps manually."
  fi
}

ensure_venv() {
  if [[ ! -x "$PY" ]]; then
    echo "[BigBox] Creating virtualenv..."
    python3 -m venv --system-site-packages "$VENV"
  fi
  if [[ ! -f "$STAMP" ]]; then
    echo "[BigBox] Installing Python dependencies..."
    "$PIP" install --upgrade pip wheel setuptools >/dev/null
    "$PIP" install --prefer-binary -r "$ROOT/requirements.txt" || {
      echo "[BigBox] Retrying with minimal deps..."
      grep -vE '^(pandas|numpy|openai|sqlalchemy|python-nmap|flask|flask-socketio|flask-cors)$' "$ROOT/requirements.txt" > /tmp/bigbox-reqs-min.txt
      "$PIP" install --prefer-binary -r /tmp/bigbox-reqs-min.txt || true
    }
    touch "$STAMP"
  fi
}

install_system_deps
ensure_venv

if [[ "${BIGBOX_SKIP_LAUNCH:-0}" == "1" ]]; then
  echo "[BigBox] Setup complete. Launch with: $ROOT/run.sh"
  exit 0
fi

export PYTHONUNBUFFERED=1
# Default to windowed desktop/app mode unless fullscreen requested.
if [[ "${BIGBOX_FULLSCREEN:-0}" != "1" ]]; then
  export BIGBOX_DEV=1
fi

echo "[BigBox] Starting (close window or Ctrl+C to exit)..."
exec "$PY" -m bigbox "$@"
