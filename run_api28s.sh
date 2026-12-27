#!/bin/bash
# Visible marker test v2: two Lua-driven visible changes inside the OBB.
#  Splash.lua   : constant 90 -> 0        (splash logo X moves to the left edge)
#  TOSPopup.lua : age loop start 1 -> 51  (age picker shows 51 52 53 instead of 1 2 3)
# Both are single 8-byte constant patches; no recompiled code.
set -u
FAIL=0; fail(){ echo "FAIL: $*"; FAIL=1; }
OBB=/sdcard/Android/obb/com.ea.gp.fifaworld/main.13.com.ea.gp.fifaworld.obb
SPLASH='data\ux\flows\bootflow\splash\Splash.lua'
TOS='data\ux\flows\bootflow\tos\TOSPopup.lua'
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
cat > user_t.ini <<'INI'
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
for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini; do
  adb shell mkdir -p "$(dirname "$p")" || true
  adb push user_t.ini "$p" || true
done
for f in platform.ini product.ini; do adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true; done
adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true
adb shell "md5sum $OBB; stat -c%s $OBB" | tr -d '\r' | tee obb_device_orig.txt
adb pull "$OBB" pulled.obb || fail "pull obb"
md5sum pulled.obb | tee obb_pulled_md5.txt
python3 big4.py cat pulled.obb "$SPLASH" > Splash_orig.luac || fail "extract splash"
python3 big4.py cat pulled.obb "$TOS" > TOS_orig.luac || fail "extract tos"
md5sum Splash_orig.luac TOS_orig.luac | tee orig_md5.txt
stat -c%s Splash_orig.luac TOS_orig.luac | tee sizes.txt
python3 - <<'PY' | tee patch.txt || fail "patch"
import struct, sys
ok = True
d = open('Splash_orig.luac','rb').read()
p = struct.pack('<d', 90.0)
n = d.count(p)
print("SPLASH_90_COUNT=%d" % n)
if n != 1:
    ok = False
else:
    open('Splash_p5.luac','wb').write(d.replace(p, struct.pack('<d', 0.0)))
    print("SPLASH_PATCHED=1")
d2 = open('TOS_orig.luac','rb').read()
p100 = struct.pack('<d', 100.0)
i = d2.find(p100)
print("TOS_100_OFFSET=%d" % i)
if i < 9 or d2[i-9:i-1] != struct.pack('<d', 1.0):
    print("TOS_ANCHOR_BAD")
    ok = False
else:
    out = d2[:i-9] + struct.pack('<d', 51.0) + d2[i-1:]
    open('TOS_p5.luac','wb').write(out)
    print("TOS_PATCHED_1_TO_51 size=%d" % len(out))
if not ok:
    sys.exit(1)
