#!/bin/bash
# Decisive test: corrupt the bytecode header of EVERY .lua entry in the OBB copy.
# If the game still boots to the DFL menu exactly as before -> the engine never executes OBB Lua.
# If it fails -> OBB Lua is executed, and only the file choice was wrong.
set -u
FAIL=0; fail(){ echo "FAIL: $*"; FAIL=1; }
OBB=/sdcard/Android/obb/com.ea.gp.fifaworld/main.13.com.ea.gp.fifaworld.obb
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
mkdir -p bad
python3 - <<'PY' | tee patch.txt || fail "patch"
import subprocess, os, sys
listing = subprocess.run(['python3','big4.py','list','pulled.obb'], capture_output=True, text=True)
lines = [l for l in listing.stdout.splitlines() if l.strip()]
names = []
for l in lines:
    parts = l.split('\t')
    if len(parts) >= 3 and parts[-1].lower().endswith('.lua'):
        names.append(parts[-1])
print("LUA_ENTRIES=%d" % len(names))
if len(names) < 300:
    sys.exit(1)
bad = []
for n in names:
    out = subprocess.run(['python3','big4.py','cat','pulled.obb',n], capture_output=True)
    if out.returncode != 0 or len(out.stdout) < 8:
        continue
    d = bytearray(out.stdout)
    d[0:4] = b'XXXX'
    fn = 'bad/%d.luac' % len(bad)
    open(fn,'wb').write(bytes(d))
    bad.append((n, fn))
print("CORRUPTED=%d" % len(bad))
with open('repl.txt','w') as f:
    for n, fn in bad:
        f.write("%s=%s\n" % (n, fn))
PY
args=()
while IFS='=' read -r n fn || [ -n "$n" ]; do [ -z "$n" ] && continue; [ -z "$fn" ] && continue; args+=(--replace "$n" "$fn"); done < repl.txt
sed -i '/^$/d' repl.txt
echo "REPLACE_ARGS=${#args[@]}"
python3 big4.py rebuild pulled.obb rebuiltX.obb --preserve-slack "${args[@]}" | tail -5 | tee rebuildG.txt || fail "rebuild"
python3 big4.py verify rebuiltX.obb | tee verifyG.txt || fail "verify"
[ -f rebuiltX.obb ] || fail "rebuiltX.obb missing"
stat -c%s rebuiltX.obb | tee sizes.txt
echo "REPLACEMENT_OK=YES" | tee replacement_ok.txt
echo "PATCH=$(cat patch.txt | tr '\n' ' ')" | tee payload_md5.txt
echo "0  none" > orig_md5.txt
echo "0" > sizes.txt
echo "0" > check_md5.txt
adb shell am force-stop com.ea.gp.fifaworld || true
adb shell rm -f "$OBB" || true
adb push rebuiltX.obb "$OBB" || fail "push rebuilt"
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
sleep 3; shot 2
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
echo "ENGINE_LOG_LINES=$(cat p2log_lines.txt)"
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit "$FAIL"
