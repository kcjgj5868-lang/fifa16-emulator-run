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
cp $OBBFILE orig_main.obb
python3 patch_ini.py $OBBFILE flip > patch_out.txt 2>&1 || true
cat patch_out.txt
note "PATCH=$(tr '\n' '|' < patch_out.txt | cut -c1-260)"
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
for f in platform.ini product.ini ; do timeout 120 adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
timeout 60 adb shell 'chmod -R 777 /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld' || true
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 300 adb install -r app.apk 2>&1 | tail -1
timeout 60 adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
timeout 60 adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
shot(){ timeout 120 adb exec-out screencap -p > shot$1.png || true; }
boot(){ timeout 60 adb logcat -c || true; timeout 60 adb shell am start -n com.ea.gp.fifaworld/.fifa || true; }
# ---- Boot A: original OBB (control)
boot
sleep 50
shot A1
timeout 60 adb shell pidof com.ea.gp.fifaworld > pidA1.txt || true
sleep 25
shot A2
timeout 60 adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus > focusA.txt || true
note "A_PID1=$(cat pidA1.txt) A_FOCUS=$(cat focusA.txt | tr -d '\n')"
timeout 60 adb shell am force-stop com.ea.gp.fifaworld || true
sleep 3
# ---- pull Nimble log
timeout 120 adb shell 'ls -l /sdcard/com.ea.gp.fifaworld 2>/dev/null' > n0.txt || true
note "NIMDIR=$(tr '\n' '|' < n0.txt | cut -c1-400)"
timeout 180 adb shell 'cat /sdcard/com.ea.gp.fifaworld/Nimble.log 2>/dev/null' > nimble.txt || true
wc -l nimble.txt >> n0.txt
grep -i -E "ini|config|nav|flow|event|victory|online|p2p|private" nimble.txt | tail -60 > n1.txt || true
note "NIMHITS=$(tr '\n' '|' < n1.txt | cut -c1-500)"
# ---- Boot B: patched OBB
timeout 500 adb push $OBBFILE /sdcard/Android/obb/com.ea.gp.fifaworld/main.13.com.ea.gp.fifaworld.obb || true
boot
sleep 50
shot B1
timeout 60 adb shell pidof com.ea.gp.fifaworld > pidB1.txt || true
sleep 25
shot B2
timeout 60 adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus > focusB.txt || true
note "B_PID1=$(cat pidB1.txt) B_FOCUS=$(cat focusB.txt | tr -d '\n')"
timeout 120 adb logcat -d > log.txt 2>/dev/null || true
grep -i -E "fifaworld|FATAL|SIGSEGV" log.txt | tail -25 > l1.txt || true
note "LOGHITS=$(tr '\n' '|' < l1.txt | cut -c1-500)"
ls -l shot*.png
git config user.email "ci@local"; git config user.name "ci"
git add -A shot*.png log.txt l1.txt pidA1.txt pidB1.txt focusA.txt focusB.txt patch_out.txt platform_ini_orig.bin nimble.txt n0.txt n1.txt 2>/dev/null
git commit -q -m "shots" && git push -q origin HEAD:main && echo PUSHED || echo PUSH_FAIL
echo "--- notes ---"; cat $NOTE
python3 - <<'PYOUT'
notes=[l for l in open('/tmp/probe16.txt').read().strip().split('\n') if l]
print('::notice title=SUMMARY::%s' % (' || '.join(notes))[:1200])
PYOUT
exit 0
