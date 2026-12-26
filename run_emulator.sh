#!/bin/bash
# Runs inside the android-emulator-runner script step.
set -u

echo "=== abilist ==="
adb shell getprop ro.product.cpu.abilist | tr -d '\r' | tee abilist.txt
adb shell getprop ro.product.cpu.abilist32 | tr -d '\r' | tee abilist32.txt || true
adb shell getprop ro.build.version.sdk | tr -d '\r' | tee sdk.txt || true

if ! grep -q 'armeabi-v7a' abilist.txt; then
  echo "=== SKIP: armeabi-v7a is not in abilist, this image has no ARM translation ==="
  exit 0
fi

echo "=== root / selinux ==="
adb root || true
adb wait-for-device
echo "getenforce before: $(adb shell getenforce | tr -d '\r')"
adb shell setenforce 0 || true
echo "getenforce after: $(adb shell getenforce | tr -d '\r')"
echo "whoami: $(adb shell whoami | tr -d '\r')"

echo "=== df ==="
adb shell df -h /data /sdcard | tee df_emu.txt
adb shell df -k /data | tee df_emuk.txt

echo "=== obb ==="
adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
mkdir -p obb_only
tar -xf pack.tar -C obb_only obb || tar -xf pack.tar -C obb_only || true
du -sh obb_only || true
adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
rm -rf obb_only
adb shell ls -l /sdcard/Android/obb/com.ea.gp.fifaworld | tee obb_list.txt || true

echo "=== data decision ==="
FREE_KB=$(adb shell df -k /data | tr -d '\r' | tail -n 1 | awk '{print $4}')
echo "free_kb_after_obb=$FREE_KB"
DATA_BYTES=$(tar -tvf pack.tar | awk '$6 ~ /^data\// {s+=$3} END {print s+0}')
echo "data_bytes=$DATA_BYTES"
if [ "${FREE_KB:-0}" -gt $(( DATA_BYTES / 1024 + 102400 )) ]; then
  echo '--- data fits: pushing full data ---'
  mkdir -p data_only
  tar -xf pack.tar -C data_only data || true
  du -sh data_only || true
  adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
  rm -rf data_only
else
  echo '--- data does not fit: obb only ---'
fi
adb shell du -sh /sdcard/Android/data/com.ea.gp.fifaworld || true

echo "=== ini ==="
for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini /data/user/0/com.ea.gp.fifaworld/files/user.ini /data/user/0/com.ea.gp.fifaworld/user.ini ; do
  adb shell mkdir -p "$(dirname "$p")" || true
  adb push user.ini "$p" || true
done
for f in platform.ini product.ini ; do
  adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true
done
adb shell chmod 644 /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini /data/user/0/com.ea.gp.fifaworld/files/user.ini /data/user/0/com.ea.gp.fifaworld/user.ini || true
adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true

echo "=== install ==="
adb install -r app.apk 2>&1 | tee install.txt
if grep -q 'Success' install.txt; then echo "INSTALL=SUCCESS"; else echo "INSTALL=FAILED"; fi

adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
adb shell appops set com.ea.gp.fifaworld MANAGE_EXTERNAL_STORAGE allow || true

echo "=== run ==="
adb logcat -c || true
adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 3
adb shell pidof com.ea.gp.fifaworld > pid.txt || true
echo "pid: $(cat pid.txt)"
sleep 22
adb exec-out screencap -p > shot_early.png || true
timeout 90 adb logcat -v time > logcat.txt || true
adb exec-out screencap -p > shot1.png || true
adb logcat -d -v time > logcat_dump.txt || true
adb shell pidof com.ea.gp.fifaworld > alive.txt || true
echo "alive at end: $(cat alive.txt)"

echo "=== exit-info ==="
adb shell dumpsys activity exit-info com.ea.gp.fifaworld > exit.txt 2>&1 || true
grep -E 'timestamp=|reason=|status=|description=' exit.txt | head -20 || true

echo "=== tombstone ==="
adb shell ls -l /data/tombstones > tomb_list.txt 2>&1 || true
cat tomb_list.txt || true
adb shell 'cat $(ls -t /data/tombstones/tombstone_* 2>/dev/null | head -1) 2>/dev/null | head -40' > tomb.txt || true
cat tomb.txt || true

echo "=== crash buffer ==="
adb logcat -b crash -d -v time > crashbuf.txt 2>&1 || true
grep -E 'Fatal signal|signal 8|signal 11|libndk|houdini|DEBUG' crashbuf.txt | head -25 || true

echo "=== hits ==="
grep -i -E 'IniLoad|user\.ini|log_fifa|startupconsole|directip' logcat.txt logcat_dump.txt > hits.txt || true
cat hits.txt || true

echo "=== engine tail ==="
grep -i -E 'wrap_printf|wrap_puts|FIFA14|Mounting|Fatal signal|signal 8' logcat.txt > engine.txt || true
tail -40 engine.txt || true

echo "=== crash grep ==="
grep -i -E 'SIGFPE|SIGSEGV|SIGILL|Fatal signal|has died|debuggerd|houdini|ndk_translation' logcat.txt | tail -20 > crash.txt || true
cat crash.txt || true

echo "=== files ==="
adb shell ls -R /sdcard/Android/data/com.ea.gp.fifaworld > files.txt || true
head -20 files.txt || true

echo "=== SUMMARY ==="
echo "SDK=$(cat sdk.txt 2>/dev/null)"
echo "ABILIST=$(cat abilist.txt 2>/dev/null | head -1)"
echo "INSTALL=$(grep -o 'Success' install.txt | head -1)"
echo "PID=$(cat pid.txt 2>/dev/null)"
echo "ALIVE=$(cat alive.txt 2>/dev/null)"
echo "INI=$(grep -o 'user.ini nKeys\[[0-9]*\]' hits.txt | head -1)"
echo "LAST_ENGINE=$(tail -1 engine.txt 2>/dev/null)"
echo "SIGNAL=$(grep -o 'signal [0-9]* ([A-Z]*)' tomb.txt 2>/dev/null | head -1)"
