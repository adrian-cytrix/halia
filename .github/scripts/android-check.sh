#!/usr/bin/env bash
# Installs the release APK on the running emulator, starts it and opens each
# tab. Fails if Halia crashes or closes, or a plugin doesn't load. Screenshots
# go to shots/, and to the log for readers who can't download artifacts.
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
# Five tabs and the add button share the bar.
for i in 1 2 3 4; do
  adb shell input tap $((w * (2 * i + 1) / 12)) $((h - ${TAB_OFFSET:-170}))
  sleep 5
  alive "tab $i"; shot "tab$i"
done
# Back up, delete everything, then restore, through the system's file dialogs.
# Finds things by their text, or content description in Flutter's screens.
ui() {
  for _ in 1 2 3; do
    adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1 || true
    if adb shell cat /sdcard/ui.xml 2> /dev/null > ui.xml && [ -s ui.xml ]; then return 0; fi
    sleep 2
  done
  return 1
}
find_text() { python3 .github/scripts/ui_find.py ui.xml "$1"; }
tap() {
  local at
  for _ in 1 2 3 4 5 6 7 8; do
    if ui && at=$(find_text "$1"); then
      # shellcheck disable=SC2086
      adb shell input tap $at
      sleep 3
      return 0
    fi
    [ "${2:-}" = scroll ] && adb shell input swipe $((w / 2)) $((h * 7 / 10)) $((w / 2)) $((h * 3 / 10)) 300
    sleep 2
  done
  shot "missing"
  python3 .github/scripts/ui_find.py ui.xml --list || true
  echo "::error::No '$1' on screen on Android API $api"
  return 1
}
# Whether the page's background is "dark" or "light".
background_is() {
  adb exec-out screencap | python3 -c '
import struct, sys
raw = sys.stdin.buffer.read()
w, h = struct.unpack("<II", raw[:8])
at = len(raw) - w * h * 4 + (w * (h * 7 // 10) + w // 2) * 4
shade = "dark" if max(raw[at : at + 3]) < 80 else "light"
print("The page is", shade)
sys.exit(shade != sys.argv[1])' "$1"
}
backup_check() {
  adb shell input tap $((w / 12)) $((h - ${TAB_OFFSET:-170})) && sleep 3 &&
    tap "Settings" &&
    # A setting is stored with the records, so it shows whether they are back.
    tap "Dark" && shot "backup1-dark" &&
    tap "Back up my data" scroll && sleep 3 && shot "backup2-save" &&
    tap "SAVE" && sleep 3 && shot "backup3-saved" &&
    adb shell ls -l /sdcard/Download/ &&
    tap "Delete my data on this device" scroll && tap "Delete" && sleep 5 &&
    shot "backup4-empty" && background_is light &&
    adb shell input tap $((w / 12)) $((h - ${TAB_OFFSET:-170})) && sleep 3 &&
    tap "Settings" && tap "Restore a backup" scroll && sleep 3 && shot "backup5-pick" &&
    tap "Halia-backup-" && sleep 3 && shot "backup6-confirm" &&
    tap "Replace" && shot "backup7-restored" && sleep 5 && background_is dark
}
backup=ok
backup_check || backup=failed
alive "backup"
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
if [ "$backup" != ok ]; then
  echo "::error::Back up and restore didn't work on Android API $api"
  exit 1
fi
