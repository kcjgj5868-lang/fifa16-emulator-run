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
cat navcopy.txt
note "NAVCOPY=$(tr '\n' '|' < navcopy.txt | cut -c1-200)"
NAVF=data_only/data/data/ux/flows/mainflow/gamemodes/QuickMatch/QuickMatch.nav
python3 - "$NAVF" > navflip.txt 2>&1 <<'PYN'
import sys, io, json
p = sys.argv[1]
raw = io.open(p, 'r', encoding='latin-1').read()
if '"flow": "online"' in raw:
    print('ALREADY'); sys.exit(0)
if '"flow": "offline"' not in raw:
    print('NO_OFFLINE'); sys.exit(1)
new = raw.replace('"flow": "offline"', '"flow": "online"', 1)
json.loads(new)
io.open(p, 'w', encoding='latin-1').write(new)
print('NAV_FLIPPED')
PYN
cat navflip.txt
note "NAVFLIP=$(tr '\n' '|' < navflip.txt | cut -c1-150)"
MMF=data_only/data/data/ux/flows/mainflow/gamemodes/pregame/matchmaking/matchmaking.nav
python3 navfriendly.py "$MMF" > navfriend.txt 2>&1 || true
cat navfriend.txt
note "NAVFRIEND=$(tr '\n' '|' < navfriend.txt | cut -c1-150)"
python3 inject_friendly.py data_only/data/data/ux/flows/mainflow/gamemodes/pregame/TeamSelect/FriendlyTeamSelect.lua > kit.txt 2>&1 || true
cat kit.txt
note "KIT=$(tr '\n' '|' < kit.txt | cut -c1-120)"
LF=data_only/data/data/ux/flows/mainflow/gamemodes/MainMenu/MainHub.lua
python3 inject_hub.py $LF > inj.txt 2>&1 || true
cat inj.txt
grep -c FRIEND_TILE $LF >> inj.txt || true
note "INJECT=$(tr '\n' '|' < inj.txt | cut -c1-200)"
timeout 60 adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
timeout 500 adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
timeout 300 adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
rm -rf data_only
cat > user_sel.ini <<'INI'
[LOGGING]
FILENAME=fifa
FLUSH_FILE=1
FILEONLY_CHANNELS=""
ENABLED_CHANNELS="Default|VictoryClient|OnlineFlow|FeFlow|FUT|Audio|Online|Gameplay|DirtySock|EAStore|FE|File|LUA"

[ONLINE]
SERVERS=10.0.2.2
SERVERPORT=25200
FORCE-NON-SECURE=1
NO_VICTORY_SERVER_NEEDED=1
CONNECTION_TIMEOUT=5
INI
timeout 120 adb push user_sel.ini /sdcard/Android/data/com.ea.gp.fifaworld/user.ini || true
timeout 60 adb shell 'chmod -R 777 /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld' || true
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 300 adb install -r app.apk 2>&1 | tail -1
timeout 60 adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
timeout 60 adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
timeout 60 adb logcat -c || true
timeout 60 adb shell am start -n com.ea.gp.fifaworld/.fifa || true
shot(){ timeout 120 adb exec-out screencap -p > shot$1.png || true; }
sleep 50
timeout 120 adb shell input tap 337 220 || true
sleep 10
timeout 120 adb shell input tap 208 138 || true
sleep 2
timeout 120 adb shell input tap 320 271 || true
sleep 12
shot 1
timeout 120 adb shell input tap 250 103 || true
sleep 12
shot 2
timeout 120 adb shell input tap 183 308 || true
sleep 10
shot 3
timeout 120 adb shell input tap 183 308 || true
sleep 12
shot 4
timeout 120 adb shell input tap 183 308 || true
sleep 12
shot 5
timeout 120 adb shell input tap 320 80 || true
sleep 12
shot 6
timeout 120 adb shell input tap 320 213 || true
sleep 3
timeout 120 adb shell input tap 320 213 || true
sleep 3
timeout 120 adb shell input tap 320 213 || true
sleep 20
sleep 20
shot 7
sleep 20
shot 8
timeout 60 adb shell pidof com.ea.gp.fifaworld > pid1.txt || true
note "PID=$(cat pid1.txt)"
timeout 120 adb logcat -d > log.txt 2>/dev/null || true
timeout 60 adb shell cat /sdcard/fr.txt > fr.txt 2>/dev/null || true
grep -i -E "INJECT|lua|mainflow|error" log.txt | tail -40 > l1.txt || true
note "LOGHITS=$(tr '\n' '|' < l1.txt | cut -c1-700)"
grep -i -E "P2P|TeamExchange|MatchMaking|socket|DirtySock|Victory|Peer|directip|Exchange" log.txt | tail -60 > l2.txt || true
note "NETLOG=$(tr '\n' '|' < l2.txt | cut -c1-900)"
note "FRFILE=$(tr '\n' '|' < fr.txt | cut -c1-200)"
ls -l shot*.png
git config user.email "ci@local"; git config user.name "ci"
git add -A shot*.png log.txt l1.txt l2.txt fr.txt pid1.txt inj.txt navcopy.txt navflip.txt navfriend.txt kit.txt 2>/dev/null
git commit -q -m "shots" && git push -q origin HEAD:main && echo PUSHED || echo PUSH_FAIL
echo "--- notes ---"; cat $NOTE
python3 - <<'PYOUT'
notes=[l for l in open('/tmp/probe16.txt').read().strip().split('\n') if l]
print('::notice title=SUMMARY::%s' % (' || '.join(notes))[:1200])
PYOUT
exit 0
