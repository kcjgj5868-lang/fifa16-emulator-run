#!/bin/bash
# API 28 x86: directip probe v2 - enable the console via ONLINE/CONSOLE and prove which user.ini is read.
set -u

FAIL=0
fail() { echo "FAIL: $*"; FAIL=1; }

echo "=== abilist ==="
adb shell getprop ro.product.cpu.abilist | tr -d '\r' | tee abilist.txt
adb shell getprop ro.build.version.sdk | tr -d '\r' | tee sdk.txt || true
adb shell wm size | tr -d '\r' | tee wmsize.txt || true
if ! grep -q 'armeabi-v7a' abilist.txt; then echo "=== SKIP: armeabi-v7a missing ==="; exit 0; fi

echo "=== root ==="
adb root || true
adb wait-for-device
adb shell setenforce 0 || true
echo "getenforce: $(adb shell getenforce | tr -d '\r') whoami: $(adb shell whoami | tr -d '\r')"
adb shell df -h /data /sdcard | tee df_emu.txt

echo "=== push obb ==="
adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
mkdir -p obb_only
tar -xf pack.tar -C obb_only obb || true
adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
rm -rf obb_only
adb shell ls -l /sdcard/Android/obb/com.ea.gp.fifaworld | tee obb_list.txt || true

echo "=== push data ==="
FREE_KB=$(adb shell df -k /data | tr -d '\r' | tail -n 1 | awk '{print $4}')
DATA_BYTES=$(tar -tvf pack.tar | awk '$6 ~ /^data\// {s+=$3} END {print s+0}')
echo "free_kb_after_obb=$FREE_KB data_bytes=$DATA_BYTES"
mkdir -p data_only
tar -xf pack.tar -C data_only data || true
echo "=== inject console probe into the pushed copy only ==="
cat > inject_probe.py <<'INJ'
p = 'data_only/data/data/ux/flows/mainflow/gamemodes/Data/NativePlayerPreview.lua'
s = open(p, encoding='utf-8', errors='ignore').read()
old = '        print("[PC3D][LUA] DebugConsoleService acquired for slot " .. tostring(o.slot))'
add = """
        if not NativePlayerPreview._probed then
            NativePlayerPreview._probed = true
            print("[PROBE] service acquired; issuing directip")
            pcall(function() svc:ExecCommand("DIRECTIP_HOST 10.0.2.2") end)
            pcall(function() svc:ExecCommand("DIRECTIP_PORT 25200") end)
            local okE, res = pcall(function() return svc:ExecCommand("directip client") end)
            print("[PROBE] directip client -> ok=" .. tostring(okE) .. " res=" .. tostring(res))
            local okC, res2 = pcall(function() return svc:ExecCommand("directip") end)
            print("[PROBE] directip bare -> ok=" .. tostring(okC) .. " res=" .. tostring(res2))
        end"""
assert old in s, 'anchor not found'
s = s.replace(old, old + add, 1)
open(p, 'w', encoding='utf-8').write(s)
print('probe injected, new size', len(s))
INJ
python3 inject_probe.py || true
adb shell "grep -c PROBE /sdcard/Android/data/com.ea.gp.fifaworld/data/data/ux/flows/mainflow/gamemodes/Data/NativePlayerPreview.lua" || true
adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
adb shell "grep -c PROBE /sdcard/Android/data/com.ea.gp.fifaworld/data/ux/flows/mainflow/gamemodes/Data/NativePlayerPreview.lua" | tee probe_injected.txt || true
rm -rf data_only

echo "=== user.ini (modified copy, original untouched) ==="
sed -e 's|^SERVERS=.*|SERVERS=10.0.2.2|' \
    -e 's|^SERVERPORT=.*|SERVERPORT=25200|' \
    -e 's|^CONNECTION_TIMEOUT=.*|CONNECTION_TIMEOUT=5|' \
    -e 's|^FILEONLY_CHANNELS=.*|FILEONLY_CHANNELS=""|' \
    user.ini > user_directip.ini
sed -i '/^\[ONLINE\]/a CONSOLE=1\nLOGGING=1\nSCREENDEBUG=1' user_directip.ini
echo "--- user_directip.ini ---"
cat user_directip.ini
for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini /data/user/0/com.ea.gp.fifaworld/files/user.ini /data/user/0/com.ea.gp.fifaworld/user.ini ; do
  adb shell mkdir -p "$(dirname "$p")" || true
  adb push user_directip.ini "$p" || true
done
for f in platform.ini product.ini ; do adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true

