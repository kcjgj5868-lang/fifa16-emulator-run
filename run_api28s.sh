#!/bin/bash
# api28s: second-controller attempt 3.
# PlayOrSim.lua and ScoreClock.lua both carry a probe that writes evidence to /sdcard/p2log.txt:
# GetControllerSide(0/1) before and after SetControllerSide(1,1).
# user.ini enables [SKIP_FE_PLAYNOW] so a match starts on its own (proven to fire ~11s after launch).
set -u

FAIL=0
fail() { echo "FAIL: $*"; FAIL=1; }
OBB=/sdcard/Android/obb/com.ea.gp.fifaworld/main.13.com.ea.gp.fifaworld.obb
BOOTFLOW='data\ux\flows\bootflow\BootFlow.lua'
PLAYORSIM='data\ux\flows\mainflow\gamemodes\pregame\playorsim\PlayOrSim.lua'
SCORECLOCK='data\ux\flows\ingameflow\huds\scoreclock\ScoreClock.lua'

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

echo "=== ini with SKIP_FE_PLAYNOW ==="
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
ENABLED_CHANNELS="Default|VictoryClient|OnlineFlow|FeFlow|FUT|Audio|Online|Gameplay|DirtySock|EAStore|FE|File"

[SKIP_FE_PLAYNOW]
ENABLED=1
SKIP_NIS=1
SKIP_MAINMENU=1
HOME_TEAM=241
AWAY_TEAM=243
USER_SIDE=0
INI
for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini ; do
  adb shell mkdir -p "$(dirname "$p")" || true
  adb push user_playnow.ini "$p" || true
done
for f in platform.ini product.ini ; do adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true
adb shell rm -f /sdcard/p2log.txt /data/local/tmp/p2log.txt /sdcard/Android/data/com.ea.gp.fifaworld/files/p2log.txt || true

echo "=== shipped obb on device ==="
adb shell "md5sum $OBB; stat -c%s $OBB" | tr -d '\r' | tee obb_device_orig.txt
adb pull "$OBB" pulled.obb || fail "pull failed"
md5sum pulled.obb | tee obb_pulled_md5.txt

echo "=== payloads ==="
base64 -d BootFlow_p4.luac.b64 > BootFlow_p4.luac || fail "decode BootFlow failed"
base64 -d PlayOrSim_p4.luac.b64 > PlayOrSim_p4.luac || fail "decode PlayOrSim failed"
base64 -d ScoreClock_p4.luac.b64 > ScoreClock_p4.luac || fail "decode ScoreClock failed"
md5sum BootFlow_p4.luac PlayOrSim_p4.luac ScoreClock_p4.luac | tee payload_md5.txt
python3 big4.py cat pulled.obb "$PLAYORSIM" > PlayOrSim_orig.luac || fail "extract PlayOrSim failed"
python3 big4.py cat pulled.obb "$SCORECLOCK" > ScoreClock_orig.luac || fail "extract ScoreClock failed"
python3 big4.py cat pulled.obb "$BOOTFLOW" > BootFlow_orig.luac || fail "extract BootFlow failed"
md5sum BootFlow_orig.luac PlayOrSim_orig.luac ScoreClock_orig.luac | tee orig_md5.txt
stat -c%s BootFlow_orig.luac PlayOrSim_orig.luac ScoreClock_orig.luac BootFlow_p4.luac PlayOrSim_p4.luac ScoreClock_p4.luac | tee sizes.txt

echo "=== rebuild with both patched files ==="
python3 big4.py rebuild pulled.obb rebuiltG.obb --preserve-slack --replace "$BOOTFLOW=BootFlow_p4.luac" --replace "$PLAYORSIM=PlayOrSim_p4.luac" --replace "$SCORECLOCK=ScoreClock_p4.luac" | tee rebuildG.txt || fail "rebuild failed"
python3 big4.py verify rebuiltG.obb | tee verifyG.txt || fail "verify failed"
python3 big4.py cat rebuiltG.obb "$PLAYORSIM" > chk_ps.luac || fail "check PlayOrSim failed"
python3 big4.py cat rebuiltG.obb "$SCORECLOCK" > chk_sc.luac || fail "check ScoreClock failed"
python3 big4.py cat rebuiltG.obb "$BOOTFLOW" > chk_bf.luac || fail "check BootFlow failed"
md5sum chk_bf.luac chk_ps.luac chk_sc.luac | tee check_md5.txt
cmp -s chk_bf.luac BootFlow_p4.luac && cmp -s chk_ps.luac PlayOrSim_p4.luac && cmp -s chk_sc.luac ScoreClock_p4.luac && echo "REPLACEMENT_OK=YES" | tee replacement_ok.txt || { echo "REPLACEMENT_OK=NO" | tee replacement_ok.txt; fail "replacement mismatch"; }

echo "=== swap in the rebuilt archive ==="
adb shell am force-stop com.ea.gp.fifaworld || true
adb shell rm -f "$OBB" || true
adb push rebuiltG.obb "$OBB" || fail "push failed"
adb shell "md5sum $OBB; stat -c%s $OBB" | tr -d '\r' | tee obb_device_new.txt

