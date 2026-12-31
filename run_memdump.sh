#!/bin/bash
# memdump: boot the game, dump the loaded libfifa.so from /proc/<pid>/mem,
# then look for absolute pointers to the DirectIP strings. No OBB change.
set -u
FAIL=0
fail() { echo "FAIL: $*"; FAIL=1; }
OBB=/sdcard/Android/obb/com.ea.gp.fifaworld/main.13.com.ea.gp.fifaworld.obb

echo "=== abilist ==="
timeout 120 adb shell getprop ro.product.cpu.abilist | tr -d '\r' | tee abilist.txt
if ! grep -q 'armeabi-v7a' abilist.txt; then echo "=== SKIP ==="; exit 0; fi

timeout 120 adb root || true
timeout 120 adb wait-for-device
timeout 120 adb shell setenforce 0 || true
timeout 120 adb shell 'echo 0 > /proc/sys/kernel/yama/ptrace_scope' || true

echo "=== push obb and data ==="
timeout 120 adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
mkdir -p obb_only data_only
tar -xf pack.tar -C obb_only obb || true
timeout 300 adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
tar -xf pack.tar -C data_only data || true
timeout 300 adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
rm -rf obb_only data_only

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

echo "=== install ==="
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 300 adb install -r app.apk 2>&1 | tee install.txt
grep -q Success install.txt && echo INSTALL=SUCCESS || { echo INSTALL=FAILED; fail "install"; }
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true

echo "=== launch ==="
timeout 120 adb logcat -c || true
timeout 120 adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 50
PID=$(timeout 120 adb shell pidof com.ea.gp.fifaworld | tr -d '\r')
echo "PID=$PID" | tee pid.txt
if [ -z "${PID:-}" ]; then fail "no pid"; echo "ANNO_MARK result=NO_PID"; else
  timeout 120 adb shell "cat /proc/$PID/maps" | tr -d '\r' > maps.txt || fail "maps failed"
  wc -l maps.txt | tee maps_lines.txt
  grep -c libfifa maps.txt | tee libfifa_maps.txt || true

  python3 - "$PID" <<'PY'
import sys
pid=sys.argv[1]
rows=[]
for line in open('maps.txt'):
    p=line.split()
    if len(p)<6: continue
    a,b=p[0].split('-')
    if not p[5].endswith('libfifa.so'): continue
    s,e=int(a,16),int(b,16)
    rows.append((s,e,p[1]))
with open('ranges.txt','w') as f:
    for s,e,perm in rows:
        f.write('%x %x %s\n' % (s,e,perm))
print('ranges', len(rows))
PY
  cat ranges.txt | tee ranges_out.txt

  while read -r S E PERM; do
    SKIP=$(( 0x$S / 4096 )); CNT=$(( (0x$E - 0x$S) / 4096 ))
    echo "dumping $S..$E blocks=$CNT"
    timeout 300 adb exec-out dd if=/proc/$PID/mem bs=4096 skip=$SKIP count=$CNT 2>/dev/null > "dump_$S.bin" || true
    ls -l "dump_$S.bin" | tee -a dumps.txt
  done < ranges.txt

  unzip -p app.apk lib/armeabi-v7a/libfifa.so > libfifa.so || fail "unzip lib"
  ls -l libfifa.so | tee -a dumps.txt
  python3 analyze.py | tee analyze_out.txt

  grep '^ANNO|' analyze_out.txt | while IFS='|' read -r _ title msg; do
    echo "::notice title=$title::$(echo "$msg" | cut -c1-180)"
  done
fi

echo "=== SUMMARY ==="
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
echo "::notice title=MEM_RESULT::$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit "$FAIL"