echo "=== startupconsole.txt candidates ==="
printf 'showconsole\nDIRECTIP_HOST 10.0.2.2\nDIRECTIP_PORT 25200\ndirectip client\n' > sc_docs.txt
printf 'DIRECTIP_HOST 10.0.2.2\nDIRECTIP_PORT 25200\ndirectip client\n' > sc_net.txt
adb shell mkdir -p /sdcard/Documents /sdcard/Android/data/com.ea.gp.fifaworld/files || true
adb push sc_docs.txt /sdcard/Documents/startupconsole.txt || true
adb push sc_net.txt /sdcard/Android/data/com.ea.gp.fifaworld/files/startupconsole.txt || true
adb push sc_net.txt /sdcard/Android/data/com.ea.gp.fifaworld/startupconsole.txt || true
adb push sc_net.txt /data/local/tmp/startupconsole.txt || true
adb shell mkdir -p /data/data/com.ea.gp.fifaworld/files || true
adb push sc_docs.txt /data/data/com.ea.gp.fifaworld/files/startupconsole.txt || true
adb shell "ls -l /sdcard/Documents/ /sdcard/Android/data/com.ea.gp.fifaworld/ /sdcard/Android/data/com.ea.gp.fifaworld/files/" | tee sc_listing.txt || true

echo "=== install ==="
adb install -r app.apk 2>&1 | tee install.txt
if grep -q 'Success' install.txt; then echo "INSTALL=SUCCESS"; else echo "INSTALL=FAILED"; fail "install failed"; fi
adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true

echo "=== listener on 25200 ==="
cat > listener.py <<'PY'
import socket, threading, time
LOG = open('/tmp/listener.log', 'w')
def log(m):
    LOG.write("%s %s\n" % (time.strftime("%H:%M:%S"), m)); LOG.flush()
def udp():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind(('0.0.0.0', 25200)); s.settimeout(200)
    log("UDP listening on 0.0.0.0:25200")
    while True:
        try:
            d, a = s.recvfrom(8192)
        except socket.timeout:
            log("UDP timeout, closing"); break
        except Exception as e:
            log("UDP error %s" % e); break
        log("UDP from %s:%d len=%d hex=%s" % (a[0], a[1], len(d), d[:96].hex()))
def tcp():
    s = socket.socket()
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind(('0.0.0.0', 25200)); s.listen(5); s.settimeout(200)
    log("TCP listening on 0.0.0.0:25200")
    while True:
        try:
            c, a = s.accept()
        except socket.timeout:
            log("TCP timeout, closing"); break
        except Exception as e:
            log("TCP error %s" % e); break
        log("TCP CONNECT from %s:%d" % (a[0], a[1]))
        try:
            c.settimeout(20)
            d = c.recv(4096)
            log("TCP data len=%d hex=%s" % (len(d), d[:96].hex()))
        except Exception as e:
            log("TCP recv error %s" % e)
        c.close()
t1 = threading.Thread(target=udp); t2 = threading.Thread(target=tcp)
t1.start(); t2.start(); t1.join(); t2.join()
PY
python3 listener.py &
LPID=$!
sleep 3
cat /tmp/listener.log || true

echo "=== run ==="
adb logcat -c || true
timeout 300 adb logcat -v time > logcat.txt &
LOGPID=$!
adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 3
adb shell pidof com.ea.gp.fifaworld > pid.txt || true
echo "pid: $(cat pid.txt)"

sleep 24
adb exec-out screencap -p > s1.png || true
adb exec-out screencap > s1.raw || true
W=$(python3 -c "import struct;d=open('s1.raw','rb').read(16);print(struct.unpack('<I',d[0:4])[0])" 2>/dev/null || echo 0)
H=$(python3 -c "import struct;d=open('s1.raw','rb').read(16);print(struct.unpack('<I',d[4:8])[0])" 2>/dev/null || echo 0)
if [ "${W:-0}" -lt 100 ] || [ "${H:-0}" -lt 100 ]; then
  W=$(adb shell wm size | tr -d '\r' | sed 's/.*: //' | cut -dx -f1)
  H=$(adb shell wm size | tr -d '\r' | sed 's/.*: //' | cut -dx -f2)
