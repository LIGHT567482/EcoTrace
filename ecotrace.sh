#!/usr/bin/env bash
# ecotrace.sh - one command that automates the whole setup and run.
# It creates a virtual environment, installs all requirements
# (including the Android emulator if missing), checks that
# everything is present, then runs the entire system:
# the Django backend, the web dev server, and the EcoTrace
# Android app on the emulator/device.

set -u

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"

log() { printf '[ecotrace.sh] %s\n' "$*"; }
die() { printf '[ecotrace.sh] ERROR: %s\n' "$*" >&2; exit 1; }

# ---------------------------------------------------------------- 1. virtual environment
VENV_DIR="$PROJECT_DIR/.venv"
if [ ! -x "$VENV_DIR/bin/python" ]; then
  log "Creating virtual environment at $VENV_DIR"
  python3 -m venv "$VENV_DIR" || die "Failed to create virtual environment"
fi
VENV_PY="$VENV_DIR/bin/python"
[ -x "$VENV_PY" ] || die "Virtual environment python not found"

# ---------------------------------------------------------------- 2. install python requirements
if [ -f backend/requirements.txt ]; then
  log "Installing Python requirements from backend/requirements.txt"
  "$VENV_PY" -m pip install -r backend/requirements.txt >/dev/null 2>&1 || die "pip install failed"
fi

# ---------------------------------------------------------------- 3. Android tools (adb, emulator, sdkmanager)
SDK_ROOT="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}"
find_tool() {
  local n="$1" p
  if command -v "$n" >/dev/null 2>&1; then command -v "$n"; return 0; fi
  for p in "$SDK_ROOT/platform-tools/$n" "$SDK_ROOT/emulator/$n" "$SDK_ROOT/cmdline-tools/latest/bin/$n"; do
    if [ -x "$p" ]; then printf '%s\n' "$p"; return 0; fi
  done
  return 1
}
ADB="$(find_tool adb)" || die "adb not found"
EMULATOR_BIN="$(find_tool emulator || true)"
if [ -z "$EMULATOR_BIN" ]; then
  log "emulator not found; installing via sdkmanager"
  SDKM="$(find_tool sdkmanager)" || die "sdkmanager not found"
  yes | "$SDKM" --licenses >/dev/null 2>&1
  "$SDKM" --install emulator platform-tools >/dev/null 2>&1 || die "failed to install emulator"
  EMULATOR_BIN="$(find_tool emulator)"
fi
AVDM="$(find_tool avdmanager || true)"

# ---------------------------------------------------------------- 4. check everything is there
log "Checking virtual environment and Android tools"
"$VENV_PY" -c "import django, rest_framework, corsheaders, dotenv, PIL, jwt" || die "Python requirements missing in venv"
adb version >/dev/null 2>&1 || die "adb is not working"
[ -f EcoTrace-Android.apk ] || die "APK EcoTrace-Android.apk not found"
[ -n "$EMULATOR_BIN" ] || die "emulator not found"
log "All checks passed."

