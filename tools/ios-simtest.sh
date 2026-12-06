#!/bin/bash
# Start de app op een iPad- en iPhone-simulator (nieuwste iOS) en faal als hij crasht.
# Aanleiding: 1.0.78 crashte bij opstarten op iPadOS 27.2 (geen UIScene-levenscyclus, Apple-afkeuring 06-12-2026).
# Draait in Codemagic vóór het bouwen van de IPA; een crash = geen upload naar TestFlight.
set -euo pipefail
OUT="${CM_BUILD_DIR:-$PWD}/build/simtest"; mkdir -p "$OUT"
flutter build ios --simulator --debug
APP=build/ios/iphonesimulator/Runner.app
BUNDLE=nl.sbuilder.yessfish
RT=$(xcrun simctl list runtimes -j | python3 -c "import json,sys;r=[x for x in json.load(sys.stdin)[\"runtimes\"] if x[\"isAvailable\"] and x[\"platform\"]==\"iOS\"];r.sort(key=lambda x:[int(p) for p in x[\"version\"].split(\".\")]);print(r[-1][\"identifier\"])")
echo "runtime: $RT"
kies() { xcrun simctl list devicetypes -j | python3 -c "import json,sys;t=[d for d in json.load(sys.stdin)[\"devicetypes\"] if d[\"name\"].startswith(\"$1\")];print(t[-1][\"identifier\"] if t else \"\")"; }
FOUT=0
for NAAM in "iPad Air 11-inch (M3)|iPad Air|iPad" "iPhone 17 Pro Max|iPhone 16 Pro Max|iPhone"; do
  DT=""; IFS="|" read -ra OPT <<< "$NAAM"; for o in "${OPT[@]}"; do DT=$(kies "$o"); [ -n "$DT" ] && break; done
  KORT=$(echo "${OPT[0]}" | tr -cd "[:alnum:]")
  UDID=$(xcrun simctl create "simtest-$KORT" "$DT" "$RT"); echo "$KORT: $DT $UDID"
  xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b
  xcrun simctl status_bar "$UDID" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 || true
  xcrun simctl install "$UDID" "$APP"
  PID=$(xcrun simctl launch "$UDID" "$BUNDLE" | awk "{print \$NF}"); echo "pid $PID"
  sleep 30
  if ps -p "$PID" >/dev/null; then echo "OK $KORT: app draait na 30 s"; else echo "FOUT $KORT: app is gestopt/gecrasht"; FOUT=1; fi
  xcrun simctl io "$UDID" screenshot "$OUT/$KORT.png" || true
  xcrun simctl shutdown "$UDID" || true
done
cp ~/Library/Logs/DiagnosticReports/Runner*.ips "$OUT/" 2>/dev/null || true
ls -la "$OUT"
exit $FOUT
