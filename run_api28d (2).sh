#!/bin/bash
# API 28 x86 full run: boot the game, tap through, collect every log.
set -u

FAIL=0
fail() { echo "FAIL: $*"; FAIL=1; }

echo "=== abilist ==="
adb shell getprop ro.product.cpu.abilist | tr -d '\r' | tee abilist.txt
adb shell getprop ro.build.version.sdk | tr -d '\r' | tee sdk.txt || true
adb shell wm size | tr -d '\r' | tee wmsize.txt || true
if ! grep -q 'armeabi-v7a' abilist.txt; then
  echo "=== SKIP: armeabi-v7a missing ==="
  exit 0
fi

echo "=== root ==="
adb root || true
adb wait-for-device
adb shell setenforce 0 || true
echo "getenforce: $(adb shell getenforce | tr -d '\r') whoami: $(adb shell whoami | tr -d '\r')"
adb shell df -h /data /sdcard | tee df_emu.txt

echo "=== push obb ==="
adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
mkdir -p obb_only
tar -xf pack.tar -C obb_only obb || tar -xf pack.tar -C obb_only || true
adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
rm -rf obb_only
adb shell ls -l /sdcard/Android/obb/com.ea.gp.fifaworld | tee obb_list.txt || true

echo "=== push data ==="
FREE_KB=$(adb shell df -k /data | tr -d '\r' | tail -n 1 | awk '{print $4}')
DATA_BYTES=$(tar -tvf pack.tar | awk '$6 ~ /^data\// {s+=$3} END {print s+0}')
echo "free_kb_after_obb=$FREE_KB data_bytes=$DATA_BYTES"
if [ "${FREE_KB:-0}" -gt $(( DATA_BYTES / 1024 + 102400 )) ]; then
  echo '--- data fits ---'
  mkdir -p data_only
  tar -xf pack.tar -C data_only data || true
  adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
  rm -rf data_only
else
  echo '--- data does not fit: obb only ---'
fi

echo "=== ini ==="
for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini /data/user/0/com.ea.gp.fifaworld/files/user.ini /data/user/0/com.ea.gp.fifaworld/user.ini ; do
  adb shell mkdir -p "$(dirname "$p")" || true
  adb push user.ini "$p" || true
done
for f in platform.ini product.ini ; do adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
adb shell chmod 644 /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini /data/user/0/com.ea.gp.fifaworld/files/user.ini /data/user/0/com.ea.gp.fifaworld/user.ini || true
adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true

echo "=== install ==="
adb install -r app.apk 2>&1 | tee install.txt
if grep -q 'Success' install.txt; then
  echo "INSTALL=SUCCESS"
else
  echo "INSTALL=FAILED"
  fail "install failed - app.apk was rejected (corrupt or a Drive quota page?)"
fi
adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true

echo "=== run with interaction ==="
adb logcat -c || true
timeout 260 adb logcat -v time > logcat.txt &
LOGPID=$!
adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 3
adb shell pidof com.ea.gp.fifaworld > pid.txt || true
echo "pid: $(cat pid.txt)"

W=$(adb shell wm size | tr -d '\r' | sed 's/.*: //' | cut -dx -f1)
H=$(adb shell wm size | tr -d '\r' | sed 's/.*: //' | cut -dx -f2)
echo "screen=${W}x${H}"

sleep 22
# the game renders in landscape: take the real display size from the screenshot, not wm size
adb exec-out screencap -p > s1.png || true
adb exec-out screencap > s1.raw || true
W=$(python3 -c "import struct;d=open('s1.raw','rb').read(16);print(struct.unpack('<I',d[0:4])[0])" 2>/dev/null || echo 0)
H=$(python3 -c "import struct;d=open('s1.raw','rb').read(16);print(struct.unpack('<I',d[4:8])[0])" 2>/dev/null || echo 0)
if [ "${W:-0}" -lt 100 ] || [ "${H:-0}" -lt 100 ]; then
  W=$(adb shell wm size | tr -d '\r' | sed 's/.*: //' | cut -dx -f1)
  H=$(adb shell wm size | tr -d '\r' | sed 's/.*: //' | cut -dx -f2)
fi
echo "screen=${W}x${H} (from screenshot)"
adb shell dumpsys window displays 2>/dev/null | grep -i -E 'cur=|init=' | head -4 || true
echo "s1 taken"
shot=1
shot_take() {
  shot=$((shot+1))
  adb exec-out screencap -p > "s${shot}.png" || true
  adb exec-out screencap > "s${shot}.raw" || true
  echo "s${shot} taken ($1)"
}
# bytes that differ between two raw captures: a small animation changes a few, a new screen changes most
diff_bytes() { cmp -l "$1" "$2" 2>/dev/null | wc -l; }
tap_try() {
  local label="$1" X="$2" Y="$3" prev="s${shot}.raw" n
  echo "tap $label at $X,$Y"
  adb shell input tap "$X" "$Y" || true
  sleep 12
  shot_take "$label"
  n=$(diff_bytes "$prev" "s${shot}.raw")
  echo "DIFF_BYTES after $label = $n"
  if [ "${n:-0}" -lt 40960 ]; then
    echo "SCREEN_UNCHANGED after $label"
    return 1
  fi
  echo "SCREEN_CHANGED after $label"
  return 0
}
# start button ("Vamos jogar!") sits at about 50% across, 71% down in the landscape frame
if ! tap_try start $(( W * 50 / 100 )) $(( H * 71 / 100 )); then
  tap_try center $(( W / 2 )) $(( H / 2 )) || \
  tap_try bottom $(( W / 2 )) $(( H * 85 / 100 )) || \
  tap_try topright $(( W * 85 / 100 )) $(( H * 15 / 100 )) || true
