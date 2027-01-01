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
sleep 50
shot(){ timeout 120 adb exec-out screencap -p > shot$1.png || true; }
tap(){ timeout 120 adb shell input tap $1 $2 || true; }
tap 337 220
sleep 8
tap 208 138
sleep 2
tap 320 271
sleep 8
shot 1
note "GATE_DONE"
# dump where the accept state is stored
timeout 120 adb shell 'ls -R /sdcard/Android/data/com.ea.gp.fifaworld 2>/dev/null | head -120' > d1.txt || true
note "DATADIR=$(tr "\n" "|" < d1.txt | cut -c1-700)"
timeout 120 adb shell 'find /sdcard/Android/data/com.ea.gp.fifaworld -maxdepth 4 -type f 2>/dev/null | head -60' > d2.txt || true
note "FILES=$(tr "\n" "|" < d2.txt | cut -c1-700)"
timeout 120 adb shell 'ls -l /data/data/com.ea.gp.fifaworld/shared_prefs 2>/dev/null' > d3.txt || true
note "PREFS=$(tr "\n" "|" < d3.txt | cut -c1-400)"
# navigate: Outros tab
tap 266 37
sleep 7
shot 2
# first tile in Outros row
tap 250 103
sleep 8
shot 3
sleep 6
shot 4
ls -l shot*.png
git config user.email "ci@local"; git config user.name "ci"
git add -A shot*.png d1.txt d2.txt d3.txt 2>/dev/null; git commit -q -m "shots" && git push -q origin HEAD:main && echo PUSHED || echo PUSH_FAIL
echo "--- notes ---"; cat $NOTE
python3 - <<'PYOUT'
notes=[l for l in open('/tmp/probe16.txt').read().strip().split('
') if l]
print('::notice title=SUMMARY::%s' % (' || '.join(notes))[:1200])
PYOUT
exit 0
