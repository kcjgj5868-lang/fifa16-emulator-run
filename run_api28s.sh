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
echo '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' > SC_probe.b64
base64 -d SC_probe.b64 | gunzip > SC_probe.luac || fail "decode payload"
md5sum SC_probe.luac | tee payload_md5.txt
stat -c%s SC_probe.luac | tee -a sizes.txt
head -c 4 SC_probe.luac | xxd | tee patch.txt
python3 big4.py rebuild pulled.obb rebuiltS.obb --preserve-slack --replace "$SC=SC_probe.luac" | tee rebuildG.txt || fail "rebuild"
python3 big4.py verify rebuiltS.obb | tee verifyG.txt || fail "verify"
python3 big4.py cat rebuiltS.obb "$SC" > chk.luac || fail "check"
md5sum chk.luac | tee check_md5.txt
if cmp -s chk.luac SC_probe.luac; then echo "REPLACEMENT_OK=YES" | tee replacement_ok.txt; else echo "REPLACEMENT_OK=NO" | tee replacement_ok.txt; fail "mismatch"; fi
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
