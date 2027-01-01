#!/bin/bash
set -u
USERMODE=${USERMODE:-old}
NOTE=/tmp/probe5_${USERMODE}.txt
: > $NOTE
note(){ echo "$1" >> $NOTE; }

echo "=== abilist ==="
timeout 120 adb root || true
timeout 120 adb wait-for-device
timeout 120 adb shell getprop ro.product.cpu.abilist | tr -d '\r' | tee abilist.txt
note "ABI=$(cat abilist.txt | tr -d '\r')"
timeout 120 adb shell getprop ro.build.version.sdk | tr -d '\r' | tee sdk.txt
note "SDK=$(cat sdk.txt | tr -d '\r')"
timeout 120 adb shell setenforce 0 || true
timeout 120 adb shell input keyevent 82 || true
timeout 120 adb shell wm dismiss-keyguard || true
timeout 120 adb shell input swipe 540 1700 540 300 150 || true
timeout 120 adb shell svc power stayon true || true

echo "=== push obb/data (original) ==="
mkdir -p obb_only data_only
tar -xf pack.tar -C obb_only obb || true
tar -xf pack.tar -C data_only data || true
OBBF=$(ls obb_only/obb/*.obb | head -1)
timeout 120 adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
timeout 400 adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
timeout 300 adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
rm -rf obb_only data_only

if [ "$USERMODE" = "old" ]; then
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
else
cat > user_sel.ini <<'INI'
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
fi
note "USERMODE=$USERMODE"
for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini ; do
  timeout 120 adb shell mkdir -p "$(dirname "$p")" || true
  timeout 300 adb push user_sel.ini "$p" || true
done
for f in platform.ini product.ini ; do timeout 300 adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
timeout 120 adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true


echo "=== patch cave into libfifa.so (APK only, no nav) ==="
rm -rf apklib; mkdir -p apklib
unzip -o -q app.apk 'lib/armeabi-v7a/libfifa.so' -d apklib && note "UNZIP=OK" || note "UNZIP=FAIL"
python3 - <<'PY'
import struct
p='apklib/lib/armeabi-v7a/libfifa.so'
d=bytearray(open(p,'rb').read())
STUB=bytes.fromhex('f14f2de90200a0e30110a0e30020a0e330c09fe50cc08fe03cff2fe10040a0e124109fe501108fe00400a0e11020a0e318c09fe50cc08fe03cff2fe1f14fbde80c109fe5e4ffffea04c0efff2c00000038c0efffb4af5e02020062710a0002020000000000000000')
B=0x267794; ENTRY=0x26776c
print('orig_entry=%s' % d[ENTRY:ENTRY+8].hex())
d[B:B+len(STUB)]=STUB
br=0xEA000000 | (((B-(ENTRY+8))>>2)&0xFFFFFF)
d[ENTRY:ENTRY+4]=struct.pack('<I',br)
open(p,'wb').write(bytes(d))
print('entry_branch=0x%08X stub_at=0x%x len=%d' % (br,B,len(STUB)))
PY
grep -q 'entry_branch' patch_host.txt 2>/dev/null || true
rm -rf apkpatch; mkdir -p apkpatch
unzip -o -q app.apk -d apkpatch
cp apklib/lib/armeabi-v7a/libfifa.so apkpatch/lib/armeabi-v7a/libfifa.so
( cd apkpatch && zip -q -r -X ../app_patched.apk . )
ls -l app_patched.apk | tee apk_size.txt
[ -f ~/.android/debug.keystore ] || keytool -genkey -v -keystore ~/.android/debug.keystore -storepass android -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
APKSIGNER=$(ls $ANDROID_HOME/build-tools/*/apksigner 2>/dev/null | tail -1)
ZIPALIGN=$(ls $ANDROID_HOME/build-tools/*/zipalign 2>/dev/null | tail -1)
if [ -n "$ZIPALIGN" ]; then $ZIPALIGN -f -p 4 app_patched.apk app_aligned.apk >/dev/null 2>&1 && mv app_aligned.apk app_patched.apk; fi
if [ -n "$APKSIGNER" ]; then $APKSIGNER sign --ks ~/.android/debug.keystore --ks-pass pass:android --key-pass pass:android app_patched.apk 2>&1 | tail -2; note "SIGNED=YES"; else note "SIGNED=NO"; fi
APKFILE=app_patched.apk
note "APKFILE=$APKFILE"

echo "=== install patched apk ==="
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 300 adb install -r "$APKFILE" 2>&1 | tee install.txt
grep -q Success install.txt && note "INSTALL=OK" || note "INSTALL=FAIL"
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true


echo "=== listeners 25200/25201 ==="
python3 - <<'PY2' > listener1.log 2>&1 &
import socket,binascii
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
s.bind(('0.0.0.0',25200)); s.listen(4); s.settimeout(200)
try:
    c,a=s.accept(); print('ACCEPT %s' % (a,),flush=True)
    c.settimeout(10); data=b''
    try:
        while len(data)<4096:
            b=c.recv(4096)
            if not b: break
            data+=b
            if len(data)>=64: break
    except Exception as e: print('RECV_TIMEOUT %s' % e,flush=True)
    print('BYTES %d' % len(data),flush=True); print('HEX %s' % binascii.hexlify(data[:64]).decode(),flush=True)
except Exception as e: print('NOACCEPT %s' % e,flush=True)
PY2
LPID1=$!
python3 - <<'PY3' > listener2.log 2>&1 &
import socket,binascii
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
s.bind(('0.0.0.0',25201)); s.listen(4); s.settimeout(200)
try:
    c,a=s.accept(); print('ACCEPT %s' % (a,),flush=True)
    c.settimeout(10); data=b''
    try:
        while len(data)<4096:
            b=c.recv(4096)
            if not b: break
            data+=b
            if len(data)>=64: break
    except Exception as e: print('RECV_TIMEOUT %s' % e,flush=True)
    print('BYTES %d' % len(data),flush=True)
except Exception as e: print('NOACCEPT %s' % e,flush=True)
PY3
LPID2=$!
sleep 2

echo "=== launch ==="
timeout 120 adb logcat -G 16M || true
timeout 120 adb logcat -c || true
timeout 120 adb shell am start -n com.ea.gp.fifaworld/.fifa 2>&1 | tr -d '\r' | head -3

snap(){
  local tag=$1
  local pid
  pid=$(timeout 60 adb shell pidof com.ea.gp.fifaworld | tr -d '\r')
  note "T${tag}|pidof=${pid:-none}"
  timeout 60 adb shell "dumpsys window 2>/dev/null | grep -m1 -E 'mCurrentFocus'" | tr -d '\r' | sed 's/  */ /g' > focus_$tag.txt || true
  note "T${tag}|focus=$(cat focus_$tag.txt)"
  timeout 60 adb shell "dumpsys activity activities 2>/dev/null | grep -m1 -E 'topResumedActivity|ResumedActivity'" | tr -d '\r' | sed 's/  */ /g' > act_$tag.txt || true
  note "T${tag}|act=$(cat act_$tag.txt)"
  timeout 60 adb shell "ps -A | grep -i fifa" | tr -d '\r' | tr '\n' ';' > ps_$tag.txt || true
  note "T${tag}|ps=$(cat ps_$tag.txt)"
}
sleep 20; snap 20
sleep 10; snap 30
sleep 15; snap 45
timeout 120 adb exec-out screencap > p1.raw || true

