#!/bin/bash
set -u
NOTE=/tmp/probe15.txt
: > $NOTE
note(){ echo "$1" >> $NOTE; }
timeout 120 adb root || true
timeout 120 adb wait-for-device
timeout 60 adb shell setenforce 0 || true
timeout 60 adb shell input keyevent 82 || true
timeout 60 adb shell wm dismiss-keyguard || true
timeout 60 adb shell input swipe 540 1700 540 300 150 || true
timeout 60 adb shell svc power stayon true || true
mkdir -p obb_only data_only
tar -xf pack.tar -C obb_only obb || true
tar -xf pack.tar -C data_only data || true
timeout 60 adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
timeout 400 adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
timeout 300 adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
rm -rf obb_only data_only
cat > user_sel.ini <<'INI'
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
for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini ; do
  timeout 60 adb shell mkdir -p "$(dirname "$p")" || true
  timeout 120 adb push user_sel.ini "$p" || true
done
for f in platform.ini product.ini ; do timeout 120 adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
timeout 60 adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true
rm -rf apklib; mkdir -p apklib
unzip -o -q app.apk 'lib/armeabi-v7a/libfifa.so' -d apklib
python3 - <<'PY'
import struct
p='apklib/lib/armeabi-v7a/libfifa.so'
d=bytearray(open(p,'rb').read())
A=0x19f3a24
print('orig=%s' % d[A:A+4].hex())
d[A:A+4]=struct.pack('<I',0xE7F000F0)
open(p,'wb').write(bytes(d))
PY
rm -rf apkpatch; mkdir -p apkpatch
unzip -o -q app.apk -d apkpatch
cp apklib/lib/armeabi-v7a/libfifa.so apkpatch/lib/armeabi-v7a/libfifa.so
( cd apkpatch && zip -q -r -X ../app_mark.apk . )
[ -f ~/.android/debug.keystore ] || keytool -genkey -v -keystore ~/.android/debug.keystore -storepass android -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
APKSIGNER=$(ls $ANDROID_HOME/build-tools/*/apksigner 2>/dev/null | tail -1)
ZIPALIGN=$(ls $ANDROID_HOME/build-tools/*/zipalign 2>/dev/null | tail -1)
[ -n "$ZIPALIGN" ] && $ZIPALIGN -f -p 4 app_mark.apk app_al.apk >/dev/null 2>&1 && mv app_al.apk app_mark.apk
[ -n "$APKSIGNER" ] && $APKSIGNER sign --ks ~/.android/debug.keystore --ks-pass pass:android --key-pass pass:android app_mark.apk 2>&1 | tail -1
note "MARK_APK=built"
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 300 adb install -r app_mark.apk 2>&1 | tail -1
timeout 60 adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
timeout 60 adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
timeout 60 adb logcat -c || true
timeout 60 adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 50
dumpui(){
  local tag=$1
  timeout 60 adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  timeout 60 adb shell cat /sdcard/ui.xml 2>/dev/null | tr -d '\r' > ui_$tag.xml
  local txt
  txt=$(grep -o 'text="[^"]*"' ui_$tag.xml | sed 's/text="//;s/"//' | grep -v '^$' | tr '\n' '/' | cut -c1-400)
  note "UI${tag}=${txt:-none}"
}
dumpui 0
GLOG=$(timeout 60 adb shell "ls /sdcard/Android/data/com.ea.gp.fifaworld/*.log 2>/dev/null | head -1" | tr -d '\r')
note "GLOG=$GLOG"
if [ -n "$GLOG" ]; then
  timeout 60 adb shell "grep -aiE 'flow|screen|evt_|nav' $GLOG | tail -40" | tr -d '\r' | cut -c1-160 > g0.txt || true
  note "G0=$(tr '\n' ';' < g0.txt | cut -c1-500)"
fi
for xy in "160 250" "480 250" "320 180" "160 160" "480 160"; do
  set -- $xy
  timeout 60 adb shell input tap $1 $2 || true
  sleep 6
  SIG=$(timeout 60 adb logcat -d 2>/dev/null | grep -aE "Fatal signal|SIGILL|SIGSEGV" | tail -1 | cut -c1-140)
  note "TAP$1_$2=${SIG:-none}"
  PID=$(timeout 30 adb shell pidof com.ea.gp.fifaworld | tr -d '\r')
  note "PID_AFTER=${PID:-dead}"
done
timeout 60 adb logcat -d 2>/dev/null | grep -aA3 "Fatal signal" | head -12 | cut -c1-160 > sig.txt || true
cat sig.txt >> $NOTE
echo "--- notes ---"; cat $NOTE
python3 - <<'PYOUT'
notes=[l for l in open('/tmp/probe14.txt').read().strip().split('\n') if l]
print('::notice title=SUMMARY::%s' % (' || '.join(notes))[:900])
PYOUT
exit 0
