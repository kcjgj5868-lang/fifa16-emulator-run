#!/bin/bash
set -u
FAIL=0
echo "=== abilist ==="
timeout 120 adb shell getprop ro.product.cpu.abilist | tr -d '\r' | tee abilist.txt
grep -q armeabi-v7a abilist.txt || { echo SKIP; exit 0; }
timeout 120 adb root || true
timeout 120 adb wait-for-device
timeout 120 adb shell setenforce 0 || true
echo "=== push data ==="
timeout 120 adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
mkdir -p obb_only data_only
tar -xf pack.tar -C obb_only obb || true
timeout 300 adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
tar -xf pack.tar -C data_only data || true
timeout 300 adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
rm -rf obb_only data_only
cat > user_marker.ini <<'INI'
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
  timeout 300 adb push user_marker.ini "$p" || true
done
for f in platform.ini product.ini ; do timeout 300 adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
timeout 120 adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true
echo "=== install ==="
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 300 adb install -r app.apk 2>&1 | tee install.txt
grep -q Success install.txt && echo INSTALL=SUCCESS || { echo INSTALL=FAILED; FAIL=1; }
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
echo "=== patch libfifa ==="
rm -rf apklib; mkdir -p apklib
unzip -o -q app.apk 'lib/armeabi-v7a/libfifa.so' -d apklib || echo "UNZIP_FAIL"
ls -l apklib/lib/armeabi-v7a/libfifa.so || true
python3 - <<'PY'
import struct,sys
p='apklib/lib/armeabi-v7a/libfifa.so'
d=bytearray(open(p,'rb').read())
A=0x19f3a8c; C=0x1f1f1c8
print('orig@A', d[A:A+4].hex())
bl=0xEB000000 | (((C-(A+8))>>2)&0xFFFFFF)
d[A:A+4]=struct.pack('<I',bl)
cave=struct.pack('<I',0xE28F1000)+struct.pack('<I',0xE12FFF1E)+bytes([2,0,0x70,0x62,10,0,2,2,0,0,0,0,0,0,0,0])
d[C:C+24]=cave
open(p,'wb').write(bytes(d))
print('patched bl=0x%08X at 0x%x, cave at 0x%x' % (bl,A,C))
PY
LIBPATH=$(timeout 120 adb shell "ls /data/app/*/com.ea.gp.fifaworld*/lib/arm/libfifa.so 2>/dev/null" | tr -d '\r' | head -1)
echo "LIBPATH=$LIBPATH"
timeout 120 adb shell "mount -o rw,remount /data 2>/dev/null" || true
timeout 120 adb remount || true
if [ -n "$LIBPATH" ]; then
  timeout 120 adb shell "cp $LIBPATH /data/local/tmp/libfifa.orig" || true
  timeout 300 adb push apklib/lib/armeabi-v7a/libfifa.so "$LIBPATH" || echo PUSH_LIB_FAIL
  timeout 120 adb shell "chmod 644 $LIBPATH; chown root:root $LIBPATH" || true
  timeout 120 adb shell "dd if=$LIBPATH bs=1 skip=$((0x19f3a8c)) count=4 2>/dev/null | od -An -tx1" | tr -d '\r' | tee patch_verify.txt
else
  echo "NO_LIB_PATH"; FAIL=1
fi
echo "=== listener ==="
python3 - <<'PY' > listener.log 2>&1 &
import socket,binascii
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
s.bind(('0.0.0.0',25200)); s.listen(4); s.settimeout(100)
try:
    c,a=s.accept(); print('ACCEPT %s' % (a,),flush=True)
    c.settimeout(15); data=b''
    try:
        while len(data)<4096:
            b=c.recv(4096)
            if not b: break
            data+=b
            if len(data)>=64: break
    except Exception as e:
        print('RECV_TIMEOUT %s' % e,flush=True)
    print('BYTES %d' % len(data),flush=True)
    print('HEX %s' % binascii.hexlify(data[:64]).decode(),flush=True)
except Exception as e:
    print('NOACCEPT %s' % e,flush=True)
PY
sleep 2
echo "=== launch ==="
timeout 120 adb logcat -c || true
timeout 120 adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 60
timeout 180 adb exec-out screencap -p > shot.png || true
ls -l shot.png
PID=$(timeout 120 adb shell pidof com.ea.gp.fifaworld | tr -d '\r')
echo "PID=$PID"
echo "--- listener ---"
cat listener.log
grep -q ACCEPT listener.log && echo "::notice title=LISTENER::ACCEPT" || echo "::notice title=LISTENER::NOACCEPT"
awk '/^BYTES/{print "::notice title=BYTES::"$2}' listener.log
awk '/^HEX/{print "::notice title=HEX64::"$2}' listener.log
awk '/^ACCEPT/{print "::notice title=PEER::"$2}' listener.log
echo "::notice title=PATCHBYTES::$(cat patch_verify.txt 2>/dev/null | tr -s ' ')"
echo "::notice title=LIBPATH::$LIBPATH"
echo "=== netstat ==="
timeout 120 adb shell "cat /proc/net/tcp" | tr -d '\r' | head -12
echo "=== logcat grep ==="
timeout 120 adb logcat -d 2>/dev/null | grep -aiE "direct.?ip|connect|socket|victory" | tail -12
echo "=== screenshot b64 ==="
python3 - <<'PY'
import base64,os
try:
    from PIL import Image
    im=Image.open('shot.png').convert('RGB'); im.thumbnail((480,480)); im.save('shot.jpg',quality=55)
    b=base64.b64encode(open('shot.jpg','rb').read()).decode()
    print('::notice title=SHOT_B64::'+b)
except Exception as e:
    sz=os.path.getsize('shot.png') if os.path.exists('shot.png') else -1
    print('::notice title=SHOT_ERR::%s size=%d' % (e,sz))
PY
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
echo "::notice title=RUN_RESULT::$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit 0
