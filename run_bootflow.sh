#!/bin/bash
# console: one file, one path, one replacement.
# Replaces ONLY data\ux\main\Root.lua inside the shipped OBB, proves the
# archive tree is identical to the original except that single entry, then boots the game.
# Root_p2 shows the debug console at boot and runs "onln" to print its command list.
set -u
FAIL=0
fail() { echo "FAIL: $*"; FAIL=1; }
OBB=/sdcard/Android/obb/com.ea.gp.fifaworld/main.13.com.ea.gp.fifaworld.obb
ROOTPATH='data\ux\main\Root.lua'

echo "=== abilist ==="
timeout 120 adb shell getprop ro.product.cpu.abilist | tr -d '\r' | tee abilist.txt
timeout 120 adb shell getprop ro.build.version.sdk | tr -d '\r' | tee sdk.txt || true
if ! grep -q 'armeabi-v7a' abilist.txt; then echo "=== SKIP: armeabi-v7a missing ==="; exit 0; fi

echo "=== root ==="
timeout 120 adb root || true
timeout 120 adb wait-for-device
timeout 120 adb shell setenforce 0 || true
timeout 120 adb logcat -G 16M || true
timeout 120 adb logcat -c || true

echo "=== push obb ==="
timeout 120 adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
mkdir -p obb_only
tar -xf pack.tar -C obb_only obb || true
timeout 300 adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
rm -rf obb_only

echo "=== push data ==="
mkdir -p data_only
tar -xf pack.tar -C data_only data || true
timeout 300 adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
rm -rf data_only

echo "=== ini ==="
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
  timeout 120 adb shell mkdir -p "$(dirname "$p")" || true
  timeout 300 adb push user_playnow.ini "$p" || true
done
for f in platform.ini product.ini ; do timeout 300 adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
timeout 120 adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true

echo "=== shipped obb on device ==="
timeout 120 adb shell "md5sum $OBB; stat -c%s $OBB" | tr -d '\r' | tee obb_device_orig.txt
timeout 300 adb pull "$OBB" pulled.obb || fail "pull failed"
md5sum pulled.obb | tee obb_pulled_md5.txt

echo "=== payload ==="
base64 -d Root_p2.luac.b64 > Root_p2.luac || fail "decode failed"
md5sum Root_p2.luac | tee payload_md5.txt
stat -c%s Root_p2.luac | tee payload_size.txt
python3 big4.py cat pulled.obb "$ROOTPATH" > Root_orig.luac || fail "extract orig failed"
stat -c%s Root_orig.luac | tee orig_size.txt
cmp -s Root_orig.luac Root_p2.luac && echo "SAME_AS_ORIG=YES" || echo "SAME_AS_ORIG=NO"

echo "=== tree check helper ==="
cat > tree_check.py <<'PY'
import sys, importlib.util
spec = importlib.util.spec_from_file_location("big4", "big4.py")
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
orig, new = sys.argv[1], sys.argv[2]
key = b'data\\ux\\main\\Root.lua'
a = m.parse(orig)
na = [n for _, _, n in a['recs']]
print("TREE_ORIG_ENTRIES=%d" % len(na))
print("TREE_ORIG_DUP_PATHS=%d" % (len(na) - len(set(na))))
print("TREE_ROOT_ENTRIES=%d" % na.count(key))
if new == '-':
    sys.exit(0)
b = m.parse(new)
nb = [n for _, _, n in b['recs']]
print("TREE_NEW_ENTRIES=%d" % len(nb))
print("TREE_NEW_DUP_PATHS=%d" % (len(nb) - len(set(nb))))
print("TREE_SAME_ORDER_AND_NAMES=%s" % (na == nb))
print("TREE_EXTRA_PATHS=%d" % len(set(nb) - set(na)))
print("TREE_MISSING_PATHS=%d" % len(set(na) - set(nb)))
ma = {n: (o, l) for o, l, n in a['recs']}
mb = {n: (o, l) for o, l, n in b['recs']}
diffs = []
with open(orig, 'rb') as fa, open(new, 'rb') as fb:
    for n in na:
        oa, la = ma[n]; ob, lb = mb[n]
        if la != lb:
            diffs.append((n.decode('latin1'), la, lb)); continue
        fa.seek(oa); fb.seek(ob)
        if fa.read(la) != fb.read(lb):
            diffs.append((n.decode('latin1'), la, lb))
print("TREE_DIFF_COUNT=%d" % len(diffs))
for d in diffs[:5]:
    print("TREE_DIFF %s %d -> %d" % d)
ok = (na == nb and len(diffs) == 1 and diffs[0][0] == 'data\\ux\\main\\Root.lua')
print("TREE_RESULT=%s" % ("PASS" if ok else "FAIL"))
PY
python3 tree_check.py pulled.obb - | tee tree_orig.txt
ROOT_N=$(grep -o 'TREE_ROOT_ENTRIES=[0-9]*' tree_orig.txt | cut -d= -f2)
if [ "${ROOT_N:-0}" != "1" ]; then fail "BootFlow.lua appears ${ROOT_N:-0} times in the archive, expected exactly 1"; fi

echo "=== rebuild: BootFlow only ==="
python3 big4.py rebuild pulled.obb rebuiltB.obb --preserve-slack --replace "$ROOTPATH=Root_p2.luac" | tee rebuildB.txt || fail "rebuild failed"
python3 big4.py verify rebuiltB.obb | tee verifyB.txt || fail "verify failed"
python3 big4.py cat rebuiltB.obb "$ROOTPATH" > chk_root.luac || fail "check BootFlow failed"
cmp -s chk_root.luac Root_p2.luac && echo "REPLACEMENT_OK=YES" | tee replacement_ok.txt || { echo "REPLACEMENT_OK=NO" | tee replacement_ok.txt; fail "replacement mismatch"; }
echo "=== tree compare: original vs rebuilt ==="
python3 tree_check.py pulled.obb rebuiltB.obb | tee tree_compare.txt
grep -q 'TREE_RESULT=PASS' tree_compare.txt || fail "tree compare failed"
grep -q 'TREE_SAME_ORDER_AND_NAMES=True' tree_compare.txt || fail "entry order/names differ"