# exact old tap sequence (W=640,H=320 from old run)
W=640; H=320
timeout 60 adb shell input tap $(( W * 50 / 100 )) $(( H * 71 / 100 )) || true
sleep 14
timeout 60 adb shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
sleep 12
timeout 60 adb shell input swipe $(( W * 72 / 100 )) $(( H * 55 / 100 )) $(( W * 72 / 100 )) $(( H * 35 / 100 )) 400 || true
sleep 2
timeout 60 adb shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
sleep 14
timeout 60 adb shell input tap $(( W * 50 / 100 )) $(( H * 50 / 100 )) || true
sleep 12
timeout 60 adb shell input tap $(( W * 50 / 100 )) $(( H * 90 / 100 )) || true
sleep 14
snap 90
timeout 120 adb exec-out screencap > p2.raw || true
sleep 30
snap 120

sleep 5
cat listener1.log >> $NOTE || true
cat listener2.log >> $NOTE || true
kill $LPID1 $LPID2 2>/dev/null || true
timeout 120 adb logcat -d 2>/dev/null | grep -aE "Fatal signal|SIGSEGV|SIGFPE|StartHalf" | tail -8 | cut -c1-190 > sig.txt || true
timeout 120 adb logcat -d 2>/dev/null | grep -aA4 -E "Fatal signal" | grep -aE "pid:|name:|>>>|Fatal" | head -12 | cut -c1-190 > fatal.txt || true
timeout 120 adb logcat -b crash -d 2>/dev/null | grep -aE "pid:|>>>|signal|name:" | head -12 | cut -c1-190 >> fatal.txt || true
echo "--- notes ---"; cat $NOTE
echo "--- sig ---"; cat sig.txt
echo "--- fatal ---"; cat fatal.txt

python3 - <<'PYOUT'
import base64, os, struct, zlib
notes = [l for l in open('/tmp/probe5_%s.txt' % os.environ.get('USERMODE','old')).read().strip().split('\n') if l]
summary = ' || '.join(notes)
fatal = ' ; '.join(open('fatal.txt').read().strip().split('\n'))[:300] if os.path.exists('fatal.txt') else ''
print('::notice title=SUMMARY::%s' % ((summary[:560] + ' || FATAL=' + fatal)[:900]))
try:
    d = open('p2.raw','rb').read()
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
