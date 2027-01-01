#!/bin/bash
set -u
NOTE=/tmp/probe14.txt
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
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 300 adb install -r app.apk 2>&1 | tail -1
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
i=1
for xy in "160 250" "480 250" "160 160" "480 160" "320 250"; do
  set -- $xy
  timeout 60 adb shell input tap $1 $2 || true
  sleep 7
  if [ -n "$GLOG" ]; then
    timeout 60 adb shell "grep -aiE 'flow|screen|evt_' $GLOG | tail -12" | tr -d '\r' | cut -c1-140 > g$i.txt || true
    note "G$i=$(tr '\n' ';' < g$i.txt | cut -c1-400)"
  fi
  i=$((i+1))
done
echo "--- notes ---"; cat $NOTE
python3 - <<'PYOUT'
notes=[l for l in open('/tmp/probe14.txt').read().strip().split('\n') if l]
print('::notice title=SUMMARY::%s' % (' || '.join(notes))[:900])
PYOUT
exit 0
