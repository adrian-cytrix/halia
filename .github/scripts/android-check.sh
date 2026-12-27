#!/usr/bin/env bash
# Installs the release APK on the running emulator, starts it and opens each
# tab. Fails if Halia crashes or closes. Screenshots go to shots/.
set -euo pipefail
app=com.example.zerosum
api=$(adb shell getprop ro.build.version.sdk | tr -d '\r')
mkdir -p shots
adb install build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am start -W -n "$app/.MainActivity"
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
for i in 1 2 3 4; do
  adb shell input tap $((w * (2 * i + 1) / 10)) $((h - ${TAB_OFFSET:-170}))
  sleep 5
  alive "tab $i"; shot "tab$i"
done
adb logcat -d -v brief | grep -E "flutter|AndroidRuntime" | tail -40 || true
