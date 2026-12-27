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
echo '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' > SC_v3.b64
base64 -d SC_v3.b64 | gunzip > SC_v3.luac || fail "decode payload"
md5sum SC_v3.luac | tee payload_md5.txt
stat -c%s SC_v3.luac | tee -a sizes.txt
head -c 4 SC_v3.luac | xxd | tee patch.txt
python3 big4.py rebuild pulled.obb rebuiltS.obb --preserve-slack --replace "$SC=SC_v3.luac" | tee rebuildG.txt || fail "rebuild"
python3 big4.py verify rebuiltS.obb | tee verifyG.txt || fail "verify"
python3 big4.py cat rebuiltS.obb "$SC" > chk.luac || fail "check"
md5sum chk.luac | tee check_md5.txt
if cmp -s chk.luac SC_v3.luac; then echo "REPLACEMENT_OK=YES" | tee replacement_ok.txt; else echo "REPLACEMENT_OK=NO" | tee replacement_ok.txt; fail "mismatch"; fi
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
