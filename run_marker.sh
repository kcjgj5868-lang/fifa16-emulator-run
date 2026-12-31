#!/bin/bash
set -u
NOTE=/tmp/notes.txt
: > $NOTE
note(){ echo "$1" >> $NOTE; }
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
echo "=== patch lib on host ==="
rm -rf apklib; mkdir -p apklib
unzip -o -q app.apk 'lib/armeabi-v7a/libfifa.so' -d apklib && note "UNZIP=OK" || note "UNZIP=FAIL"
python3 - <<'PY' | tee patch_host.txt
import struct
p='apklib/lib/armeabi-v7a/libfifa.so'
d=bytearray(open(p,'rb').read())
A=0x19f3a8c; C=0x1f1f1c8
print('orig_at_A=%s' % d[A:A+4].hex())
bl=0xEB000000 | (((C-(A+8))>>2)&0xFFFFFF)
d[A:A+4]=struct.pack('<I',bl)
d[C:C+24]=struct.pack('<I',0xE28F1000)+struct.pack('<I',0xE12FFF1E)+bytes([2,0,0x70,0x62,10,0,2,2,0,0,0,0,0,0,0,0])
open(p,'wb').write(bytes(d))
print('patched_bl=0x%08X at=0x%x cave=0x%x' % (bl,A,C))
PY
grep -q 'patched_bl' patch_host.txt && note "HOST_PATCH=OK" || note "HOST_PATCH=FAIL"
echo "=== build patched apk (always) ==="
rm -rf apkpatch; mkdir -p apkpatch
unzip -o -q app.apk -d apkpatch
cp apklib/lib/armeabi-v7a/libfifa.so apkpatch/lib/armeabi-v7a/libfifa.so
( cd apkpatch && zip -q -r -X ../app_patched.apk . )
ls -l app_patched.apk | tee apk_size.txt
[ -f ~/.android/debug.keystore ] || keytool -genkey -v -keystore ~/.android/debug.keystore -storepass android -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
APKSIGNER=$(ls $ANDROID_HOME/build-tools/*/apksigner 2>/dev/null | tail -1)
ZIPALIGN=$(ls $ANDROID_HOME/build-tools/*/zipalign 2>/dev/null | tail -1)
echo "APKSIGNER=$APKSIGNER ZIPALIGN=$ZIPALIGN"
if [ -n "$ZIPALIGN" ]; then $ZIPALIGN -f -p 4 app_patched.apk app_aligned.apk >/dev/null 2>&1 && mv app_aligned.apk app_patched.apk; fi
if [ -n "$APKSIGNER" ]; then $APKSIGNER sign --ks ~/.android/debug.keystore --ks-pass pass:android --key-pass pass:android app_patched.apk 2>&1 | tail -2; note "SIGNED=YES"; else note "SIGNED=NO"; fi
echo "=== install ==="
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 300 adb install -r app_patched.apk 2>&1 | tee install.txt
grep -q Success install.txt && { echo INSTALL=SUCCESS; note "INSTALL=PATCHED_OK"; } || { echo INSTALL=FAILED; note "INSTALL=PATCHED_FAIL"; FAIL=1; }
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
LIBPATH=$(timeout 120 adb shell "find /data/app -name libfifa.so 2>/dev/null" | tr -d '\r' | head -1)
note "LIBPATH=$LIBPATH"
if [ -n "$LIBPATH" ]; then
  timeout 120 adb shell "dd if=$LIBPATH bs=1 skip=$((0x19f3a8c)) count=4 2>/dev/null | od -An -tx1" | tr -d '\r' | tr -s ' ' > patch_verify.txt
  note "PATCHBYTES=$(cat patch_verify.txt)"
fi
echo "=== listener ==="
python3 - <<'PY' > listener.log 2>&1 &
import socket,binascii
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
s.bind(('0.0.0.0',25200)); s.listen(4); s.settimeout(170)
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
timeout 120 adb shell wm size 360x640 || true
timeout 120 adb shell wm density 160 || true
timeout 120 adb logcat -c || true
timeout 120 adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 40
timeout 180 adb exec-out screencap -p > shot_a.png || true
ls -l shot_a.png
sleep 50
timeout 180 adb exec-out screencap -p > shot.png || true
ls -l shot.png
timeout 120 adb logcat -d 2>/dev/null | grep -aiE "starthalf|direct.?ip|match|connect" | tail -8 >> /tmp/notes.txt || true
PID=$(timeout 120 adb shell pidof com.ea.gp.fifaworld | tr -d '\r')
note "PID=$PID"
cat listener.log >> $NOTE
echo "--- listener ---"; cat listener.log
echo "--- notes ---"; cat $NOTE
python3 - <<'PYOUT'
import base64,os
notes=open('/tmp/notes.txt').read().strip().split('\n')
lst=open('listener.log').read().strip().split('\n') if os.path.exists('listener.log') else ['NO_LOG']
order=[]
for l in lst:
    if l.startswith(('ACCEPT','NOACCEPT','BYTES','HEX','RECV')): order.append(l[:200])
for l in notes: order.append(l[:300])
summ=' | '.join(order)
print('::notice title=SUMMARY::%s' % summ[:900])
try:
    b=base64.b64encode(open('shot.png','rb').read()).decode()
except Exception as e:
    b=''
    print('::notice title=SHOT_ERR::%s' % e)
try:
    ba=base64.b64encode(open('shot_a.png','rb').read()).decode()
except Exception:
    ba=''
print('IMGB64LEN=%d' % len(b))
with open(os.environ.get('GITHUB_STEP_SUMMARY','/tmp/summary.md'),'a') as f:
    f.write('## NET TEST\n\n')
    f.write(summ.replace('|','/')+'\n\n')
    f.write('IMG_B64_LEN=%d IMG_A_B64_LEN=%d\n\n' % (len(b),len(ba)))
    f.write('```\n'+b+'\n```\n\n')
    f.write('```\n'+ba+'\n```\n')
PYOUT
exit 0
