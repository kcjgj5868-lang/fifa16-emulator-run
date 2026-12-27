#!/bin/bash
# Freeze marker: replace the FIRST instruction of MainFlow.lua's main chunk with a jump to itself.
# If the flow runs, the game hangs at that point (screen stops changing). If the game behaves
# exactly as before, MainFlow.lua is not used by this mod's front-end.
set -u
FAIL=0; fail(){ echo "FAIL: $*"; FAIL=1; }
OBB=/sdcard/Android/obb/com.ea.gp.fifaworld/main.13.com.ea.gp.fifaworld.obb
MF='data\ux\flows\mainflow\MainFlow.lua'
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
python3 big4.py cat pulled.obb "$MF" > MainFlow_orig.luac || fail "extract"
md5sum MainFlow_orig.luac | tee orig_md5.txt
stat -c%s MainFlow_orig.luac | tee sizes.txt
python3 - <<'PY' | tee patch.txt || fail "patch"
import struct, sys
d = bytearray(open('MainFlow_orig.luac','rb').read())
if d[:4] != b'\x1bLua':
    print("NOT_LUAC"); sys.exit(1)
hdr = 12
n = struct.unpack('<I', d[hdr:hdr+4])[0]
code_off = hdr + 4 + n + 4 + 4 + 4 + 4
first = struct.unpack('<I', d[code_off:code_off+4])[0]
print("SRC_LEN=%d CODE_OFF=%d FIRST=%08x" % (n, code_off, first))
v = 22 | (131070 << 14)
struct.pack_into('<I', d, code_off, v)
open('MainFlow_freeze.luac','wb').write(bytes(d))
print("FREEZE_INSTR=%08x at %d" % (v, code_off))
PY
md5sum MainFlow_freeze.luac | tee payload_md5.txt
python3 big4.py rebuild pulled.obb rebuiltF.obb --preserve-slack --replace "$MF=MainFlow_freeze.luac" | tee rebuildG.txt || fail "rebuild"
python3 big4.py verify rebuiltF.obb | tee verifyG.txt || fail "verify"
python3 big4.py cat rebuiltF.obb "$MF" > chk.luac || fail "check"
md5sum chk.luac | tee check_md5.txt
if cmp -s chk.luac MainFlow_freeze.luac; then echo "REPLACEMENT_OK=YES" | tee replacement_ok.txt; else echo "REPLACEMENT_OK=NO" | tee replacement_ok.txt; fail "mismatch"; fi
adb shell am force-stop com.ea.gp.fifaworld || true
adb shell rm -f "$OBB" || true
adb push rebuiltF.obb "$OBB" || fail "push rebuilt"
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
sleep 28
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
  echo "B64T$i"
  base64 -w0 "t$i.png"
  echo
  echo "E64T$i"
done
grep -o 'user.ini nKeys\[[0-9]*\]' logcat_dump.txt | head -1 | tee ini.txt || true
echo "STARTHALF=$(grep -c StartHalf logcat_dump.txt)" | tee starthalf.txt
echo "LUALINES=$(grep -c -i lua logcat_dump.txt)" | tee p2lines.txt
echo "ANR=$(grep -c -i 'ANR in com.ea.gp.fifaworld\|Application Not Responding' logcat_dump.txt)" | tee p2log_lines.txt
echo "0" > p2log_sethits.txt
: > p2log_all.txt
grep -a -i -E 'Lua error|bad header|unexpected symbol' logcat_dump.txt | head -10 | tee lua_errors.txt || true
grep -a -i -E 'FATAL|beginning of crash|has died|Force finishing|ANR in|signal 11|SIGSEGV' logcat_dump.txt | head -10 | tee crash.txt || true
echo "=== SUMMARY ==="
echo "OBB_ORIG=$(awk '{print $1}' obb_device_orig.txt)"
echo "OBB_NEW=$(awk '{print $1}' obb_device_new.txt)"
echo "PATCH=$(cat patch.txt | tr '\n' ' ')"
echo "REPLACEMENT_OK=$(cat replacement_ok.txt)"
echo "VERIFY=$(grep -o 'ok=[A-Za-z]*' verifyG.txt)"
echo "STARTHALF=$(cat starthalf.txt) LUALINES=$(cat p2lines.txt) ANR=$(cat p2log_lines.txt)"
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit "$FAIL"
