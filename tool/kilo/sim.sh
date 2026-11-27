#!/usr/bin/env bash
# Kilo simulator helper. Usage:
#   tool/kilo/sim.sh build            build the develop flavour for the simulator
#   tool/kilo/sim.sh run [entry]      build, install and launch (entry defaults to lib/main.dart)
#   tool/kilo/sim.sh shot <name>      screenshot to $KILO_SHOTS/<name>.png
#   tool/kilo/sim.sh dark|light       switch the simulator appearance
set -euo pipefail
cd "$(dirname "$0")/../.."
UDID="${KILO_SIM:-$(xcrun simctl list devices | grep 'Kilo - iPhone 16e' | grep -oE '[0-9A-F-]{36}' | head -1)}"
SHOTS="${KILO_SHOTS:-/tmp/kilo-shots}"
BID=com.opennutritracker.ont.opennutritracker.develop
mkdir -p "$SHOTS"
case "${1:-}" in
  build)
    fvm flutter build ios --simulator --debug --flavor develop -t "${2:-lib/main.dart}" ;;
  run)
    fvm flutter build ios --simulator --debug --flavor develop -t "${2:-lib/main.dart}" >/dev/null
    APP=build/ios/iphonesimulator/Runner.app
    xcrun simctl terminate "$UDID" "$BID" 2>/dev/null || true
    xcrun simctl install "$UDID" "$APP"
    xcrun simctl launch "$UDID" "$BID" ;;
  shot)
    xcrun simctl io "$UDID" screenshot "$SHOTS/$2.png" >/dev/null && echo "$SHOTS/$2.png" ;;
  dark|light)
    xcrun simctl ui "$UDID" appearance "$1" ;;
  *) sed -n '2,7p' "$0"; exit 1 ;;
esac
