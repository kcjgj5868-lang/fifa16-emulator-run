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
echo "=== extract and patch libfifa.so ==="
rm -rf apkwork; mkdir -p apkwork
unzip -o -q app.apk lib/armeabi-v7a/libfifa.so -d apkwork || echo UNZIP_FAIL
ls -l apkwork/lib/armeabi-v7a/libfifa.so 2>/dev/null
python3 patch_so2.py apkwork/lib/armeabi-v7a/libfifa.so libfifa_patched.so > patchdoc.txt 2>&1 || echo PATCH_FAIL
cat patchdoc.txt
note "PATCH=$(grep -c AFTER patchdoc.txt)"
echo "=== prep data ==="
mkdir -p obb_only data_only
tar -xf pack.tar -C obb_only obb || true
tar -xf pack.tar -C data_only data || true
python3 copy_nav2.py obb_only/obb/main.13.com.ea.gp.fifaworld.obb data_only > navcopy.txt 2>&1 || true
python3 patch_navs.py data_only > navpatch.txt 2>&1 || true
PD=data_only/data/data/ux/flows/mainflow/gamemodes/fut/pregame
MD=data_only/data/data/ux/flows/mainflow/gamemodes/pregame/matchmaking
{ echo "=== pregame dir"; ls -la "$PD" 2>&1 | head -30; echo "=== matchmaking dir"; ls -la "$MD" 2>&1 | head -20; echo "=== p2p"; ls -la data_only/data/data/ux/flows/mainflow/gamemodes/pregame/p2pexchange/ 2>&1 | head -20; } > dirlist.txt 2>&1 || true
cat dirlist.txt
cat data_only/data/data/ux/flows/mainflow/gamemodes/pregame/p2pexchange/p2pexchange.nav > p2p_nav.txt 2>/dev/null || true
python3 inject_markers.py "$PD" > markers.txt 2>&1 || true
python3 inject_markers.py "$MD" >> markers.txt 2>&1 || true
cat markers.txt

cat navpatch.txt
cat data_only/data/data/ux/flows/mainflow/gamemodes/pregame/matchmaking/matchmaking.nav > mm_nav.txt 2>/dev/null || true
cat data_only/data/data/ux/flows/mainflow/gamemodes/fut/pregame/pregame.nav > pre_nav.txt 2>/dev/null || true
cat data_only/data/data/ux/flows/mainflow/gamemodes/QuickMatch/QuickMatch.nav > qm_nav.txt 2>/dev/null || true
MF=data_only/data/data/ux/flows/mainflow/MainFlow.lua
echo NOINJECT > dipin.txt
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
DIRECTIP_ADDR=10.0.2.2
DIRECTIP_PORT=3600
DIRECTIP_HOST=1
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
echo "=== install original apk ==="
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 400 adb install -r app.apk 2>&1 | tail -2
timeout 60 adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
timeout 60 adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
echo "=== patch installed lib in place ==="
timeout 60 adb shell "find /data/app -name '*.so' 2>/dev/null | head -20" > so_list.txt || true
cat so_list.txt
unzip -lv app.apk 2>/dev/null | grep -i libfifa > apk_lib.txt || true
cat apk_lib.txt
LIB=$(timeout 60 adb shell "find /data/app -name libfifa.so 2>/dev/null | head -1" | tr -d '\r')
echo "LIB=$LIB"
note "LIB=$LIB"
timeout 120 adb push libfifa_patched.so /data/local/tmp/libfifa.so || true
timeout 60 adb shell "cat /data/local/tmp/libfifa.so > $LIB" || echo COPY_FAIL
timeout 60 adb shell "chmod 644 $LIB" || true
timeout 60 adb shell "md5sum $LIB" > libmd5.txt 2>&1 || true
cat libmd5.txt
note "LIBMD5=$(cat libmd5.txt | tr -d '\n' | cut -c1-80)"
echo "=== run ==="
timeout 60 adb logcat -c || true
cat > l3600.py <<'PYSRV'
import socket, select, time
ports = [3600, 3659, 25200, 42230]
socks = []
for p in ports:
    try:
        s = socket.socket()
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        s.bind(('0.0.0.0', p))
        s.listen(5)
        socks.append(s)
    except Exception as e:
        open('nc3600.txt', 'a').write('bind_fail %d %s\n' % (p, e))
out = open('nc3600.txt', 'a', buffering=1)
out.write('listening on %s\n' % ports)
end = time.time() + 460
while time.time() < end:
    try:
        r, _, _ = select.select(socks, [], [], 1.0)
    except Exception:
        break
    for s in r:
        try:
            c, a = s.accept()
        except Exception:
            continue
        out.write('CONNECT from %s on %s\n' % (str(a), s.getsockname()))
        c.settimeout(4)
        try:
            out.write('DATA %r\n' % c.recv(400))
        except Exception as e:
            out.write('recv_err %s\n' % e)
        c.close()
