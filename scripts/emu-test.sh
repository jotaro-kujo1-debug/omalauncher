#!/bin/bash
# Emulator proof: install APK, launch, drive linux setup UI taps from
# uiautomator hierarchy, capture rootfs extract proof or exact failure.
mkdir -p emu-logs
exec > >(tee emu-logs/emu-test.log) 2>&1
set -x
adb wait-for-device
adb shell getprop ro.product.cpu.abilist
adb shell getprop ro.build.version.sdk
adb logcat -c || true
adb install -r dist/omadeck-debug.apk; echo "install exit: $?"
adb shell pm list packages | grep -i oma || true
adb shell monkey -p dev.omalauncher -c android.intent.category.LAUNCHER 1 || true
sleep 20
adb shell pidof dev.omalauncher || true

dump_ui() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 && adb pull /sdcard/ui.xml "emu-logs/ui-$1.xml" >/dev/null 2>&1
  cp "emu-logs/ui-$1.xml" emu-logs/ui.xml 2>/dev/null || true
}
tap_text() {
  dump_ui "before-$2"
  python3 - "$1" "emu-logs/ui-before-$2.xml" <<'PY' > emu-logs/tap-coords.txt
import re,sys
text,path=sys.argv[1],sys.argv[2]
try: data=open(path,encoding='utf-8',errors='ignore').read()
except Exception: data=''
for m in re.finditer(r'text="([^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',data):
    if text.lower() in m.group(1).lower():
        x=(int(m.group(2))+int(m.group(4)))//2; y=(int(m.group(3))+int(m.group(5)))//2
        print(x,y); break
PY
  read -r x y < emu-logs/tap-coords.txt || true
  if [ -n "${x:-}" ] && [ -n "${y:-}" ]; then
    echo "tap '$1' at $x $y"
    adb shell input tap "$x" "$y"
    sleep 3
    dump_ui "after-$2"
    return 0
  fi
  echo "tap text not found: $1"
  return 1
}

adb exec-out screencap -p > emu-logs/screen-welcome.png || true
tap_text "also set up Arch Linux" linux-choice || true
adb exec-out screencap -p > emu-logs/screen-linux-choice.png || true
tap_text "start and set up linux" start-linux || tap_text "start" start || true

# Poll setup: rootfs extract writes files under app files dir. Success =
# rootfs tree present with etc/os-release or usr/bin; failure = setup stopped
# text, FATAL, or timeout. Either outcome is captured exact.
for i in $(seq 1 40); do
  sleep 15
  dump_ui "poll-$i"
  adb shell run-as dev.omalauncher ls files 2>&1 | tee emu-logs/files-poll.txt | head -40 || true
  if adb shell run-as dev.omalauncher ls files/arch/etc/os-release >/dev/null 2>&1; then
    echo "ROOTFS EXTRACT PROOF: files/arch/etc/os-release present at poll $i"
    adb shell run-as dev.omalauncher cat files/arch/etc/os-release || true
    adb shell run-as dev.omalauncher du -sh files/arch 2>&1 | head -5 || true
    break
  fi
  if grep -qiE 'setup stopped|rootfs failed|try again' emu-logs/ui.xml 2>/dev/null; then
    echo "SETUP FAILURE UI at poll $i"
    grep -oiE 'text="[^"]*(setup stopped|rootfs failed|try again)[^"]*"' emu-logs/ui.xml || true
    break
  fi
  adb shell pidof dev.omalauncher || { echo "APP DIED at poll $i"; break; }
done

adb shell dumpsys activity activities | grep -A3 -i oma | head -40 || true
adb exec-out screencap -p > emu-logs/screen.png || true
dump_ui final
adb shell run-as dev.omalauncher ls -la files cache 2>&1 | head -60 || true
adb shell run-as dev.omalauncher ls files/arch 2>&1 | head -40 || true
adb logcat -d > emu-logs/logcat-full.txt || true
grep -iE "bootstrap|rootfs|omalauncher|AndroidRuntime|FATAL" emu-logs/logcat-full.txt > emu-logs/logcat-filtered.txt || true
grep -iE "rootfs:|rootfs failed|setup failed|setup cancelled" emu-logs/logcat-full.txt || true
wc -l emu-logs/* || true
