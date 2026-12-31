#!/bin/bash
set -u
FAIL=0
echo "=== abilist ==="
timeout 120 adb shell getprop ro.product.cpu.abilist | tr -d '\r' | tee abilist.txt
grep -q armeabi-v7a abilist.txt || { echo SKIP; exit 0; }
timeout 120 adb root || true
timeout 120 adb wait-for-device
timeout 120 adb shell setenforce 0 || true
timeout 120 adb shell 'echo 0 > /proc/sys/kernel/yama/ptrace_scope' || true
echo "=== push ==="
timeout 120 adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
mkdir -p obb_only data_only
tar -xf pack.tar -C obb_only obb || true
timeout 300 adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
tar -xf pack.tar -C data_only data || true
timeout 300 adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
rm -rf obb_only data_only
echo "=== ini with 2 markers ==="
cat > user_marker.ini <<'INI'
SKIP_FE=1

[ONLINE]
SERVERS=10.0.2.2
SERVERPORT=25200
FORCE-NON-SECURE=1
NO_VICTORY_SERVER_NEEDED=1
CONNECTION_TIMEOUT=5
DIRECTIP_HOST=ZQ7MARKERZQ7
DIRECTIP_PORT=12345
DIRECTIP_ADDR=3232235777

[LOGGING]
FILENAME=ZQ7CTRLZQ7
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
  timeout 300 adb push user_marker.ini "$p" || true
done
for f in platform.ini product.ini ; do timeout 300 adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
timeout 120 adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true
echo "=== ini on device ==="
timeout 120 adb shell 'ls -l /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini 2>&1; md5sum /sdcard/Android/data/com.ea.gp.fifaworld/user.ini 2>&1' | tr -d '\r' | tee ini_check.txt
echo "=== install ==="
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 300 adb install -r app.apk 2>&1 | tee install.txt
grep -q Success install.txt && echo INSTALL=SUCCESS || { echo INSTALL=FAILED; FAIL=1; }
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
echo "=== launch ==="
timeout 120 adb logcat -c || true
timeout 120 adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 55
PID=$(timeout 120 adb shell pidof com.ea.gp.fifaworld | tr -d '\r')
echo "PID=$PID" | tee pid.txt
if [ -z "${PID:-}" ]; then echo "::notice title=MARKER::NO_PID"; FAIL=1; else
  timeout 120 adb shell "cat /proc/$PID/maps" | tr -d '\r' > maps.txt
  wc -l maps.txt | tee maps_lines.txt
  python3 - <<'PY'
rows=[]
for line in open('maps.txt'):
    p=line.split()
    if len(p)<5: continue
    a,b=p[0].split('-')
    path=p[5] if len(p)>5 else ''
    rows.append((int(a,16),int(b,16),p[1],path))
sel=[]; tot=0
for s,e,perm,path in rows:
    if 'libfifa.so' in path: kind='lib'
    elif perm=='rw-p' and (path=='' or path.startswith('[')): kind='heap'
    elif 'fifaworld' in path: kind='app'
    else: continue
    if tot>420*1024*1024: continue
    sel.append((s,e,kind)); tot+=e-s
with open('ranges.txt','w') as f:
    for s,e,kind in sel: f.write('%x %x %s\n' % (s,e,kind))
print('planned ranges', len(sel), 'bytes', tot)
PY
  while read -r S E KIND; do
    SKIP=$(( 0x$S / 4096 )); CNT=$(( (0x$E - 0x$S) / 4096 ))
    [ "$CNT" -le 0 ] && continue
    timeout 300 adb exec-out dd if=/proc/$PID/mem bs=4096 skip=$SKIP count=$CNT 2>/dev/null > "dump_$S.bin" || true
  done < ranges.txt
  python3 analyze_marker2.py | tee analyze_out.txt
  grep '^ANNO|' analyze_out.txt | while IFS='|' read -r _ title msg; do
    echo "::notice title=$title::$(echo "$msg" | cut -c1-180)"
  done
fi
echo "=== engine log ==="
timeout 120 adb shell 'ls -l /sdcard/Android/data/com.ea.gp.fifaworld/ 2>&1; ls -l /sdcard/Android/data/com.ea.gp.fifaworld/files 2>&1' | tr -d '\r' | head -30
timeout 180 adb shell 'for f in /sdcard/Android/data/com.ea.gp.fifaworld/*.log /sdcard/Android/data/com.ea.gp.fifaworld/files/*.log /sdcard/Android/data/com.ea.gp.fifaworld/files/*/*.log; do [ -f "$f" ] && echo "LOGFILE $f $(wc -c < "$f")"; done' 2>/dev/null | tr -d '\r' | head -20 | while read -r _ F SZ; do
  echo "::notice title=LOGFOUND::$F size=$SZ"
done
timeout 180 adb shell 'grep -aiE "directip|direct ip|direct_ip" /sdcard/Android/data/com.ea.gp.fifaworld/*.log /sdcard/Android/data/com.ea.gp.fifaworld/files/*.log 2>/dev/null | head -12' | tr -d '\r' | cut -c1-170 | while IFS= read -r L; do
  echo "::notice title=LOG_DIP::$L"
done
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
echo "::notice title=MARKER_RESULT::$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit "$FAIL"
