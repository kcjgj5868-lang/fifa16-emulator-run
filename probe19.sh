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
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-/usr/local/lib/android/sdk}}"
BT=$(ls -d $SDK/build-tools/*/ 2>/dev/null | tail -1)
echo "BT=$BT"
echo "=== repackage apk with patched libfifa.so ==="
rm -rf apkwork; mkdir -p apkwork
unzip -q app.apk -d apkwork || echo UNZIP_FAIL
ls apkwork/lib/ 2>/dev/null
python3 patch_so.py apkwork/lib/armeabi-v7a/libfifa.so libfifa_patched.so > patchdoc.txt 2>&1 || echo PATCH_FAIL
cat patchdoc.txt
cp -f libfifa_patched.so apkwork/lib/armeabi-v7a/libfifa.so
( cd apkwork && zip -q -r -X ../app_mod.apk . ) || echo ZIP_FAIL
zip -q -0 app_mod.apk lib/armeabi-v7a/libfifa.so || echo ZIP0_FAIL
ls -l app_mod.apk
if [ -n "$BT" ]; then
  "${BT}zipalign" -f -p 4 app_mod.apk app_aligned.apk || echo ALIGN_FAIL
else
  cp app_mod.apk app_aligned.apk
fi
keytool -genkeypair -keystore ks.jks -storepass android -keypass android -alias a -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=a" > keytool.txt 2>&1 || echo KEYTOOL_FAIL
if [ -n "$BT" ]; then
  "${BT}apksigner" sign --ks ks.jks --ks-pass pass:android --key-pass pass:android --out app_signed.apk app_aligned.apk > sign.txt 2>&1 || echo SIGN_FAIL
else
  cp app_aligned.apk app_signed.apk
fi
ls -l app_signed.apk 2>/dev/null || cp app_aligned.apk app_signed.apk
rm -rf apkwork
echo "=== prep data ==="
mkdir -p obb_only data_only
tar -xf pack.tar -C obb_only obb || true
tar -xf pack.tar -C data_only data || true
python3 copy_nav.py obb_only/obb/main.13.com.ea.gp.fifaworld.obb data_only > navcopy.txt 2>&1 || true
MF=data_only/data/data/ux/flows/mainflow/MainFlow.lua
python3 inject_cmds2.py "$MF" > dipin.txt 2>&1 || true
cat dipin.txt
timeout 60 adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
timeout 500 adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
timeout 300 adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
rm -rf data_only
cat > user_sel.ini <<'INI'
[LOGGING]
FILENAME=fifa
FLUSH_FILE=1
ENABLED_CHANNELS="Default|VictoryClient|OnlineFlow|FeFlow|FUT|Audio|Online|Gameplay|DirtySock|EAStore|FE|File|LUA"

[ONLINE]
CONSOLE=1
LOGGING=1
SCREENDEBUG=1
FORCE_DEMANGLER=1
SERVERS=10.0.2.2
SERVERPORT=25200
FORCE-NON-SECURE=1
NO_VICTORY_SERVER_NEEDED=1
CONNECTION_TIMEOUT=5
INI
timeout 120 adb push user_sel.ini /sdcard/Android/data/com.ea.gp.fifaworld/user.ini || true
timeout 60 adb shell 'chmod -R 777 /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld' || true
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 400 adb install -r app_signed.apk 2>&1 | tail -2
timeout 60 adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
timeout 60 adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
timeout 60 adb logcat -c || true
timeout 60 adb shell am start -n com.ea.gp.fifaworld/.fifa || true
shot(){ timeout 120 adb exec-out screencap -p > shot$1.png || true; }
sleep 60
shot 0a
sleep 30
shot 0b
sleep 20
timeout 120 adb shell input tap 337 220 || true
sleep 10
timeout 120 adb shell input tap 208 138 || true
sleep 2
timeout 120 adb shell input tap 320 271 || true
sleep 14
shot 1
timeout 60 adb shell 'netstat -anp 2>/dev/null | grep -E "fifaworld|3600|25200"' > net1.txt 2>/dev/null || true
timeout 60 adb shell input tap 320 248 || true
sleep 6
shot 2
timeout 60 adb shell 'netstat -anp 2>/dev/null | grep -E "fifaworld|3600|25200"' > net2.txt 2>/dev/null || true
timeout 60 adb shell pidof com.ea.gp.fifaworld > pid1.txt || true
note "PID=$(cat pid1.txt)"
timeout 120 adb logcat -d > log.txt 2>/dev/null || true
grep -i -E "console|DIRECTIP|Direct IP|PrivateMatch" log.txt | tail -30 > dip3.txt || true
note "LOGHITS=$(tr '\n' '|' < dip3.txt | cut -c1-400)"
git config user.email "ci@local"; git config user.name "ci"
git add -A shot*.png net1.txt net2.txt log.txt dip3.txt pid1.txt navcopy.txt dipin.txt patchdoc.txt keytool.txt sign.txt 2>/dev/null
git commit -q -m "shots" && git push -q origin HEAD:main && echo PUSHED || echo PUSH_FAIL
echo "--- notes ---"; cat $NOTE
python3 - <<'PYOUT'
notes=[l for l in open('/tmp/probe16.txt').read().strip().split('\n') if l]
print('::notice title=SUMMARY::%s' % (' || '.join(notes))[:1200])
PYOUT
exit 0
