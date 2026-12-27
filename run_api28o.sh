#!/bin/bash
# api28o: prove the BIG4 tool opens AND rebuilds the FIFA 16 OBB.
#  - rebuild the shipped main.13 OBB with no content change (A: byte identical)
#  - rebuild again with a different internal layout (B: 512-byte alignment, reversed block order)
#  - install the game and boot it three times: original OBB (control), B, then A
set -u

FAIL=0
fail() { echo "FAIL: $*"; FAIL=1; }
OBB=/sdcard/Android/obb/com.ea.gp.fifaworld/main.13.com.ea.gp.fifaworld.obb

echo "=== abilist ==="
adb shell getprop ro.product.cpu.abilist | tr -d '\r' | tee abilist.txt
adb shell getprop ro.build.version.sdk | tr -d '\r' | tee sdk.txt || true
if ! grep -q 'armeabi-v7a' abilist.txt; then echo "=== SKIP: armeabi-v7a missing ==="; exit 0; fi

echo "=== root ==="
adb root || true
adb wait-for-device
adb shell setenforce 0 || true
adb logcat -G 16M || true
adb logcat -c || true

echo "=== push obb ==="
adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
mkdir -p obb_only
tar -xf pack.tar -C obb_only obb || true
adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
rm -rf obb_only

echo "=== push data ==="
mkdir -p data_only
tar -xf pack.tar -C data_only data || true
adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
rm -rf data_only

echo "=== ini ==="
cat > user_o.ini <<'INI'
[ONLINE]
SERVERS=10.0.2.2
SERVERPORT=25200
FORCE-NON-SECURE=1
NO_VICTORY_SERVER_NEEDED=1
CONNECTION_TIMEOUT=5

[LOGGING]
FILENAME=fifa
FLUSH_FILE=1
FILEONLY_CHANNELS=""
ENABLED_CHANNELS="Default|VictoryClient|OnlineFlow|FeFlow|FUT|Audio|Online|Gameplay|DirtySock|EAStore|FE|File|LUA"
INI
for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini ; do
  adb shell mkdir -p "$(dirname "$p")" || true
  adb push user_o.ini "$p" || true
done
for f in platform.ini product.ini ; do adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true

echo "=== device space ==="
adb shell df /sdcard | tr -d '\r' | tee space.txt || true

echo "=== shipped obb on device ==="
adb shell "md5sum $OBB; stat -c%s $OBB" | tr -d '\r' | tee obb_device_orig.txt
adb pull "$OBB" pulled.obb || fail "pull failed"
md5sum pulled.obb | tee obb_pulled_md5.txt

echo "=== rebuild A (no content change, identical layout) ==="
python3 big4.py rebuild pulled.obb rebuiltA.obb --preserve-slack | tee rebuildA.txt || fail "rebuildA failed"
md5sum rebuiltA.obb | tee rebuildA_md5.txt
python3 big4.py compare pulled.obb rebuiltA.obb | tee compareA.txt || fail "compareA failed"

echo "=== rebuild B (512-byte alignment, reversed block order) ==="
python3 big4.py rebuild pulled.obb rebuiltB.obb --align 512 --reverse | tee rebuildB.txt || fail "rebuildB failed"
python3 big4.py verify rebuiltB.obb | tee verifyB.txt || fail "verifyB failed"
python3 big4.py compare pulled.obb rebuiltB.obb | tee compareB.txt || fail "compareB failed"
md5sum rebuiltB.obb | tee rebuildB_md5.txt

echo "=== listing evidence ==="
python3 big4.py list pulled.obb > listing.txt || fail "list failed"
wc -l listing.txt | tee listing_count.txt
grep -c 'data\\ux\\flows' listing.txt | tee count_uxflows.txt
grep -c '\.lua$' listing.txt | tee count_lua.txt
grep 'data\\ux\\flows' listing.txt | grep -c '\.lua$' | tee count_uxflows_lua.txt
head -3 listing.txt | tee listing_head.txt

echo "=== install (fresh) ==="
adb uninstall com.ea.gp.fifaworld || true
adb install -r app.apk 2>&1 | tee install.txt
if grep -q 'Success' install.txt; then echo "INSTALL=SUCCESS"; else echo "INSTALL=FAILED"; fail "install failed"; fi
adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true

W=640; H=320
shot=0
shot_take() { shot=$((shot+1)); adb exec-out screencap -p > "o${shot}.png" || true; echo "o${shot} ($1)"; }

swap_obb() { # $1 = local file, $2 = tag
  adb shell am force-stop com.ea.gp.fifaworld || true
  sleep 2
  adb shell rm -f "$OBB" || true
  adb push "$1" "$OBB" || fail "push $1 failed"
  adb shell "md5sum $OBB; stat -c%s $OBB" | tr -d '\r' | tee "obb_device_$2.txt"
}

