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
echo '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' > SC_v4.b64
base64 -d SC_v4.b64 | gunzip > SC_v4.luac || fail "decode payload"
md5sum SC_v4.luac | tee payload_md5.txt
stat -c%s SC_v4.luac | tee -a sizes.txt
head -c 4 SC_v4.luac | xxd | tee patch.txt
python3 big4.py rebuild pulled.obb rebuiltS.obb --preserve-slack --replace "$SC=SC_v4.luac" | tee rebuildG.txt || fail "rebuild"
python3 big4.py verify rebuiltS.obb | tee verifyG.txt || fail "verify"
python3 big4.py cat rebuiltS.obb "$SC" > chk.luac || fail "check"
md5sum chk.luac | tee check_md5.txt
if cmp -s chk.luac SC_v4.luac; then echo "REPLACEMENT_OK=YES" | tee replacement_ok.txt; else echo "REPLACEMENT_OK=NO" | tee replacement_ok.txt; fail "mismatch"; fi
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
