#!/bin/bash
# Emulator log capture: install APK, launch, dump logcat + app files.
# APK is arm64-v8a only; x86_64 emulator may reject it
# (INSTALL_FAILED_NO_MATCHING_ABIS) or run it via ARM translation.
# Either outcome is captured - that is the point: logs without the phone.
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
sleep 45
adb shell pidof dev.omalauncher || true
adb shell dumpsys activity activities | grep -A3 -i oma | head -40 || true
# Trigger surface: screenshot + UI hierarchy for the record
adb exec-out screencap -p > emu-logs/screen.png || true
adb shell uiautomator dump /sdcard/ui.xml && adb pull /sdcard/ui.xml emu-logs/ui.xml || true
adb shell run-as dev.omalauncher ls -la files cache 2>&1 | head -60 || true
adb logcat -d > emu-logs/logcat-full.txt || true
grep -iE "bootstrap|rootfs|omalauncher|AndroidRuntime|FATAL" emu-logs/logcat-full.txt > emu-logs/logcat-filtered.txt || true
wc -l emu-logs/*
