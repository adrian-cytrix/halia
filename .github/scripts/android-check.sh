#!/usr/bin/env bash
# Installs the release APK on the running emulator, starts it and opens each
# tab. Fails if Halia crashes or closes, or a plugin doesn't load. Screenshots
# go to shots/, and to the log for readers who can't download artifacts.
set -euo pipefail
app=io.github.adrian_cytrix.halia
api=$(adb shell getprop ro.build.version.sdk | tr -d '\r')
mkdir -p shots
adb install build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am start -W -n "$app/com.example.zerosum.MainActivity"
shot() { adb exec-out screencap -p > "shots/api$api-$1.png"; }
alive() {
  if ! adb shell pidof "$app" > /dev/null; then
    adb logcat -d -v brief '*:E' | tail -100
    echo "::error::Halia closed on Android API $api ($1)"
    exit 1
  fi
}
sleep 25
alive start; shot home
size=$(adb shell wm size | tail -1 | tr -d '\r' | sed 's/.*: //')
w=${size%x*}; h=${size#*x}
# Five tabs and the add button share the bar.
for i in 1 2 3 4; do
  adb shell input tap $((w * (2 * i + 1) / 12)) $((h - ${TAB_OFFSET:-170}))
  sleep 5
  alive "tab $i"; shot "tab$i"
done
log=$(adb logcat -d -v brief)
grep -E "flutter|AndroidRuntime" <<< "$log" | tail -40 || true
if grep -q "Error registering plugin" <<< "$log"; then
  grep -A20 "Error registering plugin" <<< "$log" | head -60
  echo "::error::A plugin didn't load on Android API $api"
  exit 1
fi
echo "::group::Screenshots (base64 PNG)"
for f in shots/*.png; do echo "SHOT $(basename "$f") $(base64 -w0 "$f")"; done
echo "::endgroup::"
