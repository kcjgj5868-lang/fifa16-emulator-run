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
ls -l $OBBFILE
python3 patch_ini.py $OBBFILE flip > patch_out.txt 2>&1 || true
cat patch_out.txt
note "PATCH=$(tr '\n' '|' < patch_out.txt | cut -c1-300)"
cp platform_ini_orig.bin /tmp/platform_ini_orig.bin 2>/dev/null || true
timeout 60 adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
timeout 500 adb push $OBBFILE /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
timeout 300 adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
rm -rf data_only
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
timeout 60 adb shell dumpsys window 2>/dev/null | grep -m2 mCurrentFocus > focus1.txt || true
note "FOCUS1=$(cat focus1.txt | tr '\n' '|')"
sleep 25
shot 2
sleep 25
shot 3
timeout 60 adb shell pidof com.ea.gp.fifaworld > pid1.txt || true
note "PID1=$(cat pid1.txt)"
if [ ! -s pid1.txt ]; then
  note "GAME_NOT_RUNNING_RESTORING"
  tar -xf pack.tar -C obb_only obb/main.13.com.ea.gp.fifaworld.obb || true
  timeout 500 adb push obb_only/obb/main.13.com.ea.gp.fifaworld.obb /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
  timeout 60 adb shell am start -n com.ea.gp.fifaworld/.fifa || true
  sleep 50
  shot R1
  sleep 25
  shot R2
  timeout 60 adb shell pidof com.ea.gp.fifaworld > pid2.txt || true
  note "PID2=$(cat pid2.txt)"
fi
timeout 120 adb logcat -d > log.txt 2>/dev/null || true
grep -i -E "iniData|platform.ini|SKIP_BOOTFLOW|chunkref|FATAL|SIGSEGV" log.txt | tail -30 > l1.txt || true
note "LOGHITS=$(tr '\n' '|' < l1.txt | cut -c1-600)"
ls -l shot*.png
git config user.email "ci@local"; git config user.name "ci"
git add -A shot*.png log.txt l1.txt pid1.txt pid2.txt focus1.txt patch_out.txt platform_ini_orig.bin 2>/dev/null
git commit -q -m "shots" && git push -q origin HEAD:main && echo PUSHED || echo PUSH_FAIL
echo "--- notes ---"; cat $NOTE
python3 - <<'PYOUT'
notes=[l for l in open('/tmp/probe16.txt').read().strip().split('\n') if l]
print('::notice title=SUMMARY::%s' % (' || '.join(notes))[:1200])
PYOUT
exit 0
