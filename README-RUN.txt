BigBox App - normal app mode (no system takeover)
=============================================

Get it (any uConsole / Debian / Kali / Linux desktop):
  git clone https://github.com/darkLabz001/bigbox-uconsole.git bigbox
  cd bigbox
  ./run.sh

Optional (adds a desktop launcher, still NO boot takeover):
  ./scripts/install-app.sh

What it does:
- installs missing system deps via apt (Debian/Kali) when possible
- creates .venv and installs Python deps
- launches BigBox as a normal app (close the window to exit)

Options:
  BIGBOX_FULLSCREEN=1 ./run.sh   # fullscreen app (still just an app, no takeover)
  BIGBOX_SKIP_APT=1 ./run.sh     # don't auto-install apt packages

Notes:
- This does NOT enable the boot service / does NOT take over the device.
- Many tools are Debian/Kali oriented (aircrack-ng, nmap, bluez, etc.).
- Some modules need extra hardware (WiFi adapter/monitor mode, BLE, SDR, GPS, etc.).

APPLIANCE MODE (takes over boot, disables desktop manager) - ONLY if you intend it:
  sudo ./scripts/install.sh --appliance
  # or: sudo ./scripts/install-appliance.sh