PY
md5sum Splash_p5.luac TOS_p5.luac | tee payload_md5.txt
python3 big4.py rebuild pulled.obb rebuiltT.obb --preserve-slack --replace "$SPLASH=Splash_p5.luac" --replace "$TOS=TOS_p5.luac" | tee rebuildG.txt || fail "rebuild"
python3 big4.py verify rebuiltT.obb | tee verifyG.txt || fail "verify"
python3 big4.py cat rebuiltT.obb "$SPLASH" > chk_sp.luac || fail "check splash"
python3 big4.py cat rebuiltT.obb "$TOS" > chk_tos.luac || fail "check tos"
md5sum chk_sp.luac chk_tos.luac | tee check_md5.txt
if cmp -s chk_sp.luac Splash_p5.luac && cmp -s chk_tos.luac TOS_p5.luac; then echo "REPLACEMENT_OK=YES" | tee replacement_ok.txt; else echo "REPLACEMENT_OK=NO" | tee replacement_ok.txt; fail "mismatch"; fi
adb shell am force-stop com.ea.gp.fifaworld || true
adb shell rm -f "$OBB" || true
adb push rebuiltT.obb "$OBB" || fail "push rebuilt"
adb shell "md5sum $OBB; stat -c%s $OBB" | tr -d '\r' | tee obb_device_new.txt
adb uninstall com.ea.gp.fifaworld || true
adb install -r app.apk 2>&1 | tee install.txt
if grep -q Success install.txt; then echo INSTALL=SUCCESS; else fail "install"; fi
adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
W=640; H=320
shot(){ adb exec-out screencap -p > "t$1.png" || true; }
adb logcat -c || true
timeout 480 adb logcat -v time 2>&1 | grep -v eglCodecCommon > logcat_live.txt &
LOGPID=$!
adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 30
adb exec-out screencap > probe.raw || true
W=$(python3 -c "import struct;d=open('probe.raw','rb').read(16);print(struct.unpack('<I',d[0:4])[0])" 2>/dev/null || echo 640)
H=$(python3 -c "import struct;d=open('probe.raw','rb').read(16);print(struct.unpack('<I',d[4:8])[0])" 2>/dev/null || echo 320)
if [ "${W:-0}" -lt 100 ]; then W=640; fi
if [ "${H:-0}" -lt 100 ]; then H=320; fi
echo "screen=${W}x${H}" | tee screen.txt
shot 1
adb shell input tap $(( W * 50 / 100 )) $(( H * 71 / 100 )) || true
sleep 2; shot 2
sleep 3; shot 3
adb shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
sleep 5; shot 4
adb shell input swipe $(( W * 72 / 100 )) $(( H * 55 / 100 )) $(( W * 72 / 100 )) $(( H * 35 / 100 )) 400 || true
sleep 2; shot 5
adb shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
sleep 8; shot 6
adb shell input tap $(( W * 50 / 100 )) $(( H * 50 / 100 )) || true
sleep 8; shot 7
adb shell input tap $(( W * 50 / 100 )) $(( H * 90 / 100 )) || true
sleep 8; shot 8
echo "pid: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')" | tee pid.txt
kill $LOGPID 2>/dev/null || true
adb logcat -d -v time > logcat_dump.txt || true
cp t2.png s1.png 2>/dev/null || true
cp t4.png s2.png 2>/dev/null || true
cp t7.png s3.png 2>/dev/null || true
cp t8.png s4.png 2>/dev/null || true
echo "=== shots in log ==="
for i in 1 2 3 4 5 6 7 8; do
  [ -f "t$i.png" ] || continue
  if command -v convert >/dev/null; then convert "t$i.png" -resize 480x -quality 35 "t$i.jpg"; else cp "t$i.png" "t$i.jpg"; fi
  echo "B64T$i"
  base64 -w0 "t$i.jpg"
  echo
  echo "E64T$i"
done
echo "=== engine log files ==="
adb shell "find /sdcard/Android/data/com.ea.gp.fifaworld /sdcard -maxdepth 3 -name '*.log' 2>/dev/null | head -20" | tr -d '\r' | tee log_files.txt
: > p2log_all.txt
while read -r p; do
  [ -n "$p" ] || continue
  echo "--- $p ---" >> p2log_all.txt
  adb shell "tail -300 '$p' 2>/dev/null" | tr -d '\r' >> p2log_all.txt
done < log_files.txt
echo "ENGINE_LOG_LINES=$(wc -l < p2log_all.txt)" | tee p2log_lines.txt
grep -c -E 'Splash|TOSPopup|MainHub|ScoreClock' p2log_all.txt > p2log_sethits.txt 2>/dev/null || echo 0 > p2log_sethits.txt
cp p2log_all.txt p2log_final.txt
grep -o 'user.ini nKeys\[[0-9]*\]' logcat_dump.txt | head -1 | tee ini.txt || true
echo "STARTHALF=$(grep -c StartHalf logcat_dump.txt)" | tee starthalf.txt
echo "LUALINES=$(grep -c -i lua logcat_dump.txt)" | tee p2lines.txt
grep -a -i -E 'Lua error|bad header|unexpected symbol|attempt to (index|call)' logcat_dump.txt | head -10 | tee lua_errors.txt || true
grep -a -i -E 'FATAL|beginning of crash|has died|Force finishing|signal 11|SIGSEGV' logcat_dump.txt | head -10 | tee crash.txt || true
echo "=== SUMMARY ==="
echo "OBB_ORIG=$(awk '{print $1}' obb_device_orig.txt)"
echo "OBB_NEW=$(awk '{print $1}' obb_device_new.txt)"
echo "PATCH=$(cat patch.txt | tr '\n' ' ')"
echo "REPLACEMENT_OK=$(cat replacement_ok.txt)"
echo "VERIFY=$(grep -o 'ok=[A-Za-z]*' verifyG.txt)"
echo "STARTHALF=$(cat starthalf.txt) LUALINES=$(cat p2lines.txt)"
echo "ENGINE_LOG_LINES=$(cat p2log_lines.txt) PRINTHITS=$(cat p2log_sethits.txt)"
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit "$FAIL"
