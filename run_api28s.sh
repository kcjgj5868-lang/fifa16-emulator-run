#!/bin/bash
# In-match probe v2: SetControllerSide(1,1) at ScoreClock:new, and the home team name field
# is published as "P2=<side1> P1=<side0>" so the scoreboard itself shows the result.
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
echo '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' > SC_v2.b64
base64 -d SC_v2.b64 | gunzip > SC_v2.luac || fail "decode payload"
md5sum SC_v2.luac | tee payload_md5.txt
stat -c%s SC_v2.luac | tee -a sizes.txt
head -c 4 SC_v2.luac | xxd | tee patch.txt
python3 big4.py rebuild pulled.obb rebuiltS.obb --preserve-slack --replace "$SC=SC_v2.luac" | tee rebuildG.txt || fail "rebuild"
python3 big4.py verify rebuiltS.obb | tee verifyG.txt || fail "verify"
python3 big4.py cat rebuiltS.obb "$SC" > chk.luac || fail "check"
md5sum chk.luac | tee check_md5.txt
if cmp -s chk.luac SC_v2.luac; then echo "REPLACEMENT_OK=YES" | tee replacement_ok.txt; else echo "REPLACEMENT_OK=NO" | tee replacement_ok.txt; fail "mismatch"; fi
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
sleep 20; shot 1
sleep 15; shot 2
sleep 15; shot 3
sleep 15; shot 4
sleep 15; shot 5
sleep 20; shot 6
echo "pid: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')" | tee pid.txt
kill $LOGPID 2>/dev/null || true
adb logcat -d -v time > logcat_dump.txt || true
cp t2.png s1.png 2>/dev/null || true
cp t4.png s2.png 2>/dev/null || true
cp t5.png s3.png 2>/dev/null || true
cp t6.png s4.png 2>/dev/null || true
echo "=== shots in log ==="
for i in 1 2 3 4 5 6; do
  [ -f "t$i.png" ] || continue
  echo "B64T$i"
  base64 -w0 "t$i.png"
  echo
  echo "E64T$i"
done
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
exit "$FAIL"