fi
echo "screen=${W}x${H} (from screenshot)"
echo "s1 taken"
shot=1
shot_take() {
  shot=$((shot+1))
  adb exec-out screencap -p > "s${shot}.png" || true
  adb exec-out screencap > "s${shot}.raw" || true
  echo "s${shot} taken ($1)"
}
diff_bytes() { cmp -l "$1" "$2" 2>/dev/null | wc -l; }
tap_try() {
  local label="$1" X="$2" Y="$3" prev="s${shot}.raw" n
  echo "tap $label at $X,$Y"
  adb shell input tap "$X" "$Y" || true
  sleep 12
  shot_take "$label"
  n=$(diff_bytes "$prev" "s${shot}.raw")
  echo "DIFF_BYTES after $label = $n"
  if [ "${n:-0}" -lt 40960 ]; then echo "SCREEN_UNCHANGED after $label"; return 1; fi
  echo "SCREEN_CHANGED after $label"; return 0
}
if ! tap_try start $(( W * 50 / 100 )) $(( H * 71 / 100 )); then
  tap_try center $(( W / 2 )) $(( H / 2 )) || true
fi
if ! tap_try agree $(( W * 50 / 100 )) $(( H * 86 / 100 )); then
  adb shell input swipe $(( W * 72 / 100 )) $(( H * 55 / 100 )) $(( W * 72 / 100 )) $(( H * 35 / 100 )) 400 || true
  sleep 2
  tap_try agree2 $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
fi
sleep 10
tap_try menu_quick $(( W * 43 / 100 )) $(( H * 30 / 100 )) || true
sleep 10
# team select screen: "Selecionar" sits at the bottom centre
tap_try select_teams $(( W * 50 / 100 )) $(( H * 94 / 100 )) || \
tap_try select_teams2 $(( W * 50 / 100 )) $(( H * 90 / 100 )) || true
sleep 12
tap_try step_center $(( W / 2 )) $(( H / 2 )) || true
sleep 10
tap_try step_bottom $(( W / 2 )) $(( H * 90 / 100 )) || true
sleep 10
tap_try step_right $(( W * 75 / 100 )) $(( H * 50 / 100 )) || true
sleep 20
shot_take final
adb shell pidof com.ea.gp.fifaworld > alive.txt || true
echo "alive: $(cat alive.txt)"

echo "=== listener log ==="
cat /tmp/listener.log | tee listener.log || true
kill $LPID 2>/dev/null || true
kill $LOGPID 2>/dev/null || true
adb logcat -d -v time > logcat_dump.txt || true

echo "=== PROBE / PC3D greps ==="
grep -i -E 'PROBE|PC3D|DebugConsole|no game connection|ExecCommand' logcat.txt logcat_dump.txt | head -80 | tee probe.txt || true
cat probe.txt || true

echo "=== directip / online greps ==="
grep -i -E 'directip|Direct IP|making connection|DEMANGLER|Going Online|no game connection|FifaOnline|startupconsole|console command|BypassMsgDispatcher' logcat.txt logcat_dump.txt | head -80 | tee directip.txt || true
cat directip.txt || true

echo "=== game log file ==="
adb shell "ls -l /sdcard/Android/data/com.ea.gp.fifaworld/logs" | tee logsdir.txt || true
for f in $(adb shell "find /sdcard/Android/data/com.ea.gp.fifaworld/logs -type f" 2>/dev/null | tr -d '\r'); do
  echo "----- FILE $f -----"
  adb shell "head -200 '$f'" 2>&1 | head -200
done

echo "=== startupconsole still in place ==="
adb shell "ls -l /sdcard/Documents/startupconsole.txt" || true

echo "=== ini + engine lines ==="
grep -i -E 'IniLoad|Aardvark|wrap_|console|startup' logcat.txt | head -60 | tee ini.txt || true
cat ini.txt || true

echo "=== SUMMARY ==="
echo "SDK=$(cat sdk.txt 2>/dev/null)"
echo "INSTALL=$(grep -o 'Success' install.txt | head -1)"
echo "PID=$(cat pid.txt 2>/dev/null)"
echo "ALIVE=$(cat alive.txt 2>/dev/null)"
echo "INI=$(grep -o 'user.ini nKeys\[[0-9]*\]' logcat.txt | head -1)"
echo "LISTENER=$(wc -l < /tmp/listener.log 2>/dev/null)"
echo "LISTENER_HITS=$(grep -c -i 'CONNECT\|data len\|UDP from' /tmp/listener.log 2>/dev/null)"
echo "DIRECTIP_HITS=$(wc -l < directip.txt 2>/dev/null)"
echo "NKEYS=$(grep -o 'user.ini nKeys\[[0-9]*\]' ini.txt | head -1)"
echo "PROBE_HITS=$(wc -l < probe.txt 2>/dev/null)"
echo "LOGS=$(cat logsdir.txt 2>/dev/null | tr '\n' ' ' | head -c 200)"
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit "$FAIL"
