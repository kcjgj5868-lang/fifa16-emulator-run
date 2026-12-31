#!/bin/bash
set -u
NOTE=/tmp/probe.txt
: > $NOTE
note(){ echo "$1" >> $NOTE; }

echo "=== abi ==="
timeout 120 adb root || true
timeout 120 adb wait-for-device
timeout 120 adb shell getprop ro.product.cpu.abilist | tr -d '\r' | tee abilist.txt
note "ABI=$(cat abilist.txt | tr -d '\r')"
timeout 120 adb shell setenforce 0 || true

echo "=== unpack ==="
mkdir -p obb_only data_only
tar -xf pack.tar -C obb_only obb || true
tar -xf pack.tar -C data_only data || true
OBBF=$(ls obb_only/obb/*.obb | head -1)
note "OBB=$(basename "$OBBF")"

timeout 120 adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
timeout 400 adb push "$OBBF" /sdcard/Android/obb/com.ea.gp.fifaworld/main.13.com.ea.gp.fifaworld.obb || true
timeout 300 adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
rm -rf obb_only data_only

cat > user_probe.ini <<'INI'
SKIP_FE=1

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
ENABLED_CHANNELS="Default|VictoryClient|OnlineFlow|FeFlow|FUT|Audio|Online|Gameplay|DirtySock|EAStore|FE|File"

[SKIP_FE_PLAYNOW]
ENABLED=1
SKIP_NIS=1
SKIP_MAINMENU=1
HOME_TEAM=241
AWAY_TEAM=243
USER_SIDE=0
INI
for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini ; do
  timeout 120 adb shell mkdir -p "$(dirname "$p")" || true
  timeout 300 adb push user_probe.ini "$p" || true
done
for f in platform.ini product.ini ; do timeout 300 adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
timeout 120 adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true

echo "=== install original apk (no patch) ==="
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 300 adb install -r app.apk 2>&1 | tee install.txt
grep -q Success install.txt && note "INSTALL=OK" || note "INSTALL=FAIL"
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true

echo "=== launch ==="
timeout 120 adb logcat -c || true
timeout 120 adb shell am start -n com.ea.gp.fifaworld/.fifa 2>&1 | tr -d '\r' | head -3
sleep 20
note "PID20=$(timeout 60 adb shell pidof com.ea.gp.fifaworld | tr -d '\r')"
sleep 25
note "PID45=$(timeout 60 adb shell pidof com.ea.gp.fifaworld | tr -d '\r')"
sleep 45
note "PID90=$(timeout 60 adb shell pidof com.ea.gp.fifaworld | tr -d '\r')"
timeout 120 adb exec-out screencap > shot.raw || true
ls -l shot.raw

timeout 120 adb logcat -d 2>/dev/null | grep -aE "Fatal signal|SIGSEGV|StartMenuMusic|SystemMenuMusic" | tail -8 | cut -c1-140 > sig.txt || true
timeout 120 adb logcat -d 2>/dev/null | grep -aE "wrap_printf|wrap_puts" | tail -4 | cut -c1-140 > eng.txt || true

echo "--- notes ---"; cat $NOTE
echo "--- sig ---"; cat sig.txt
echo "--- eng ---"; cat eng.txt

python3 - <<'PYOUT'
import base64, os, struct, zlib
def rd(f, n):
    return open(f).read().strip().replace('|','/').replace('\n',' ; ')[:n] if os.path.exists(f) else ''
notes = [l for l in open('/tmp/probe.txt').read().strip().split('\n') if l]
key = []
for l in notes:
    for tok in l.split(' '):
        if tok.startswith(('PID20=','PID45=','PID90=','INSTALL=','ABI=')):
            key.append(tok)
sig = rd('sig.txt', 420)
eng = rd('eng.txt', 240)
print('::notice title=SUMMARY::%s' % (' '.join(key) + ' || SIG=' + sig + ' || ENG=' + eng)[:900])
try:
    d = open('shot.raw','rb').read()
    w,h,f = struct.unpack('<3I', d[:12]); pix = d[12:]
    TW = 70; sc = max(1, w//TW); rows=[]
    for y in range(0,h,sc):
        base=y*w; row=bytearray()
        for x in range(0,w,sc):
            o=(base+x)*4; row += pix[o:o+3]
        rows.append(b'\x00'+bytes(row))
    raw=b''.join(rows)
    def ch(t,data): return struct.pack('>I',len(data))+t+data+struct.pack('>I',zlib.crc32(t+data)&0xffffffff)
    png=b'\x89PNG\r\n\x1a\n'+ch(b'IHDR',struct.pack('>IIBBBBB',(len(rows[0])-1)//3,len(rows),8,2,0,0,0))+ch(b'IDAT',zlib.compress(raw,9))+ch(b'IEND',b'')
    b=base64.b64encode(png).decode()
    print('PNG_LEN=%d B64_LEN=%d' % (len(png),len(b)))
    step=3200
    for i in range(0,min(len(b),12*step),step):
        print('::notice title=IMG%d::%s' % (i//step+1, b[i:i+step]))
except Exception as e:
    print('::notice title=SHOT_ERR::%s' % e)
PYOUT
exit 0