out.write('done\n')
PYSRV
nohup python3 l3600.py > /dev/null 2>&1 &
sleep 2
cat nc3600.txt 2>/dev/null || true
timeout 60 adb shell am start -n com.ea.gp.fifaworld/.fifa || true
shot(){ timeout 120 adb exec-out screencap -p > shot$1.png || true; }
timeout 30 adb shell "nohup screenrecord --time-limit 210 --bit-rate 1200000 --size 640x320 /sdcard/rec.mp4 >/dev/null 2>&1 &" || true
sleep 40
shot 0
timeout 120 adb shell input tap 320 232 || true
sleep 8
timeout 120 adb shell input tap 337 220 || true
sleep 10
timeout 120 adb shell input tap 208 138 || true
sleep 2
timeout 120 adb shell input tap 320 271 || true
sleep 10
shot 1
timeout 120 adb shell input tap 250 103 || true
sleep 8
shot 2
timeout 120 adb shell input tap 320 248 || true
sleep 3
timeout 120 adb shell input tap 320 248 || true
sleep 3
timeout 120 adb shell input tap 320 248 || true
sleep 5
shot 3
timeout 120 adb shell input tap 150 305 || true
sleep 5
shot 4
sleep 10
shot 5
sleep 12
shot 6
sleep 15
shot 7
timeout 60 adb shell 'netstat -anp 2>/dev/null | grep -E "fifaworld|3600"' > net1.txt 2>/dev/null || true
timeout 60 adb shell 'netstat -anp 2>/dev/null | grep -E "fifaworld|3600"' > net2.txt 2>/dev/null || true
timeout 120 adb pull /sdcard/rec.mp4 rec.mp4 >/dev/null 2>&1 || true
ls -la rec.mp4 || true
timeout 60 adb shell pidof com.ea.gp.fifaworld > pid1.txt || true
note "PID=$(cat pid1.txt)"
timeout 120 adb logcat -d > log.txt 2>/dev/null || true
grep -i -E "making connection|Direct IP|DIRECTIP|console|PrivateMatch|PeerConnection" log.txt | tail -40 > dip3.txt || true
note "LOGHITS=$(tr '\n' '|' < dip3.txt | cut -c1-400)"
git config user.email "ci@local"; git config user.name "ci"
echo "=== data dirs ==="
{ timeout 60 adb shell 'ls -la /sdcard/Android/data/com.ea.gp.fifaworld/ 2>&1 | head -30'; timeout 60 adb shell 'ls -la /sdcard/Android/data/com.ea.gp.fifaworld/files/ 2>&1 | head -30'; timeout 60 adb shell 'ls -la /data/data/com.ea.gp.fifaworld/files/ 2>&1 | head -30'; } > dlog_list.txt 2>&1 || true
cat dlog_list.txt
: > glog.txt
timeout 60 adb shell 'ls -la /sdcard/Android/data/com.ea.gp.fifaworld/logs/ 2>&1' >> dlog_list.txt || true
timeout 60 adb shell 'ls -la /sdcard/Android/data/com.ea.gp.fifaworld/files/ 2>&1' >> dlog_list.txt || true
for f in $(timeout 60 adb shell 'ls /sdcard/Android/data/com.ea.gp.fifaworld/logs/ 2>/dev/null' | tr -d '\r'); do
  f="/sdcard/Android/data/com.ea.gp.fifaworld/logs/$f"
  echo "===== $f" >> glog.txt
  timeout 60 adb shell "cat '$f'" >> glog.txt 2>&1 || true
done
for f in $(timeout 60 adb shell 'find /sdcard/Android/data/com.ea.gp.fifaworld /data/data/com.ea.gp.fifaworld -maxdepth 3 -name "*.log" 2>/dev/null' | tr -d '\r'); do
  echo "===== $f" >> glog.txt
  timeout 60 adb shell "cat '$f'" >> glog.txt 2>&1 || true
done
grep -i -E "DIP10|console|directip|unknown|command" glog.txt | tail -60 > glog_hits.txt || true
cat glog_hits.txt
timeout 60 adb shell 'cat /sdcard/Android/data/com.ea.gp.fifaworld/files/Settings* 2>/dev/null | head -c 3000' > settings_head.txt || true
timeout 60 adb shell 'cat /sdcard/Android/data/com.ea.gp.fifaworld/user.ini' > userini.txt || true
git add -A rec.mp4 markers.txt dirlist.txt p2p_nav.txt navpatch.txt mm_nav.txt pre_nav.txt qm_nav.txt settings_head.txt userini.txt nc3600.txt l3600.py shot*.png glog.txt glog_hits.txt dlog_list.txt so_list.txt apk_lib.txt net1.txt net2.txt log.txt dip3.txt pid1.txt navcopy.txt dipin.txt patchdoc.txt libmd5.txt 2>/dev/null
git commit -q -m "shots" && git push -q origin HEAD:main && echo PUSHED || echo PUSH_FAIL
echo "--- notes ---"; cat $NOTE
exit 0
