#!/bin/bash
# In-match probe: SetControllerSide(1,1) at ScoreClock:new, then an immediate infinite loop
# (proof the file ran). user.ini is api28i's proven play-now config (starts a match by itself).
set -u
FAIL=0; fail(){ echo "FAIL: $*"; FAIL=1; }
OBB=/sdcard/Android/obb/com.ea.gp.fifaworld/main.13.com.ea.gp.fifaworld.obb
SC='data\ux\flows\ingameflow\huds\scoreclock\ScoreClock.lua'
adb shell getprop ro.product.cpu.abilist | tr -d '\r' | tee abilist.txt
adb shell getprop ro.build.version.sdk | tr -d '\r' | tee sdk.txt
if ! grep -q armeabi-v7a abilist.txt; then echo "SKIP: no armeabi-v7a"; exit 0; fi
adb root || true
adb wait-for-device
adb shell setenforce 0 || true
adb logcat -G 16M || true
adb logcat -c || true
mkdir -p obb_only
tar -xf pack.tar -C obb_only obb || fail "untar obb"
adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || fail "push obb"
rm -rf obb_only
mkdir -p data_only
tar -xf pack.tar -C data_only data || true
adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
rm -rf data_only
cat > user_playnow.ini <<'INI'
SKIP_FE=1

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

[SKIP_FE_PLAYNOW]
ENABLED=1
SKIP_NIS=1
SKIP_MAINMENU=1
HOME_TEAM=241
AWAY_TEAM=243
USER_SIDE=0
INI
for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini; do
  adb shell mkdir -p "$(dirname "$p")" || true
  adb push user_playnow.ini "$p" || true
done
for f in platform.ini product.ini; do adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true; done
adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true
adb shell "md5sum $OBB; stat -c%s $OBB" | tr -d '\r' | tee obb_device_orig.txt
adb pull "$OBB" pulled.obb || fail "pull obb"
md5sum pulled.obb | tee obb_pulled_md5.txt
python3 big4.py cat pulled.obb "$SC" > SC_orig.luac || fail "extract"
md5sum SC_orig.luac | tee orig_md5.txt
stat -c%s SC_orig.luac | tee sizes.txt
echo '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' > SC_v5.b64
base64 -d SC_v5.b64 | gunzip > SC_v5.luac || fail "decode payload"
md5sum SC_v5.luac | tee payload_md5.txt
stat -c%s SC_v5.luac | tee -a sizes.txt
head -c 4 SC_v5.luac | xxd | tee patch.txt
python3 big4.py rebuild pulled.obb rebuiltS.obb --preserve-slack --replace "$SC=SC_v5.luac" | tee rebuildG.txt || fail "rebuild"
python3 big4.py verify rebuiltS.obb | tee verifyG.txt || fail "verify"
python3 big4.py cat rebuiltS.obb "$SC" > chk.luac || fail "check"
md5sum chk.luac | tee check_md5.txt
if cmp -s chk.luac SC_v5.luac; then echo "REPLACEMENT_OK=YES" | tee replacement_ok.txt; else echo "REPLACEMENT_OK=NO" | tee replacement_ok.txt; fail "mismatch"; fi
adb shell am force-stop com.ea.gp.fifaworld || true
adb shell rm -f "$OBB" || true
adb push rebuiltS.obb "$OBB" || fail "push rebuilt"
adb shell "md5sum $OBB; stat -c%s $OBB" | tr -d '\r' | tee obb_device_new.txt
adb uninstall com.ea.gp.fifaworld || true
adb install -r app.apk 2>&1 | tee install.txt
if grep -q Success install.txt; then echo INSTALL=SUCCESS; else fail "install"; fi
adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
shot(){ adb exec-out screencap -p > "t$1.png" || true; }
adb logcat -c || true
timeout 480 adb logcat -v time 2>&1 | grep -v eglCodecCommon > logcat_live.txt &
LOGPID=$!
adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 30; shot 1
sleep 25; shot 2
sleep 25; shot 3
sleep 20; shot 4
echo "pid: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')" | tee pid.txt
kill $LOGPID 2>/dev/null || true
adb logcat -d -v time > logcat_dump.txt || true
cp t2.png s1.png 2>/dev/null || true
cp t4.png s2.png 2>/dev/null || true
cp t5.png s3.png 2>/dev/null || true
cp t6.png s4.png 2>/dev/null || true
grep -o 'user.ini nKeys\[[0-9]*\]' logcat_dump.txt | head -1 | tee ini.txt || true
echo "STARTHALF=$(grep -c StartHalf logcat_dump.txt)" | tee starthalf.txt
echo "LUALINES=$(grep -c -i lua logcat_dump.txt)" | tee p2lines.txt
echo "ANR=$(grep -c -i 'ANR in com.ea.gp.fifaworld' logcat_dump.txt)" | tee p2log_lines.txt
echo "0" > p2log_sethits.txt
: > p2log_all.txt
grep -a -i -E 'Lua error|bad header|unexpected symbol' logcat_dump.txt | head -10 | tee lua_errors.txt || true
grep -a -i -E 'FATAL|beginning of crash|has died|Force finishing|ANR in|signal 11|SIGSEGV' logcat_dump.txt | head -10 | tee crash.txt || true
echo "=== SUMMARY ==="
echo "OBB_ORIG=$(awk '{print $1}' obb_device_orig.txt)"
echo "OBB_NEW=$(awk '{print $1}' obb_device_new.txt)"
echo "PAYLOAD=$(cat payload_md5.txt)"
echo "REPLACEMENT_OK=$(cat replacement_ok.txt)"
echo "VERIFY=$(grep -o 'ok=[A-Za-z]*' verifyG.txt)"
echo "STARTHALF=$(cat starthalf.txt) LUALINES=$(cat p2lines.txt) ANR=$(cat p2log_lines.txt)"
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
echo "=== shots in log ==="
for i in 1 2 3 4; do
  [ -f "t$i.png" ] || continue
  echo "B64T$i"
  base64 -w0 "t$i.png"
  echo
  echo "E64T$i"
done
exit "$FAIL"
