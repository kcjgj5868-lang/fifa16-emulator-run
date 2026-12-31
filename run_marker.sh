#!/bin/bash
set -u
export NAVMODE=${NAVMODE:-none}
export STUBMODE=${STUBMODE:-none}
NOTE=/tmp/notes.txt
: > $NOTE
note(){ echo "$1" >> $NOTE; }
echo "=== abilist ==="
timeout 120 adb shell getprop ro.product.cpu.abilist | tr -d '\r' | tee abilist.txt
grep -q armeabi-v7a abilist.txt || { echo SKIP; exit 0; }
timeout 120 adb root || true
timeout 120 adb wait-for-device
timeout 120 adb shell setenforce 0 || true
timeout 60 adb shell input keyevent 82 || true
timeout 60 adb shell wm dismiss-keyguard || true
timeout 60 adb shell input swipe 540 1700 540 300 150 || true
sleep 2
timeout 60 adb shell input keyevent 82 || true
sleep 1
timeout 60 adb shell "dumpsys window 2>/dev/null | grep -m1 -i 'mCurrentFocus'" | tr -d '\r' >> /tmp/notes.txt || true
timeout 60 adb shell svc power stayon true || true
echo "=== push data ==="
timeout 120 adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
mkdir -p obb_only data_only
tar -xf pack.tar -C obb_only obb || true
tar -xf pack.tar -C data_only data || true
OBBF=$(ls obb_only/obb/*.obb | head -1)
echo "OBBF=$OBBF"
NAVMODE=${NAVMODE:-both} python3 patch_nav.py "$OBBF" 2>&1 | tee navpatch.txt
grep -q 'DONE ok1=' navpatch.txt && note "NAVPATCH=$(grep -oE 'ok1=[A-Za-z]+ ok2=[A-Za-z]+ ok3=[A-Za-z]+' navpatch.txt)" || note "NAVPATCH=FAIL"
timeout 400 adb push "$OBBF" /sdcard/Android/obb/com.ea.gp.fifaworld/main.13.com.ea.gp.fifaworld.obb || true
timeout 120 adb shell "ls -l /sdcard/Android/obb/com.ea.gp.fifaworld/" | tr -d '\r' >> /tmp/notes.txt || true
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
if [ "${STUBMODE:-net}" != "none" ]; then
echo "=== patch lib on host ==="
rm -rf apklib; mkdir -p apklib
unzip -o -q app.apk 'lib/armeabi-v7a/libfifa.so' -d apklib && note "UNZIP=OK" || note "UNZIP=FAIL"
python3 - <<'PY' | tee patch_host.txt
import struct, os
p='apklib/lib/armeabi-v7a/libfifa.so'
d=bytearray(open(p,'rb').read())
STUB=bytes.fromhex('f14f2de90200a0e30110a0e30020a0e330c09fe50cc08fe03cff2fe10040a0e124109fe501108fe00400a0e11020a0e318c09fe50cc08fe03cff2fe1f14fbde80c109fe5e4ffffea04c0efff2c00000038c0efffb4af5e02020062710a0002020000000000000000' if os.environ.get('STUBMODE','net')=='net' else '00109fe5f4ffffeab4af5e02')
B=0x267794; ENTRY=0x26776c
print('orig_entry=%s' % d[ENTRY:ENTRY+8].hex())
d[B:B+len(STUB)]=STUB
br=0xEA000000 | (((B-(ENTRY+8))>>2)&0xFFFFFF)
d[ENTRY:ENTRY+4]=struct.pack('<I',br)
open(p,'wb').write(bytes(d))
print('entry_branch=0x%08X stub_at=0x%x len=%d' % (br,B,len(STUB)))
print('after_entry=%s' % d[ENTRY:ENTRY+8].hex())
PY
grep -q 'entry_branch' patch_host.txt && note "HOST_PATCH=OK" || note "HOST_PATCH=FAIL"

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
fi
if [ "${STUBMODE:-net}" = "none" ]; then APKFILE=app.apk; else APKFILE=app_patched.apk; fi
note "APKFILE=$APKFILE"
echo "=== install ==="
timeout 120 adb uninstall com.ea.gp.fifaworld || true
timeout 300 adb install -r "$APKFILE" 2>&1 | tee install.txt
grep -q Success install.txt && { echo INSTALL=SUCCESS; note "INSTALL=PATCHED_OK"; } || { echo INSTALL=FAILED; note "INSTALL=PATCHED_FAIL"; FAIL=1; }
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
timeout 120 adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
LIBPATH=$(timeout 120 adb shell "find /data/app -name libfifa.so 2>/dev/null" | tr -d '\r' | head -1)
note "LIBPATH=$LIBPATH"
if [ -n "$LIBPATH" ]; then
  timeout 120 adb shell "dd if=$LIBPATH bs=1 skip=$((0x26776c)) count=8 2>/dev/null | od -An -tx1" | tr -d '\r' | tr -s ' ' > patch_verify.txt
  note "PATCHBYTES=$(cat patch_verify.txt)"
fi
echo "=== listener ==="
python3 - <<'PY' > listener.log 2>&1 &
import socket,binascii
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
s.bind(('0.0.0.0',25200)); s.listen(4); s.settimeout(150)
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
LPID=$!
python3 - <<'PY2' > listener2.log 2>&1 &
import socket,binascii
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
s.bind(('0.0.0.0',25201)); s.listen(4); s.settimeout(150)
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
except Exception as e:
    print('NOACCEPT %s' % e,flush=True)
PY2
LPID2=$!
sleep 2
echo "=== launch ==="
timeout 120 adb logcat -c || true
timeout 120 adb shell am start -n com.ea.gp.fifaworld/.fifa 2>&1 | tr -d '\r' | tee -a /tmp/notes.txt || true
sleep 8
timeout 180 adb exec-out screencap > shot_pre.raw || true
ls -l shot_pre.raw >> /tmp/notes.txt || true
sleep 10
timeout 120 adb shell "dumpsys meminfo com.ea.gp.fifaworld 2>/dev/null | head -12" | tr -d '\r' | tr '\n' ' ' | cut -c1-200 >> /tmp/notes.txt || true
sleep 10
note "PID10=$(timeout 120 adb shell pidof com.ea.gp.fifaworld | tr -d '\r')"
timeout 180 adb exec-out screencap > shot0.raw || true
ls -l shot0.raw >> /tmp/notes.txt || true
timeout 120 adb shell "dumpsys window 2>/dev/null | grep -m1 mCurrentFocus" | tr -d '\r' >> /tmp/notes.txt || true
PIDX=$(timeout 120 adb shell pidof com.ea.gp.fifaworld | tr -d '\r')
timeout 120 adb logcat -d --pid=$PIDX -v brief 2>/dev/null | tail -60 > crash.txt || true
timeout 180 adb shell "dumpsys dropbox --print SYSTEM_TOMBSTONE 2>/dev/null | tail -200" | tr -d '\r' > tomb.txt || true
grep -aE "libfifa|pc [0-9a-f]{8}|signal 11|Cause|abort" tomb.txt | tail -25 >> crash.txt || true
timeout 120 adb logcat -d 2>/dev/null | grep -aE "wrap_printf|wrap_puts|Blaze|Victory|matchmak" | tail -12 >> crash.txt || true
timeout 120 adb logcat -b crash -d 2>/dev/null | tail -10 >> crash.txt || true
timeout 120 adb logcat -d 2>/dev/null | grep -aE "wrap_printf|wrap_puts" | tail -8 | cut -c1-160 > eng.txt || true
timeout 120 adb logcat -d 2>/dev/null | grep -aE "Fatal signal|SIGSEGV|Abort message|libfifa|Cause:" | tail -6 | cut -c1-160 > sig.txt || true
GLOG=$(timeout 120 adb shell "ls /sdcard/Android/data/com.ea.gp.fifaworld/*.log 2>/dev/null | head -1" | tr -d '\r')
note "GLOG=$GLOG"
if [ -n "$GLOG" ]; then timeout 120 adb shell "tail -12 $GLOG" | tr -d '\r' > gamelog.txt || true; fi
ls -l gamelog.txt >> /tmp/notes.txt || true
ls -l /sdcard/Android/data/com.ea.gp.fifaworld/*.log 2>/dev/null | head -3 >> crash.txt || true
timeout 120 adb logcat -d 2>/dev/null | grep -aE "Fatal signal|DEBUG   |backtrace|#0[0-9] |libfifa|SIGSEGV|Abort message" | tail -20 >> crash.txt || true
wc -l crash.txt
cat logcat0.txt >> /tmp/notes.txt
sleep 8
PID30=$(timeout 120 adb shell pidof com.ea.gp.fifaworld | tr -d '\r')
note "PID30=$PID30"
timeout 180 adb exec-out screencap > shot.raw || true
ls -l shot.raw
timeout 120 adb logcat -d 2>/dev/null | grep -aiE "fatal|exception|nav|assert|abort|SIGSEGV" | tail -6 > logcat_grep.txt || true
sleep 30
timeout 180 adb exec-out screencap > shot2.raw || true
ls -l shot2.raw
sleep 30
PID=$(timeout 120 adb shell pidof com.ea.gp.fifaworld | tr -d '\r')
note "PID90=$PID"
timeout 120 adb logcat -d 2>/dev/null | grep -aiE "fatal|exception|nav|assert|abort|SIGSEGV" | tail -10 > logcat2.txt || true
cat listener.log >> $NOTE
cat listener2.log >> $NOTE
cat logcat2.txt >> $NOTE
echo "--- listener (waiting for timeout) ---"; wait $LPID 2>/dev/null || true; cat listener.log
echo "--- notes ---"; cat $NOTE
python3 - <<'PYOUT'
import base64,os,struct,zlib
lst=open('listener.log').read().strip().split('\n') if os.path.exists('listener.log') else ['NO_LOG']
notes=[l for l in open('/tmp/notes.txt').read().strip().split('\n') if l]
crash=open('crash.txt').read().strip().replace('|','/').replace('\n',' ; ')[:700] if os.path.exists('crash.txt') else ''
key=[]
for l in notes:
    for tok in l.split(' '):
        if tok.startswith(('PID10=','PID30=','PID90=','NAVPATCH=','PATCHBYTES=','GLOG=')): key.append(tok)
def rd(f,n):
    return open(f).read().strip().replace('|','/').replace(chr(10),' ; ')[:n] if os.path.exists(f) else ''
eng=rd('eng.txt',430); sig=rd('sig.txt',190)
lst2=open('listener2.log').read().strip().split('\n') if os.path.exists('listener2.log') else ['NO_LOG']
summ=' '.join(key)+' || ACC='+(lst[0][:30] if lst else 'NA')+' || ACC2='+(lst2[0][:30] if lst2 else 'NA')+' || ENG='+eng+' || SIG='+sig+' || '+crash[:120]
print('::notice title=SUMMARY::%s' % summ[:900])
try:
  for _f,_tag in (('shot_pre.raw','A'),('shot0.raw','B'),('shot2.raw','C')):
    d=open(_f,'rb').read()
    w,h,f=struct.unpack('<3I',d[:12]); pix=d[12:]
    TW=70; sc=max(1,w//TW)
    rows=[]
    for y in range(0,h,sc):
        base=y*w
        row=bytearray()
        for x in range(0,w,sc):
            o=(base+x)*4
            row+=pix[o:o+3]
        rows.append(b'\x00'+bytes(row))
    raw=b''.join(rows)
    def ch(t,data):
        return struct.pack('>I',len(data))+t+data+struct.pack('>I',zlib.crc32(t+data)&0xffffffff)
    png=b'\x89PNG\r\n\x1a\n'+ch(b'IHDR',struct.pack('>IIBBBBB',(len(rows[0])-1)//3,len(rows),8,2,0,0,0))+ch(b'IDAT',zlib.compress(raw,9))+ch(b'IEND',b'')
    b=base64.b64encode(png).decode()
    print('PNG_LEN=%d B64_LEN=%d' % (len(png),len(b)))
    step=3200
    for i in range(0,min(len(b),12*step),step):
        print('::notice title=IMG%s%d::%s' % (_tag,i//step+1,b[i:i+step]))
except Exception as e:
    print('::notice title=SHOT_ERR::%s' % e)
PYOUT
exit 0
