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
python3 copy_nav.py obb_only/obb/main.13.com.ea.gp.fifaworld.obb data_only > navcopy.txt 2>&1 || true
note "NAVCOPY=$(tr '\n' '|' < navcopy.txt | cut -c1-160)"
PG=data_only/data/data/ux/flows/mainflow/gamemodes/pregame
MF=data_only/data/data/ux/flows/mainflow/MainFlow.lua
python3 inject_disp.py "$MF" > dipin.txt 2>&1 || true
python3 inject_p.py $PG/TeamSelect/FriendlyTeamSelect.lua P1 FriendlyTeamSelect begin >> dipin.txt 2>&1 || true
python3 inject_p.py $PG/KitSelect/KitSelect.lua P2 KitSelect wait >> dipin.txt 2>&1 || true
python3 inject_p.py $PG/PlayMatch/Match.lua P3 Match accept >> dipin.txt 2>&1 || true
cat dipin.txt
note "INJ=$(tr '\n' '|' < dipin.txt | cut -c1-200)"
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
cat > startupconsole.txt <<'SC'
showconsole
DIRECTIP_HOST 1
DIRECTIP_PORT 25200
directip
displaymemory full
SC
timeout 60 adb push startupconsole.txt /sdcard/Android/data/com.ea.gp.fifaworld/startupconsole.txt || true
timeout 60 adb push startupconsole.txt /sdcard/Android/data/com.ea.gp.fifaworld/data/startupconsole.txt || true
timeout 60 adb push startupconsole.txt /sdcard/Android/data/com.ea.gp.fifaworld/data/data/ux/startupconsole.txt || true
timeout 60 adb shell 'chmod -R 777 /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld' || true
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 300 adb install -r app.apk 2>&1 | tail -1
timeout 60 adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
timeout 60 adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
timeout 60 adb logcat -c || true
timeout 60 adb shell am start -n com.ea.gp.fifaworld/.fifa || true
shot(){ timeout 120 adb exec-out screencap -p > shot$1.png || true; }
tap(){ timeout 120 adb shell input tap $1 $2 || true; }
sleep 50
tap 337 220
sleep 10
tap 208 138
sleep 2
tap 320 271
sleep 14
shot 1
tap 250 103
sleep 12
shot 2
tap 320 248
sleep 3
tap 183 308
sleep 10
shot 3
tap 183 308
sleep 12
shot 4
tap 320 248
sleep 3
tap 183 308
sleep 12
shot 5
tap 320 80
sleep 10
shot 6
tap 320 213
sleep 3
tap 320 213
sleep 15
shot 7
sleep 10
shot 8
timeout 60 adb shell pidof com.ea.gp.fifaworld > pid1.txt || true
note "PID=$(cat pid1.txt)"
timeout 120 adb logcat -d > log.txt 2>/dev/null || true
grep -i -E "Pregame|PrivateMatch|Direct IP|DIRECTIP|Invite|demangler|waiting" log.txt | tail -50 > dip3.txt || true
note "LOGHITS=$(tr '\n' '|' < dip3.txt | cut -c1-700)"
git config user.email "ci@local"; git config user.name "ci"
git add -A shot*.png log.txt dip3.txt pid1.txt navcopy.txt dipin.txt startupconsole.txt 2>/dev/null
git commit -q -m "shots" && git push -q origin HEAD:main && echo PUSHED || echo PUSH_FAIL
echo "--- notes ---"; cat $NOTE
python3 - <<'PYOUT'
notes=[l for l in open('/tmp/probe16.txt').read().strip().split('\n') if l]
print('::notice title=SUMMARY::%s' % (' || '.join(notes))[:1200])
PYOUT
exit 0
