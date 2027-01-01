#!/bin/bash
set -u
NOTE=/tmp/probe6.txt
: > $NOTE
note(){ echo "$1" >> $NOTE; }

echo "=== devices ==="
adb devices
note "DEVICES=$(adb devices | tr '\n' ' ')"

HOSTIP=$(hostname -I | awk '{print $1}')
note "HOSTIP=$HOSTIP"
echo "=== patch cave into libfifa.so (APK only) ==="
rm -rf apklib; mkdir -p apklib
unzip -o -q app.apk 'lib/armeabi-v7a/libfifa.so' -d apklib && note "UNZIP=OK" || note "UNZIP=FAIL"
HOSTIP=$HOSTIP python3 - <<'PY'
import struct
p='apklib/lib/armeabi-v7a/libfifa.so'
d=bytearray(open(p,'rb').read())
STUB=bytearray(bytes.fromhex('f14f2de90200a0e30110a0e30020a0e330c09fe50cc08fe03cff2fe10040a0e124109fe501108fe00400a0e11020a0e318c09fe50cc08fe03cff2fe1f14fbde80c109fe5e4ffffea04c0efff2c00000038c0efffb4af5e02020062710a0002020000000000000000'))
import os, socket as sk
ip = os.environ.get('HOSTIP','10.0.2.2')
STUB[92:96]=sk.inet_aton(ip)
STUB=bytes(STUB)
B=0x267794; ENTRY=0x26776c
d[B:B+len(STUB)]=STUB
br=0xEA000000 | (((B-(ENTRY+8))>>2)&0xFFFFFF)
d[ENTRY:ENTRY+4]=struct.pack('<I',br)
open(p,'wb').write(bytes(d))
print('entry_branch=0x%08X' % br)
PY
rm -rf apkpatch; mkdir -p apkpatch
unzip -o -q app.apk -d apkpatch
cp apklib/lib/armeabi-v7a/libfifa.so apkpatch/lib/armeabi-v7a/libfifa.so
( cd apkpatch && zip -q -r -X ../app_patched.apk . )
[ -f ~/.android/debug.keystore ] || keytool -genkey -v -keystore ~/.android/debug.keystore -storepass android -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
APKSIGNER=$(ls $ANDROID_HOME/build-tools/*/apksigner 2>/dev/null | tail -1)
ZIPALIGN=$(ls $ANDROID_HOME/build-tools/*/zipalign 2>/dev/null | tail -1)
[ -n "$ZIPALIGN" ] && $ZIPALIGN -f -p 4 app_patched.apk app_aligned.apk >/dev/null 2>&1 && mv app_aligned.apk app_patched.apk
[ -n "$APKSIGNER" ] && $APKSIGNER sign --ks ~/.android/debug.keystore --ks-pass pass:android --key-pass pass:android app_patched.apk 2>&1 | tail -1
note "APK_BUILT=app_patched.apk"