echo "=== swap in the rebuilt archive ==="
timeout 120 adb shell am force-stop com.ea.gp.fifaworld || true
timeout 120 adb shell rm -f "$OBB" || true
timeout 300 adb push rebuiltB.obb "$OBB" || fail "push failed"
timeout 120 adb shell "md5sum $OBB; stat -c%s $OBB" | tr -d '\r' | tee obb_device_new.txt

echo "=== install (fresh) ==="
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 300 adb install -r app.apk 2>&1 | tee install.txt
if grep -q 'Success' install.txt; then echo "INSTALL=SUCCESS"; else echo "INSTALL=FAILED"; fail "install failed"; fi
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true

W=640; H=320
shot=0
shot_take() { shot=$((shot+1)); timeout 120 adb exec-out screencap -p > "s${shot}.png" || true; echo "s${shot} ($1)"; }

echo "=== boot ==="; echo "HB_START=$(date -u +%H:%M:%S)"
timeout 120 adb logcat -c || true
timeout 120 adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 40
timeout 120 adb exec-out screencap > probe.raw || true
WW=$(python3 -c "import struct;d=open('probe.raw','rb').read(16);print(struct.unpack('<I',d[0:4])[0])" 2>/dev/null || echo 0)
HH=$(python3 -c "import struct;d=open('probe.raw','rb').read(16);print(struct.unpack('<I',d[4:8])[0])" 2>/dev/null || echo 0)
if [ "${WW:-0}" -ge 100 ] && [ "${HH:-0}" -ge 100 ]; then W=$WW; H=$HH; fi
echo "screen=${W}x${H}" | tee screen.txt
echo "HB_T40=$(date -u +%H:%M:%S)"; shot_take "t40"
sleep 30
timeout 120 adb shell input text "onln" || true
sleep 2
timeout 120 adb shell input keyevent 66 || true
sleep 3
echo "HB_T70=$(date -u +%H:%M:%S)"; shot_take "t70"
sleep 30
echo "HB_T100=$(date -u +%H:%M:%S)"; shot_take "t100"
timeout 120 adb shell input tap $(( W * 50 / 100 )) $(( H * 50 / 100 )) || true
sleep 15
echo "HB_T115=$(date -u +%H:%M:%S)"; shot_take "t115"
echo "pid: $(timeout 120 adb shell pidof com.ea.gp.fifaworld | tr -d '\r')" | tee pid.txt

timeout 180 adb logcat -d -v time > logcat_dump.txt || true

echo "=== markers ==="
grep -o 'user.ini nKeys\[[0-9]*\]' logcat_dump.txt | head -1 | tee ini.txt || true
echo "STARTHALF=$(grep -c 'StartHalf' logcat_dump.txt)" | tee starthalf.txt
echo "BOOTFLOW_LOGGED=$(grep -c -a 'BootFlow' logcat_dump.txt)" | tee bootflow_logged.txt
echo "=== console probes ==="
grep -a -i -E 'onln|usage:|DebugConsole|console' logcat_dump.txt | head -40 | cut -c1-200 | tee console_probe.txt || true
echo "=== lua errors ==="
grep -a -i -E 'Lua error|bad header|unexpected symbol|attempt to (index|call)' logcat_dump.txt | head -10 | cut -c1-200 | tee lua_errors.txt || true
echo "=== crash scan ==="
grep -a -i -E 'FATAL|beginning of crash|has died|Force finishing|AndroidRuntime|signal 11|SIGSEGV|ANR in' logcat_dump.txt | head -10 | cut -c1-200 | tee crash.txt || true

echo "=== SUMMARY ==="
emit() { echo "::notice title=$1::$2"; }
echo "OBB_ORIG=$(awk '{print $1}' obb_device_orig.txt)"
echo "OBB_NEW=$(awk '{print $1}' obb_device_new.txt)"
echo "PAYLOAD=$(cat payload_md5.txt) size=$(cat payload_size.txt) orig_size=$(cat orig_size.txt)"
echo "REPLACEMENT_OK=$(cat replacement_ok.txt)"
echo "TREE=$(grep -E 'TREE_ORIG_ENTRIES|TREE_NEW_ENTRIES|TREE_SAME_ORDER_AND_NAMES|TREE_EXTRA_PATHS|TREE_MISSING_PATHS|TREE_DIFF_COUNT|TREE_ROOT_ENTRIES|TREE_RESULT' tree_compare.txt | tr '\n' ' ')"
echo "VERIFY=$(grep -o 'ok=[A-Za-z]*' verifyB.txt)"
echo "STARTHALF=$(cat starthalf.txt) BOOTFLOW_LOGGED=$(cat bootflow_logged.txt)"
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
emit FIFA_TREE "$(grep -E 'TREE_ORIG_ENTRIES|TREE_NEW_ENTRIES|TREE_SAME_ORDER_AND_NAMES|TREE_DIFF_COUNT|TREE_RESULT' tree_compare.txt | tr '\n' ' ')"
emit FIFA_STATE "STARTHALF=$(cat starthalf.txt) REPL=$(cat replacement_ok.txt)"
if [ -s console_probe.txt ]; then while IFS= read -r l; do emit FIFA_CONSOLE "$(echo "$l" | cut -c1-180)"; done < console_probe.txt; fi
emit FIFA_RESULT "$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit "$FAIL"