boot_phase() { # $1 = tag
  echo "=== PHASE $1 ==="
  adb logcat -c || true
  adb shell am start -n com.ea.gp.fifaworld/.fifa || true
  sleep 45
  shot_take "$1-pre"
  adb shell input tap $(( W * 50 / 100 )) $(( H * 71 / 100 )) || true
  sleep 9
  adb shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
  sleep 7
  adb shell input swipe $(( W * 72 / 100 )) $(( H * 55 / 100 )) $(( W * 72 / 100 )) $(( H * 35 / 100 )) 400 || true
  sleep 2
  adb shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
  sleep 11
  shot_take "$1-taps"
  adb shell input tap $(( W * 50 / 100 )) $(( H * 50 / 100 )) || true
  sleep 7
  adb shell input tap $(( W * 50 / 100 )) $(( H * 90 / 100 )) || true
  sleep 9
  shot_take "$1-final"
  adb logcat -d -v time > "logcat_$1.txt" || true
  echo "pid=$1: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')"
  grep -c 'StartHalf' "logcat_$1.txt" | tee "starthalf_$1.txt" || true
  grep -o 'user.ini nKeys\[[0-9]*\]' "logcat_$1.txt" | head -1 | tee "ini_$1.txt" || true
}

# control: shipped archive, first launch (age gate present)
echo "=== PHASE ORIG (control, shipped OBB) ==="
adb logcat -c || true
adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 45
adb exec-out screencap > probe.raw || true
WW=$(python3 -c "import struct;d=open('probe.raw','rb').read(16);print(struct.unpack('<I',d[0:4])[0])" 2>/dev/null || echo 0)
HH=$(python3 -c "import struct;d=open('probe.raw','rb').read(16);print(struct.unpack('<I',d[4:8])[0])" 2>/dev/null || echo 0)
if [ "${WW:-0}" -ge 100 ] && [ "${HH:-0}" -ge 100 ]; then W=$WW; H=$HH; fi
echo "screen=${W}x${H}" | tee screen.txt
shot_take "orig-pre"
adb shell input tap $(( W * 50 / 100 )) $(( H * 71 / 100 )) || true
sleep 14
shot_take "orig-start"
adb shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
sleep 12
adb shell input swipe $(( W * 72 / 100 )) $(( H * 55 / 100 )) $(( W * 72 / 100 )) $(( H * 35 / 100 )) 400 || true
sleep 2
adb shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
sleep 14
shot_take "orig-taps"
adb shell input tap $(( W * 50 / 100 )) $(( H * 50 / 100 )) || true
sleep 12
adb shell input tap $(( W * 50 / 100 )) $(( H * 90 / 100 )) || true
sleep 14
shot_take "orig-final"
adb logcat -d -v time > logcat_orig.txt || true
echo "pid: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')"
grep -c 'StartHalf' logcat_orig.txt | tee starthalf_orig.txt || true
grep -o 'user.ini nKeys\[[0-9]*\]' logcat_orig.txt | head -1 | tee ini_orig.txt || true

# phase B: relaid rebuild
swap_obb rebuiltB.obb B
boot_phase B

# phase A: identical rebuild
swap_obb rebuiltA.obb A
boot_phase A

echo "=== crash / error scan ==="
for t in orig B A; do
  echo "--- $t ---"
  grep -i -E 'FATAL|beginning of crash|has died|Force finishing|ANR |AndroidRuntime|signal 11|SIGSEGV|Lua error' "logcat_$t.txt" | head -10
done | tee crash.txt

echo "=== SUMMARY ==="
echo "REBUILD_A_MD5=$(cat rebuildA_md5.txt | awk '{print $1}')"
echo "ORIG_MD5=$(cat obb_pulled_md5.txt | awk '{print $1}')"
echo "REBUILD_B_MD5=$(cat rebuildB_md5.txt | awk '{print $1}')"
echo "COMPARE_A=$(grep -o 'RESULT=[A-Z]*' compareA.txt)"
echo "COMPARE_B=$(grep -o 'RESULT=[A-Z]*' compareB.txt)"
echo "VERIFY_B=$(grep -o 'ok=[A-Za-z]*' verifyB.txt)"
echo "DEVICE_ORIG=$(cat obb_device_orig.txt | tr '\n' ' ')"
echo "DEVICE_B=$(cat obb_device_B.txt | tr '\n' ' ')"
echo "DEVICE_A=$(cat obb_device_A.txt | tr '\n' ' ')"
echo "STARTORIG=$(cat starthalf_orig.txt) STARTB=$(cat starthalf_B.txt) STARTA=$(cat starthalf_A.txt)"
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit "$FAIL"