echo "=== install (fresh) ==="
adb uninstall com.ea.gp.fifaworld || true
adb install -r app.apk 2>&1 | tee install.txt
if grep -q 'Success' install.txt; then echo "INSTALL=SUCCESS"; else echo "INSTALL=FAILED"; fail "install failed"; fi
adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true

W=640; H=320
shot=0
shot_take() { shot=$((shot+1)); adb exec-out screencap -p > "s${shot}.png" || true; echo "s${shot} ($1)"; }

echo "=== boot (auto match) ==="
adb logcat -c || true
timeout 420 adb logcat -v time 2>&1 | grep -v 'eglCodecCommon' > logcat_live.txt &
LOGPID=$!
adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 40
adb exec-out screencap > probe.raw || true
WW=$(python3 -c "import struct;d=open('probe.raw','rb').read(16);print(struct.unpack('<I',d[0:4])[0])" 2>/dev/null || echo 0)
HH=$(python3 -c "import struct;d=open('probe.raw','rb').read(16);print(struct.unpack('<I',d[4:8])[0])" 2>/dev/null || echo 0)
if [ "${WW:-0}" -ge 100 ] && [ "${HH:-0}" -ge 100 ]; then W=$WW; H=$HH; fi
echo "screen=${W}x${H}" | tee screen.txt
shot_take "t40"
echo "--- p2log so far ---"
adb shell "cat /sdcard/p2log.txt 2>/dev/null | tail -20" | tr -d '\r' | tee p2log_40.txt || true
sleep 30
shot_take "t70"
adb shell "cat /sdcard/p2log.txt 2>/dev/null | tail -30" | tr -d '\r' | tee p2log_70.txt || true
sleep 30
shot_take "t100"
adb shell input tap $(( W * 50 / 100 )) $(( H * 50 / 100 )) || true
sleep 15
shot_take "t115"
adb shell "cat /sdcard/p2log.txt 2>/dev/null | tail -40" | tr -d '\r' | tee p2log_115.txt || true
echo "pid: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')" | tee pid.txt

kill $LOGPID 2>/dev/null || true
adb logcat -d -v time > logcat_dump.txt || true

echo "=== collect evidence file ==="
for p in /sdcard/p2log.txt /sdcard/Android/data/com.ea.gp.fifaworld/files/p2log.txt /data/local/tmp/p2log.txt /data/data/com.ea.gp.fifaworld/files/p2log.txt /data/user/0/com.ea.gp.fifaworld/files/p2log.txt ; do
  echo "--- $p ---"
  adb shell "ls -l $p 2>&1; cat $p 2>&1 | head -60" | tr -d '\r'
done | tee p2log_all.txt
: > p2log_final.txt
for p in /sdcard/p2log.txt /sdcard/Android/data/com.ea.gp.fifaworld/files/p2log.txt /data/local/tmp/p2log.txt /data/data/com.ea.gp.fifaworld/files/p2log.txt /data/user/0/com.ea.gp.fifaworld/files/p2log.txt ; do
  adb shell "cat $p 2>/dev/null" | tr -d '\r' >> p2log_final.txt || true
done
echo "P2LOG_LINES=$(wc -l < p2log_final.txt)" | tee p2log_lines.txt
echo "P2LOG_HAS_SET=$(grep -c 'SetControllerSide' p2log_final.txt || true)" | tee p2log_sethits.txt

echo "=== markers ==="
grep -o 'user.ini nKeys\[[0-9]*\]' logcat_dump.txt | head -1 | tee ini.txt || true
echo "STARTHALF=$(grep -c 'StartHalf' logcat_dump.txt)" | tee starthalf.txt
echo "P2LINES=$(grep -c '\[P2\]\|SetControllerSide' logcat_dump.txt)" | tee p2lines.txt
echo "=== lua errors ==="
grep -a -i -E 'Lua error|bad header|unexpected symbol|attempt to (index|call)' logcat_dump.txt | head -10 | tee lua_errors.txt || true
echo "=== crash scan ==="
grep -a -i -E 'FATAL|beginning of crash|has died|Force finishing|AndroidRuntime|signal 11|SIGSEGV' logcat_dump.txt | head -10 | tee crash.txt || true

echo "=== SUMMARY ==="
echo "OBB_ORIG=$(awk '{print $1}' obb_device_orig.txt)"
echo "OBB_NEW=$(awk '{print $1}' obb_device_new.txt)"
echo "PAYLOADS=$(tr '\n' ' ' < payload_md5.txt)"
echo "ORIGS=$(tr '\n' ' ' < orig_md5.txt)"
echo "REPLACEMENT_OK=$(cat replacement_ok.txt)"
echo "VERIFY=$(grep -o 'ok=[A-Za-z]*' verifyG.txt)"
echo "P2LOG_LINES=$(cat p2log_lines.txt) P2LOG_SETLINES=$(cat p2log_sethits.txt)"
echo "STARTHALF=$(cat starthalf.txt)"
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit "$FAIL"