# ---------------------------------------------------------------- 5. make sure a device is available
has_device() { adb devices 2>/dev/null | tail -n +2 | grep -qE '[[:space:]]device([[:space:]]|$)'; }
if ! has_device; then
  log "No adb device; starting emulator"
  AVD_NAME=""
  if [ -d "$HOME/.android/avd" ]; then
    for d in "$HOME/.android/avd"/*.avd; do
      if [ -d "$d" ]; then AVD_NAME="$(basename "$d" .avd)"; break; fi
    done
  fi
  if [ -z "$AVD_NAME" ] && [ -n "$AVDM" ]; then
    AVD_NAME="$("$AVDM" list target 2>/dev/null | grep -o 'sys-img;[^ ]*' | head -1 | cut -d';' -f2)"
  fi
  if [ -n "$AVD_NAME" ]; then
    log "Starting emulator AVD $AVD_NAME"
    setsid nohup "$EMULATOR_BIN" -avd "$AVD_NAME" -no-window -no-audio >/tmp/ecotrace-emulator.log 2>&1 &
  else
    die "No device and no AVD to start"
  fi
  for _ in $(seq 1 90); do
    has_device && break
    sleep 1
  done
  has_device || die "Emulator did not start (see /tmp/ecotrace-emulator.log)"
  log "Waiting for emulator boot to complete"
  for _ in $(seq 1 180); do
    [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d ' \r')" = "1" ] && break
    sleep 1
  done
fi

# ---------------------------------------------------------------- 6. app on the device
APP_PKG="com.ecotrace.ecotrace"
APK_PATH="$PROJECT_DIR/EcoTrace-Android.apk"

if ! adb shell pm list packages 2>/dev/null | tr -d '\r' | grep -q "^package:$APP_PKG$"; then
  log "App not installed on device; installing APK"
  adb install -r "$APK_PATH" || die "adb install failed"
else
  log "App already installed on device (last instance kept)"
fi

RUNNING="$(adb shell pidof "$APP_PKG" 2>/dev/null | tr -d ' \r')"
if [ -z "$RUNNING" ]; then
  log "App not running; launching"
  COMPONENT="$(adb shell cmd package resolve-activity --brief "$APP_PKG" 2>/dev/null | tail -1 | tr -d '\r')"
  if [ -n "$COMPONENT" ]; then
    adb shell am start -n "$COMPONENT" 2>/dev/null || adb shell monkey -p "$APP_PKG" -c android.intent.category.LAUNCHER 1
  else
    adb shell monkey -p "$APP_PKG" -c android.intent.category.LAUNCHER 1
  fi
  for _ in $(seq 1 30); do
    RUNNING="$(adb shell pidof "$APP_PKG" 2>/dev/null | tr -d ' \r')"
    [ -n "$RUNNING" ] && break
    sleep 1
  done
  [ -n "$RUNNING" ] && log "App launched (pid $RUNNING)"
else
  log "App already running (pid $RUNNING)"
fi

# ---------------------------------------------------------------- 7. run the entire system
# migrations (idempotent)
(cd backend && "$VENV_PY" manage.py migrate >/tmp/ecotrace-migrate.log 2>&1) || log "migrate warning (see /tmp/ecotrace-migrate.log)"
(cd backend && "$VENV_PY" manage.py seed_roles >/tmp/ecotrace-seed.log 2>&1) || log "seed warning (see /tmp/ecotrace-seed.log)"

if curl -s -o /dev/null --max-time 2 http://127.0.0.1:8000/; then
  log "Django backend already running"
else
  log "Starting Django backend"
  (cd backend && setsid nohup "$VENV_PY" manage.py runserver 0.0.0.0:8000 >/tmp/ecotrace-backend.log 2>&1 &)
fi

if command -v npm >/dev/null 2>&1; then
  if curl -s -o /dev/null --max-time 2 http://localhost:5173/; then
    log "Web dev server already running"
  else
    log "Starting web dev server"
    (cd web && setsid nohup npm run dev >/tmp/ecotrace-web.log 2>&1 &)
  fi
fi

# wait for the backend to answer
for _ in $(seq 1 30); do
  if curl -s -o /dev/null http://127.0.0.1:8000/; then break; fi
  sleep 1
done

# wait for the web server, then open the system in Chrome
WEB_URL="http://localhost:5173/"
for _ in $(seq 1 30); do
  if curl -s -o /dev/null "$WEB_URL"; then break; fi
  sleep 1
done
BROWSER_BIN="$(find_tool google-chrome || find_tool google-chrome-stable || find_tool chromium || true)"
ROLES="consumer collector recycler admin"
if [ -n "$BROWSER_BIN" ]; then
  # One Chrome profile per role, so each role keeps its own login session.
  for ROLE in $ROLES; do
    log "Opening $WEB_URL as $ROLE (auto sign-in)"
    PROFILE_DIR="$HOME/.config/ecotrace-chrome-$ROLE"
    setsid nohup "$BROWSER_BIN" \
      --user-data-dir="$PROFILE_DIR" \
      --no-first-run --no-default-browser-check \
      --new-window "${WEB_URL}demo-login/$ROLE" >/dev/null 2>&1 &
  done
else
  log "Chrome not found; opening $WEB_URL with the default browser"
  setsid nohup xdg-open "$WEB_URL" >/dev/null 2>&1 &
fi

log "ecotrace.sh finished setup; services are running in the background."
