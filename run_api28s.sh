#!/bin/bash
# BootFlow probe: SetControllerSide(4,1) in BootFlow:finalize, right after the engine's own SetHomeController().
# If GetControllerSide(4) is not 1 afterwards the script hangs on purpose, so a frozen boot proves the code ran
# and that the assignment did not take. A normal boot + match means the assignment took.
set -u
FAIL=0; fail(){ echo "FAIL: $*"; FAIL=1; }
OBB=/sdcard/Android/obb/com.ea.gp.fifaworld/main.13.com.ea.gp.fifaworld.obb
BF='data\ux\flows\bootflow\BootFlow.lua'
adb shell getprop ro.product.cpu.abilist | tr -d '\r' | tee abilist.txt
adb shell getprop ro.build.version.sdk | tr -d '\r' | tee sdk.txt
if ! grep -q armeabi-v7a abilist.txt; then echo "SKIP: no armeabi-v7a"; exit 0; fi
adb root || true
adb wait-for-device
adb shell setenforce 0 || true
adb logcat -G 16M || true
adb logcat -c || true
mkdir -p obb_only
tar -xf pack.tar -C obb_only obb || fail "untar obb"
adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || fail "push obb"
rm -rf obb_only
mkdir -p data_only
tar -xf pack.tar -C data_only data || true
adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
rm -rf data_only
cat > user_playnow.ini <<'INI'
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
ENABLED_CHANNELS="Default|VictoryClient|OnlineFlow|FeFlow|FUT|Audio|Online|Gameplay|DirtySock|EAStore|FE|File|LUA"

[SKIP_FE_PLAYNOW]
ENABLED=1
SKIP_NIS=1
SKIP_MAINMENU=1
HOME_TEAM=241
AWAY_TEAM=243
USER_SIDE=0
INI
for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini; do
  adb shell mkdir -p "$(dirname "$p")" || true
  adb push user_playnow.ini "$p" || true