fi
# age screen: press AGREE at about 50% across, 86% down
if ! tap_try agree $(( W * 50 / 100 )) $(( H * 86 / 100 )); then
  echo "swipe on the year column, then AGREE again"
  adb shell input swipe $(( W * 72 / 100 )) $(( H * 55 / 100 )) $(( W * 72 / 100 )) $(( H * 35 / 100 )) 400 || true
  sleep 2
  tap_try agree2 $(( W * 50 / 100 )) $(( H * 86 / 100 )) || \
  tap_try center $(( W / 2 )) $(( H / 2 )) || \
  tap_try bottom $(( W / 2 )) $(( H * 92 / 100 )) || true
fi
# main menu: open a quick match, then the tournaments tab, to force a server connection
tap_try menu_quick $(( W * 43 / 100 )) $(( H * 30 / 100 )) || \
tap_try menu_tournaments $(( W * 72 / 100 )) $(( H * 30 / 100 )) || true
sleep 25
shot_take final
adb shell pidof com.ea.gp.fifaworld > alive.txt || true
echo "alive: $(cat alive.txt)"
kill $LOGPID 2>/dev/null || true
adb logcat -d -v time > logcat_dump.txt || true

echo "=== exit-info ==="
adb shell dumpsys activity exit-info com.ea.gp.fifaworld > exit.txt 2>&1 || true
grep -E 'timestamp=|reason=|status=|description=' exit.txt | head -20 || true

echo "=== logs dir ==="
adb shell ls -lR /sdcard/Android/data/com.ea.gp.fifaworld/logs > logsdir.txt 2>&1 || true
cat logsdir.txt || true
for f in $(adb shell "find /sdcard/Android/data/com.ea.gp.fifaworld/logs -type f" 2>/dev/null | tr -d '\r'); do
  echo "----- FILE $f -----"
  adb shell "head -200 '$f'" 2>&1 | head -200
done

echo "=== log_fifa search ==="
adb shell "find /sdcard /data/user/0/com.ea.gp.fifaworld -name 'log_fifa*' -type f" 2>/dev/null | tr -d '\r' | tee logfifa_find.txt || true
for f in $(cat logfifa_find.txt); do
  echo "----- LOGFIFA $f -----"
  adb shell "head -200 '$f'" 2>&1 | head -200
done

echo "=== fifa log files (any name) ==="
adb shell "find /sdcard /data/user/0/com.ea.gp.fifaworld /data/data/com.ea.gp.fifaworld -iname '*fifa*' -type f" 2>/dev/null | tr -d '\r' | tee fifafiles.txt || true
for f in $(cat fifafiles.txt 2>/dev/null); do
  echo "----- FILE $f -----"
  adb shell "head -200 '$f'" 2>&1 | head -200
done

echo "=== app files dir ==="
adb shell "ls -lR /sdcard/Android/data/com.ea.gp.fifaworld/files" 2>&1 | head -40 || true
adb shell "ls -l /sdcard/Documents" 2>&1 | head -20 || true

echo "=== user.ini on device ==="
adb shell "cat /sdcard/Android/data/com.ea.gp.fifaworld/user.ini" 2>&1 | head -30 || true

echo "=== app data tree ==="
adb shell ls -lR /sdcard/Android/data/com.ea.gp.fifaworld > files.txt || true
head -60 files.txt || true

echo "=== preview.log ==="
adb shell 'cat /storage/emulated/0/Documents/FIFA16Preview/preview.log 2>/dev/null | head -100' > preview.txt || true
cat preview.txt || true

echo "=== server keys in logcat ==="
grep -i -E 'over riding server list|SERVERS|Blaze|Redirector|192\.168\.1\.50|8080|NO_VICTORY|CONNECTION_TIMEOUT|FORCE-NON-SECURE|https?://|Host:|dns|tcp' logcat.txt | head -60 > serverhits.txt || true
cat serverhits.txt || true

echo "=== hits ==="
grep -i -E 'IniLoad|user\.ini|log_fifa|startupconsole|directip' logcat.txt logcat_dump.txt > hits.txt || true
cat hits.txt || true

echo "=== engine tail ==="
grep -i -E 'wrap_printf|wrap_puts|FIFA14|Mounting|Fatal signal|signal 8' logcat.txt > engine.txt || true
tail -50 engine.txt || true

echo "=== SUMMARY ==="
echo "SDK=$(cat sdk.txt 2>/dev/null)"
echo "ABILIST=$(cat abilist.txt | head -1)"
echo "INSTALL=$(grep -o 'Success' install.txt | head -1)"
echo "PID=$(cat pid.txt 2>/dev/null)"
echo "ALIVE=$(cat alive.txt 2>/dev/null)"
echo "INI=$(grep -o 'user.ini nKeys\[[0-9]*\]' hits.txt | head -1)"
echo "LOGFIFA=$(cat logfifa_find.txt 2>/dev/null | head -3 | tr '\n' ' ')"
echo "LOGS_DIR=$(cat logsdir.txt 2>/dev/null | tr '\n' ' ' | head -c 400)"
echo "LAST_ENGINE=$(tail -1 engine.txt 2>/dev/null)"
echo "SERVERHITS=$(wc -l < serverhits.txt 2>/dev/null)"
if ! grep -q '[0-9]' pid.txt 2>/dev/null; then fail "app did not start (no pid)"; fi
if [ ! -s alive.txt ]; then echo "NOTE: app was not alive at the end"; fi
echo "SCREENSHOTS=$(ls s*.png 2>/dev/null | tr '\n' ' ')"
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit "$FAIL"
