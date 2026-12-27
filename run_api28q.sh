#!/bin/bash
# api28q: second-controller attempt 1.
# PlayOrSim.lua (the play/sim screen, loaded right before a match is created) now also
# calls GameStateService.SetControllerSide(1, 1) after SetUserSideAsHome(), so controller
# slot 1 should be bound to the away side before the match starts.
set -u

FAIL=0
fail() { echo "FAIL: $*"; FAIL=1; }
OBB=/sdcard/Android/obb/com.ea.gp.fifaworld/main.13.com.ea.gp.fifaworld.obb
TARGET='data\ux\flows\mainflow\gamemodes\pregame\playorsim\PlayOrSim.lua'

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

echo "=== shipped obb on device ==="
adb shell "md5sum $OBB; stat -c%s $OBB" | tr -d '\r' | tee obb_device_orig.txt
adb pull "$OBB" pulled.obb || fail "pull failed"
md5sum pulled.obb | tee obb_pulled_md5.txt

echo "=== patched payload ==="
base64 -d PlayOrSim_p2.luac.b64 > PlayOrSim_p2.luac || fail "base64 decode failed"
md5sum PlayOrSim_p2.luac | tee p2_new_md5.txt
stat -c%s PlayOrSim_p2.luac | tee p2_new_size.txt
python3 big4.py cat pulled.obb "$TARGET" > PlayOrSim_orig.luac || fail "extract original failed"
md5sum PlayOrSim_orig.luac | tee p2_orig_md5.txt
stat -c%s PlayOrSim_orig.luac | tee p2_orig_size.txt

echo "=== rebuild with the patched file ==="
python3 big4.py rebuild pulled.obb rebuiltE.obb --preserve-slack --replace "$TARGET=PlayOrSim_p2.luac" | tee rebuildE.txt || fail "rebuild failed"
python3 big4.py verify rebuiltE.obb | tee verifyE.txt || fail "verify failed"
python3 big4.py cat rebuiltE.obb "$TARGET" > PlayOrSim_check.luac || fail "extract from rebuilt failed"
md5sum PlayOrSim_check.luac | tee p2_check_md5.txt
cmp -s PlayOrSim_check.luac PlayOrSim_p2.luac && echo "REPLACEMENT_OK=YES" | tee replacement_ok.txt || { echo "REPLACEMENT_OK=NO" | tee replacement_ok.txt; fail "replacement not in rebuilt archive"; }
ls -l pulled.obb rebuiltE.obb | tee sizes.txt

echo "=== swap in the rebuilt archive ==="
adb shell am force-stop com.ea.gp.fifaworld || true
adb shell rm -f "$OBB" || true
adb push rebuiltE.obb "$OBB" || fail "push failed"
adb shell "md5sum $OBB; stat -c%s $OBB" | tr -d '\r' | tee obb_device_new.txt

echo "=== install (fresh) ==="
adb uninstall com.ea.gp.fifaworld || true
adb install -r app.apk 2>&1 | tee install.txt
if grep -q 'Success' install.txt; then echo "INSTALL=SUCCESS"; else echo "INSTALL=FAILED"; fail "install failed"; fi
adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true

W=640; H=320
shot=0
shot_take() { shot=$((shot+1)); adb exec-out screencap -p > "q${shot}.png" || true; echo "q${shot} ($1)"; }

echo "=== boot ==="
adb logcat -c || true
timeout 600 adb logcat -v time 2>&1 | grep -v 'eglCodecCommon' > logcat_live.txt &
LOGPID=$!
adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 45
adb exec-out screencap > probe.raw || true
WW=$(python3 -c "import struct;d=open('probe.raw','rb').read(16);print(struct.unpack('<I',d[0:4])[0])" 2>/dev/null || echo 0)
HH=$(python3 -c "import struct;d=open('probe.raw','rb').read(16);print(struct.unpack('<I',d[4:8])[0])" 2>/dev/null || echo 0)
if [ "${WW:-0}" -ge 100 ] && [ "${HH:-0}" -ge 100 ]; then W=$WW; H=$HH; fi
echo "screen=${W}x${H}" | tee screen.txt
shot_take "pre"
adb shell input tap $(( W * 50 / 100 )) $(( H * 71 / 100 )) || true
sleep 14
shot_take "start"
adb shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
sleep 12
adb shell input swipe $(( W * 72 / 100 )) $(( H * 55 / 100 )) $(( W * 72 / 100 )) $(( H * 35 / 100 )) 400 || true
sleep 2
adb shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
sleep 14
shot_take "taps"
adb shell input tap $(( W * 50 / 100 )) $(( H * 50 / 100 )) || true
sleep 12
shot_take "menu"
adb shell input tap $(( W * 50 / 100 )) $(( H * 33 / 100 )) || true
sleep 12
shot_take "mode"
adb shell input tap $(( W * 50 / 100 )) $(( H * 50 / 100 )) || true
sleep 14
shot_take "team"
adb shell input tap $(( W * 50 / 100 )) $(( H * 90 / 100 )) || true
sleep 16
shot_take "play"
echo "pid: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')" | tee pid.txt

kill $LOGPID 2>/dev/null || true
adb logcat -d -v time > logcat_dump.txt || true

echo "=== markers ==="
grep -o 'user.ini nKeys\[[0-9]*\]' logcat_dump.txt | head -1 | tee ini.txt || true
echo "STARTHALF=$(grep -c 'StartHalf' logcat_dump.txt)" | tee starthalf.txt
echo "P2LINES=$(grep -c '\[P2\]' logcat_dump.txt)" | tee p2lines.txt
grep -a '\[P2\]' logcat_dump.txt | head -5 | tee p2_out.txt || true
echo "PADSLOT=$(grep -c 'PadSlot' logcat_dump.txt)" | tee padslot.txt
grep -a -i 'PadSlot\|controller id\|add controller' logcat_dump.txt | head -10 | tee padslot_lines.txt || true
echo "=== lua errors ==="
grep -a -i -E 'Lua error|bad header|unexpected symbol|attempt to index|attempt to call' logcat_dump.txt | head -10 | tee lua_errors.txt || true
echo "=== crash scan ==="
grep -a -i -E 'FATAL|beginning of crash|has died|Force finishing|AndroidRuntime|signal 11|SIGSEGV' logcat_dump.txt | head -10 | tee crash.txt || true

echo "=== SUMMARY ==="
echo "OBB_ORIG=$(awk '{print $1}' obb_device_orig.txt)"
echo "OBB_NEW=$(awk '{print $1}' obb_device_new.txt)"
echo "P2_ORIG_MD5=$(awk '{print $1}' p2_orig_md5.txt) size=$(cat p2_orig_size.txt)"
echo "P2_NEW_MD5=$(awk '{print $1}' p2_new_md5.txt) size=$(cat p2_new_size.txt)"
echo "REPLACEMENT_OK=$(cat replacement_ok.txt)"
echo "VERIFY=$(grep -o 'ok=[A-Za-z]*' verifyE.txt)"
echo "STARTHALF=$(cat starthalf.txt) P2LINES=$(cat p2lines.txt) PADSLOT=$(cat padslot.txt)"
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit "$FAIL"
