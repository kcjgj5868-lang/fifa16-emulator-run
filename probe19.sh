#!/bin/bash
set -u
NOTE=/tmp/probe16.txt
: > $NOTE
note(){ echo "$1" >> $NOTE; }
timeout 120 adb root || true
timeout 120 adb wait-for-device
timeout 60 adb shell setenforce 0 || true
timeout 60 adb shell input keyevent 82 || true
timeout 60 adb shell wm dismiss-keyguard || true
timeout 60 adb shell svc power stayon true || true
mkdir -p obb_only data_only
tar -xf pack.tar -C obb_only obb || true
tar -xf pack.tar -C data_only data || true
OBBFILE=obb_only/obb/main.13.com.ea.gp.fifaworld.obb
echo NOPATCH > patch_out.txt
cat patch_out.txt
note "PATCH=$(tr '\n' '|' < patch_out.txt | cut -c1-300)"
timeout 60 adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
timeout 500 adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
timeout 300 adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
rm -rf data_only
cat > user_sel.ini <<'INI'
[ONLINE]
SERVERS=10.0.2.2
SERVERPORT=25200
FORCE-NON-SECURE=1
NO_VICTORY_SERVER_NEEDED=1
CONNECTION_TIMEOUT=5
INI
timeout 120 adb push user_sel.ini /sdcard/Android/data/com.ea.gp.fifaworld/user.ini || true
printf '[LOGGING]\r\nFLUSH_FILE=1\r\nDISABLED_CHANNELS="DIME|AArdvark|GPHDD|GP|Pres|RENDER"\r\nFILEONLY_CHANNELS="File"\r\nENABLED_CHANNELS="Default|VictoryClient|OnlineFlow|FeFlow|FUT|Audio|Online|Gameplay|DirtySock|EAStore|FE"\r\n' > logging.ini
timeout 120 adb push logging.ini /sdcard/Android/data/com.ea.gp.fifaworld/logging.ini || true
for f in platform.ini product.ini ; do timeout 120 adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
timeout 60 adb shell 'chmod -R 777 /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld' || true
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 300 adb install -r app.apk 2>&1 | tail -1
timeout 60 adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
timeout 60 adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
timeout 60 adb logcat -c || true
timeout 60 adb shell am start -n com.ea.gp.fifaworld/.fifa || true
shot(){ timeout 120 adb exec-out screencap -p > shot$1.png || true; }
sleep 50
shot 1
timeout 60 adb shell pidof com.ea.gp.fifaworld > pid1.txt || true
note "PID=$(cat pid1.txt)"
sleep 30
shot 2
timeout 120 adb shell 'find /sdcard/Android/data/com.ea.gp.fifaworld -type f -name "*.log" -o -type f -name "*.txt" 2>/dev/null | head -30' > lf0.txt || true
note "LOGFILES=$(tr '\n' '|' < lf0.txt | cut -c1-500)"
timeout 120 adb shell 'ls -lR /sdcard/Android/data/com.ea.gp.fifaworld/logs /sdcard/Android/data/com.ea.gp.fifaworld/files 2>/dev/null | head -60' > lf1.txt || true
note "DIRS=$(tr '\n' '|' < lf1.txt | cut -c1-500)"
for f in /sdcard/Android/data/com.ea.gp.fifaworld/fifa.log /sdcard/Android/data/com.ea.gp.fifaworld/logs/fifa.log /sdcard/Android/data/com.ea.gp.fifaworld/files/fifa.log; do
  timeout 60 adb shell "cat $f 2>/dev/null | tail -200" > eng_$(basename $(dirname $f))_$(basename $f) || true
done
ls -l eng_* 2>/dev/null
cat eng_* 2>/dev/null | tail -80 > eng_tail.txt || true
note "ENGTAIL=$(tr '\n' '|' < eng_tail.txt | cut -c1-700)"
timeout 120 adb logcat -d > log.txt 2>/dev/null || true
grep -i -E "logging|channel|\.log|FATAL|SIGSEGV" log.txt | tail -25 > l1.txt || true
ls -l shot*.png
git config user.email "ci@local"; git config user.name "ci"
git add -A shot*.png log.txt l1.txt pid1.txt patch_out.txt lf0.txt lf1.txt eng_*.txt logging.ini platform_ini_orig.bin 2>/dev/null
git commit -q -m "shots" && git push -q origin HEAD:main && echo PUSHED || echo PUSH_FAIL
echo "--- notes ---"; cat $NOTE
python3 - <<'PYOUT'
notes=[l for l in open('/tmp/probe16.txt').read().strip().split('\n') if l]
print('::notice title=SUMMARY::%s' % (' || '.join(notes))[:1400])
PYOUT
exit 0