echo "=== start second emulator ==="
echo no | $ANDROID_HOME/cmdline-tools/latest/bin/avdmanager create avd -n b28 -k "system-images;android-28;google_apis;x86" --force 2>&1 | tail -2
nohup $ANDROID_HOME/emulator/emulator -avd b28 -port 5556 -no-window -no-snapshot -no-audio -no-boot-anim -gpu swiftshader_indirect -memory 4096 -partition-size 12288 > emu2.log 2>&1 &
for i in $(seq 1 90); do
  b=$(adb -s emulator-5556 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
  [ "$b" = "1" ] && break
  sleep 5
done
note "B_BOOT=$(adb -s emulator-5556 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')"
adb devices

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

mkdir -p obb_only data_only
tar -xf pack.tar -C obb_only obb || true
tar -xf pack.tar -C data_only data || true

prep(){
  local S=$1
  timeout 120 adb -s $S root >/dev/null 2>&1 || true
  timeout 120 adb -s $S wait-for-device
  timeout 60 adb -s $S shell setenforce 0 || true
  timeout 60 adb -s $S shell input keyevent 82 || true
  timeout 60 adb -s $S shell wm dismiss-keyguard || true
  timeout 60 adb -s $S shell input swipe 540 1700 540 300 150 || true
  timeout 60 adb -s $S shell svc power stayon true || true
  timeout 60 adb -s $S shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
  timeout 400 adb -s $S push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
  timeout 300 adb -s $S push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
  for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini ; do
    timeout 60 adb -s $S shell mkdir -p "$(dirname "$p")" || true
    timeout 120 adb -s $S push user_sel.ini "$p" || true
  done
  for f in platform.ini product.ini ; do timeout 120 adb -s $S push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
  timeout 60 adb -s $S shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true
  timeout 120 adb -s $S uninstall com.ea.gp.fifaworld || true
  timeout 300 adb -s $S install -r app_patched.apk 2>&1 | tail -1
  timeout 60 adb -s $S shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
  timeout 60 adb -s $S shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
}
echo "=== prep A ==="; prep emulator-5554; note "A_PREP=done"
echo "=== prep B ==="; prep emulator-5556; note "B_PREP=done"

echo "=== host listener on 25201 ==="
python3 - <<'PY2' > listener.log 2>&1 &
import socket,time
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
s.bind(('0.0.0.0',25201)); s.listen(8); s.settimeout(260)
t0=time.time()
while time.time()-t0 < 250:
    try:
        c,a=s.accept(); print('ACCEPT %s at +%.1fs' % (a, time.time()-t0), flush=True); c.close()
    except Exception as e:
        print('ACCEPT_TIMEOUT %s' % e, flush=True); break
PY2
LPID=$!
sleep 2
echo "=== connectivity test from B to host ==="
timeout 30 adb -s emulator-5556 shell "echo hi | toybox nc -w 3 $HOSTIP 25201" 2>&1 | tr -d '\r' | tee conntest.txt || true
sleep 2
cat listener.log >> $NOTE || true
echo "=== launch both ==="
timeout 60 adb -s emulator-5554 logcat -G 16M || true
timeout 60 adb -s emulator-5556 logcat -G 16M || true
timeout 60 adb -s emulator-5554 logcat -c || true
timeout 60 adb -s emulator-5556 logcat -c || true
timeout 60 adb -s emulator-5554 shell am start -n com.ea.gp.fifaworld/.fifa || true
timeout 60 adb -s emulator-5556 shell am start -n com.ea.gp.fifaworld/.fifa || true

snap(){
  local S=$1; local L=$2; local T=$3
  local pid
  pid=$(timeout 30 adb -s $S shell pidof com.ea.gp.fifaworld | tr -d '\r')
  local fo
  fo=$(timeout 30 adb -s $S shell "dumpsys window 2>/dev/null | grep -m1 mCurrentFocus" | tr -d '\r' | sed 's/  */ /g')
  note "${L}T${T}|pid=$pid|focus=$fo"
}
sleep 25
snap emulator-5554 A 25
snap emulator-5556 B 25
sleep 20
snap emulator-5554 A 45
snap emulator-5556 B 45

# taps both (old sequence)
tapall(){
  local S=$1; local W=640; local H=320
  timeout 30 adb -s $S shell input tap $(( W * 50 / 100 )) $(( H * 71 / 100 )) || true
  sleep 14
  timeout 30 adb -s $S shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
  sleep 12
  timeout 30 adb -s $S shell input swipe $(( W * 72 / 100 )) $(( H * 55 / 100 )) $(( W * 72 / 100 )) $(( H * 35 / 100 )) 400 || true
  sleep 2
  timeout 30 adb -s $S shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
  sleep 14
  timeout 30 adb -s $S shell input tap $(( W * 50 / 100 )) $(( H * 50 / 100 )) || true
  sleep 12
  timeout 30 adb -s $S shell input tap $(( W * 50 / 100 )) $(( H * 90 / 100 )) || true
}
tapall emulator-5554
tapall emulator-5556
sleep 15
snap emulator-5554 A 130
snap emulator-5556 B 130

timeout 60 adb -s emulator-5554 exec-out screencap > a.raw || true
timeout 60 adb -s emulator-5556 exec-out screencap > b.raw || true

echo "=== listener log ==="
cat listener.log

timeout 60 adb -s emulator-5554 logcat -d 2>/dev/null | grep -aE "Fatal signal|SIGSEGV|StartHalf" | tail -4 | cut -c1-160 > sig_a.txt || true
timeout 60 adb -s emulator-5556 logcat -d 2>/dev/null | grep -aE "Fatal signal|SIGSEGV|StartHalf" | tail -4 | cut -c1-160 > sig_b.txt || true
echo "--- notes ---"; cat $NOTE
echo "--- sigA ---"; cat sig_a.txt; echo "--- sigB ---"; cat sig_b.txt

python3 - <<'PYOUT'
import base64, os, struct, zlib
notes = [l for l in open('/tmp/probe6.txt').read().strip().split('\n') if l]
print('::notice title=SUMMARY::%s' % (' || '.join(notes))[:900])
for name in ('a','b'):
    try:
        d = open(name+'.raw','rb').read()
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
        step=3200
        for i in range(0,min(len(b),8*step),step):
            print('::notice title=%sIMG%d::%s' % (name.upper(), i//step+1, b[i:i+step]))
    except Exception as e:
        print('::notice title=SHOT_ERR_%s::%s' % (name, e))
PYOUT
exit 0