done
for f in platform.ini product.ini; do adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true; done
adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true
adb shell "md5sum $OBB; stat -c%s $OBB" | tr -d '\r' | tee obb_device_orig.txt
adb pull "$OBB" pulled.obb || fail "pull obb"
md5sum pulled.obb | tee obb_pulled_md5.txt
python3 big4.py cat pulled.obb "$BF" > SC_orig.luac || fail "extract"
md5sum SC_orig.luac | tee orig_md5.txt
stat -c%s SC_orig.luac | tee sizes.txt
echo 'H4sICM9bMmsCA0JGX3YzLmx1YWMAnVbdcttEFD5rb90okJJCmqZtEsJ/20DKDHfcsLIju2acOrXs9oKAR8SbjmZsKWMrLtMb5CQNhFeA4SoPojBDZ+AZuOQBeAN6znoV26rMBZ75pN2zR7vnfHu+Xd+qHDgPgXHOZ2AeAMS9oLN/L19s9j/baB84MPplslfxOSsyYAgRGpEYGMI8NCLzyBD5YyPKPzdE4cSICj8YYvPHL9H3DFEO4fRM0Ds8/QaArUIIC2jna/jYsmzbLFlNs1AvPzLrVsO2asVK9XHNetiw7Dpk47UnvCtVc7NYrliVsl1P8f7nC76U9E6ZU/DVMS9a2bYqFgZSfVCz7O3qA9uKfWcEX076mo+slFnnxcTa+Wo1LcKFyfnMRr06Jcolwe+meG41KvXydsUq1aqNbTvlu2Uxwdh2rVrCpOwpUa8JzvHlyafADWzsuZ7Tdp9JyGiuriDeVjUAM+v4eo44x039RQD7WYSwCBD+hLbfQ3wwYIIB/CVCZkA4+DMCyA1MZpoMlgfA/oDBoeqzTNw/Go5f9I9PIzh8EebZi+g3xlgW8jjfEYPs30yFw3DuzMW4OTZujsZ/1cVGsfMcPva7rhcAfxObX+V9Pyi2/adff76GWd++A3wOzT0ZdGTgBM63bQmoB4Bm0/Va8rshLT3Z7bu7sgechGI7fVnxnZY9tIKi0Nl3gV/DRuGgF/gd95kTuL534XIDR4runpM+SvIqOR1pYwhyYlrP6Q+HzVbL3KWP7jteqy27w7hdzw3icIAvqFC9VmzZkr2e82S0mVSgN4klBhniZZOCggiKAhFGsIMbSsRRcSTynp4ZsVrGMCg7WwYH+5tIo1qOlriRAhUC4jLRpnJS7pe0maL1leUWYoWsGeDkfIw4AcFOBCIULMJYqRCnxJy6VyqRrkSeTSQKyYpJAh3R8hSs6NASUVOSVC+dsWlyE5mQbN4Yw/wYriZAZL5F50QC1xJYTOC63t0kbmosaTaTWNGg9qqWelbvRU+291Q6d7WBiu3CMMwtp3vx7x3EhhIiZCluCzHA42IHd6kYCihGWGlwrirNwrPiTH83HDdx/BwGOPdEXwz7tMuzCUlfT0g6Pr9I15PFkC4x4huL9r7fkQXfC7p+W0lLrbDrtNtjIqR0arLj9+X/1iHT2b6PWB/WCFeHlKoZATmBDCFLAzw4z3EUWWJFYar+TgjsMVrpwF0M//2e2Mi9WvP/meYoRdttydHNNbo+ybH0imN8EXwwhg8T+GgMtzXu6DwzOsfmk55adE5XWbOnNnROy+Wi6Ii/d8fwXgIxf+u6/XECnySwkVwAtMxAyy4Wa1YHekmL+LIWN3FMkb6uJXJFT0rl/qlGRkuNblr116MZ38HxnTurRU+zxTULr2kj/V4C2FBLzZIJAAA=' > BF_v3.b64
base64 -d BF_v3.b64 | gunzip > BF_v3.luac || fail "decode payload"
md5sum BF_v3.luac | tee payload_md5.txt
stat -c%s BF_v3.luac | tee -a sizes.txt
head -c 4 BF_v3.luac | xxd | tee patch.txt
python3 big4.py rebuild pulled.obb rebuiltS.obb --preserve-slack --replace "$BF=BF_v3.luac" | tee rebuildG.txt || fail "rebuild"
python3 big4.py verify rebuiltS.obb | tee verifyG.txt || fail "verify"
python3 big4.py cat rebuiltS.obb "$BF" > chk.luac || fail "check"
md5sum chk.luac | tee check_md5.txt
if cmp -s chk.luac BF_v3.luac; then echo "REPLACEMENT_OK=YES" | tee replacement_ok.txt; else echo "REPLACEMENT_OK=NO" | tee replacement_ok.txt; fail "mismatch"; fi
adb shell am force-stop com.ea.gp.fifaworld || true
adb shell rm -f "$OBB" || true
adb push rebuiltS.obb "$OBB" || fail "push rebuilt"
adb shell "md5sum $OBB; stat -c%s $OBB" | tr -d '\r' | tee obb_device_new.txt
adb uninstall com.ea.gp.fifaworld || true
adb install -r app.apk 2>&1 | tee install.txt
if grep -q Success install.txt; then echo INSTALL=SUCCESS; else fail "install"; fi
adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true
shot(){ adb exec-out screencap -p > "t$1.png" || true; }
adb logcat -c || true
timeout 480 adb logcat -v time 2>&1 | grep -v eglCodecCommon > logcat_live.txt &
LOGPID=$!
adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 30; shot 1
sleep 25; shot 2
sleep 25; shot 3
sleep 20; shot 4
echo "pid: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')" | tee pid.txt
kill $LOGPID 2>/dev/null || true
adb logcat -d -v time > logcat_dump.txt || true
cp t2.png s1.png 2>/dev/null || true
cp t4.png s2.png 2>/dev/null || true
cp t5.png s3.png 2>/dev/null || true
cp t6.png s4.png 2>/dev/null || true
grep -o 'user.ini nKeys\[[0-9]*\]' logcat_dump.txt | head -1 | tee ini.txt || true
echo "STARTHALF=$(grep -c StartHalf logcat_dump.txt)" | tee starthalf.txt
echo "LUALINES=$(grep -c -i lua logcat_dump.txt)" | tee p2lines.txt
echo "ANR=$(grep -c -i 'ANR in com.ea.gp.fifaworld' logcat_dump.txt)" | tee p2log_lines.txt
echo "0" > p2log_sethits.txt
: > p2log_all.txt
grep -a -i -E 'Lua error|bad header|unexpected symbol' logcat_dump.txt | head -10 | tee lua_errors.txt || true
grep -a -i -E 'FATAL|beginning of crash|has died|Force finishing|ANR in|signal 11|SIGSEGV' logcat_dump.txt | head -10 | tee crash.txt || true
echo "=== SUMMARY ==="
echo "OBB_ORIG=$(awk '{print $1}' obb_device_orig.txt)"
echo "OBB_NEW=$(awk '{print $1}' obb_device_new.txt)"
echo "PAYLOAD=$(cat payload_md5.txt)"
echo "REPLACEMENT_OK=$(cat replacement_ok.txt)"
echo "VERIFY=$(grep -o 'ok=[A-Za-z]*' verifyG.txt)"
echo "STARTHALF=$(cat starthalf.txt) LUALINES=$(cat p2lines.txt) ANR=$(cat p2log_lines.txt)"
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
echo "=== shots in log ==="
for i in 1 2 3 4; do
  [ -f "t$i.png" ] || continue
  echo "B64T$i"
  base64 -w0 "t$i.png"
  echo
  echo "E64T$i"
done
exit "$FAIL"
