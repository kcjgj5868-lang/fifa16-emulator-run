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
ENABLED_CHANNELS="Default|VictoryClient|OnlineFlow|FeFlow|FE|File|LUA"
INI
cat > platform.ini <<'INI'
[SKIP_FE_PLAYNOW]
ENABLED=1
SKIP_NIS=1
SKIP_MAINMENU=0
MATCHFRAME_READY=1
HOME_TEAM=241
AWAY_TEAM=243
USER_SIDE=0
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
shot 1
sleep 25
shot 2
sleep 25
shot 3
timeout 120 adb logcat -d > log.txt 2>/dev/null || true
note "AUTOMATCH=$(grep -c -i automatch log.txt)"
note "ONLINE_LINES=$(grep -c -i -E 'direct ip|connection info|victory|p2p' log.txt)"
grep -i -E "automatch|direct ip|connection info|FREE_ROAM|FORCE_ONLINE|skip_fe" log.txt | tail -40 > l1.txt || true
note "LOGHITS=$(tr "\n" "|" < l1.txt | cut -c1-700)"
timeout 60 adb shell pidof com.ea.gp.fifaworld > pid.txt || true
note "PID=$(cat pid.txt)"
timeout 120 adb shell 'ls -R /sdcard/Android/data/com.ea.gp.fifaworld/logs 2>/dev/null | head -40' > lg0.txt || true
timeout 180 adb shell 'cat /sdcard/Android/data/com.ea.gp.fifaworld/logs/*.log 2>/dev/null | tail -400' > lg1.txt || true
timeout 180 adb shell 'cat /sdcard/Android/data/com.ea.gp.fifaworld/fifa.log 2>/dev/null | tail -200' > lg2.txt || true
note "LOGDIR=$(tr "\n" "|" < lg0.txt | cut -c1-300)"
grep -i -E "skip_fe|playnow|automatch|platform.ini|parse|config" lg1.txt lg2.txt | tail -30 > l2.txt || true
note "ENGLOG=$(tr "\n" "|" < l2.txt | cut -c1-600)"
ls -l shot*.png
git config user.email "ci@local"; git config user.name "ci"
git add -A shot*.png log.txt l1.txt pid.txt lg0.txt lg1.txt lg2.txt l2.txt 2>/dev/null; git commit -q -m "shots" && git push -q origin HEAD:main && echo PUSHED || echo PUSH_FAIL
echo "--- notes ---"; cat $NOTE
python3 - <<'PYOUT'
notes=[l for l in open('/tmp/probe16.txt').read().strip().split('\n') if l]
print('::notice title=SUMMARY::%s' % (' || '.join(notes))[:1200])
PYOUT
exit 0
