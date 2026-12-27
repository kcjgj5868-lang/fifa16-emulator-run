#!/bin/bash
# API 28 x86: second-controller probe.
# Goal: does the engine accept a second controller index / a second human side?
# Work is done on a copy of the game data inside the emulator only.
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
echo "free_kb_after_obb=$FREE_KB"
mkdir -p data_only
tar -xf pack.tar -C data_only data || true

echo "=== inject controller probes into the pushed copy only ==="
cat > inject_ctl.py <<'INJ'
import io, sys

def patch(path, old, add, before=True):
    s = open(path, encoding='utf-8', errors='ignore').read()
    if old not in s:
        print('ANCHOR MISSING in', path); return False
    if before:
        s = s.replace(old, add + old, 1)
    else:
        s = s.replace(old, old + add, 1)
    open(path, 'w', encoding='utf-8').write(s)
    print('patched', path, 'new size', len(s))
    return True

PROBE = r'''
-- ===== CTL PROBE (temporary test copy only) =====
_CTLCOUNT = 0
function _CTLProbe(tag)
  local gs = _CTLGS
  if not gs then print("[CTL] probe " .. tostring(tag) .. " no service") return end
  print("[CTL] ===== " .. tostring(tag) .. " =====")
  for i = 0, 5 do
    local ok, v = pcall(function() return gs.GetControllerSide(i) end)
    print("[CTL] GetControllerSide(" .. i .. ") ok=" .. tostring(ok) .. " v=" .. tostring(v))
  end
  local o1, v1 = pcall(function() return gs.IsGamepadControllerConnected() end)
  print("[CTL] IsGamepadControllerConnected ok=" .. tostring(o1) .. " v=" .. tostring(v1))
  local o2, v2 = pcall(function() return gs.HasChangedControllers() end)
  print("[CTL] HasChangedControllers ok=" .. tostring(o2) .. " v=" .. tostring(v2))
  local o3, v3 = pcall(function() return gs.GetPreferedControllerId(1) end)
  print("[CTL] GetPreferedControllerId(1) ok=" .. tostring(o3) .. " v=" .. tostring(v3))
end
function _CTLSet()
  local gs = _CTLGS
  if not gs then return end
  print("[CTL] ===== SET second controller to side 1 =====")
  local ok, v = pcall(function() return gs.SetControllerSide(1, 1) end)
  print("[CTL] SetControllerSide(1,1) ok=" .. tostring(ok) .. " v=" .. tostring(v))
  local ok2, v2 = pcall(function() return gs.SetHomeController(1, 0, false) end)
  print("[CTL] SetHomeController(1,0,false) ok=" .. tostring(ok2) .. " v=" .. tostring(v2))
  for i = 0, 5 do
    local o3, v3 = pcall(function() return gs.GetControllerSide(i) end)
    print("[CTL] after GetControllerSide(" .. i .. ") ok=" .. tostring(o3) .. " v=" .. tostring(v3))
  end
end
function _CTLTick(tag)
  _CTLCOUNT = _CTLCOUNT + 1
  local n = _CTLCOUNT
  if n == 1 then _CTLProbe("n1-" .. tostring(tag)) end
  if n == 2 then _CTLProbe("n2-" .. tostring(tag)) end
  if n == 3 then _CTLSet() end
  if n == 4 or n == 8 or n == 16 or n == 32 or n == 64 or n == 96 then
    _CTLProbe("n" .. tostring(n) .. "-" .. tostring(tag))
  end
end
-- ===== END CTL PROBE =====
'''

sc = 'data_only/data/data/ux/flows/ingameflow/huds/ScoreClock/ScoreClock.lua'
ok1 = patch(sc, 'function ScoreClock:new(init)', PROBE, before=True)
if ok1:
    ok1b = patch(sc,
        '    TeamService = o.api("TeamService")\n  }\n',
        '    TeamService = o.api("TeamService")\n  }\n  _CTLGS = o.api("GameStateService")\n  pcall(_CTLProbe, "new")\n',
        before=False)
    patch(sc, 'function ScoreClock:handleEvent(eventType, data)\n',
          '  pcall(_CTLTick, "evt")\n', before=False)
    patch(sc, 'function ScoreClock:updateGameTime(subtype, hideshow, subtypestr, msg)\n',
          '  pcall(_CTLTick, "time")\n', before=False)

mt = 'data_only/data/data/ux/flows/mainflow/gamemodes/pregame/PlayMatch/Match.lua'
FE = r'''
    -- CTL PRE-MATCH: give the away side a second controller
    pcall(function()
      local gs = o.services.gameState
      print("[CTLFE] pre GetControllerSide(0)=" .. tostring(gs.GetControllerSide(0)) .. " (1)=" .. tostring(gs.GetControllerSide(1)))
      local ok, v = pcall(function() return gs.SetControllerSide(1, 1) end)
      print("[CTLFE] SetControllerSide(1,1) ok=" .. tostring(ok) .. " v=" .. tostring(v))
      local ok2, v2 = pcall(function() return gs.SetHomeController(1, 0, false) end)
      print("[CTLFE] SetHomeController(1,0,false) ok=" .. tostring(ok2) .. " v=" .. tostring(v2))
      for i = 0, 4 do
        print("[CTLFE] after GetControllerSide(" .. i .. ")=" .. tostring(gs.GetControllerSide(i)))
      end
    end)
'''
patch(mt, '    else\n       --111\n    end\n', FE, before=False)
INJ
python3 inject_ctl.py || fail "probe injection failed"

echo "=== push data (copy) ==="
adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
adb shell "grep -c 'CTL PROBE' /sdcard/Android/data/com.ea.gp.fifaworld/data/ux/flows/ingameflow/huds/ScoreClock/ScoreClock.lua" | tee probe_injected.txt || true
adb shell "grep -c 'CTLFE' /sdcard/Android/data/com.ea.gp.fifaworld/data/ux/flows/mainflow/gamemodes/pregame/PlayMatch/Match.lua" | tee probe_injected_fe.txt || true
rm -rf data_only

echo "=== ini: skip front-end play-now + logging to logcat ==="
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
ENABLED_CHANNELS="Default|VictoryClient|OnlineFlow|FeFlow|FUT|Audio|Online|Gameplay|DirtySock|EAStore|FE|File"

[SKIP_FE_PLAYNOW]
ENABLED=1
SKIP_NIS=1
SKIP_MAINMENU=1
HOME_TEAM=241
AWAY_TEAM=243
USER_SIDE=0
INI
echo "--- user_playnow.ini ---"
cat user_playnow.ini
for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini /data/user/0/com.ea.gp.fifaworld/files/user.ini /data/user/0/com.ea.gp.fifaworld/user.ini ; do
  adb shell mkdir -p "$(dirname "$p")" || true
  adb push user_playnow.ini "$p" || true
done
for p in /sdcard/Android/data/com.ea.gp.fifaworld/test.ini /sdcard/Android/data/com.ea.gp.fifaworld/debug.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/test.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/debug.ini ; do
  adb push user_playnow.ini "$p" || true
done
for f in platform.ini product.ini ; do adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true

echo "=== install ==="
adb install -r app.apk 2>&1 | tee install.txt
if grep -q 'Success' install.txt; then echo "INSTALL=SUCCESS"; else echo "INSTALL=FAILED"; fail "install failed"; fi
adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true

echo "=== input device inventory (before launch) ==="
adb shell getevent -pl 2>&1 | tr -d '\r' > getevent.txt || true
head -120 getevent.txt || true
adb shell cat /proc/bus/input/devices 2>&1 | tr -d '\r' > inputdev.txt || true
head -80 inputdev.txt || true
adb shell dumpsys input 2>&1 | tr -d '\r' | grep -i -E 'Device [0-9]+:|Name:|Sources:|KeyboardType' | head -60 | tee inputdev_summary.txt || true

echo "=== run ==="
adb logcat -c || true
timeout 600 adb logcat -v time > logcat.txt &
LOGPID=$!
adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 3
adb shell pidof com.ea.gp.fifaworld > pid.txt || true
echo "pid: $(cat pid.txt)"

shot=0
shot_take() {
  shot=$((shot+1))
  adb exec-out screencap -p > "s${shot}.png" || true
  adb exec-out screencap > "s${shot}.raw" || true
  echo "s${shot} taken ($1)"
}
W=640; H=320

sleep 25
shot_take boot
adb exec-out screencap > s1.raw || true
WW=$(python3 -c "import struct;d=open('s1.raw','rb').read(16);print(struct.unpack('<I',d[0:4])[0])" 2>/dev/null || echo 0)
HH=$(python3 -c "import struct;d=open('s1.raw','rb').read(16);print(struct.unpack('<I',d[4:8])[0])" 2>/dev/null || echo 0)
if [ "${WW:-0}" -ge 100 ] && [ "${HH:-0}" -ge 100 ]; then W=$WW; H=$HH; fi
echo "screen=${W}x${H}"

echo "=== match start detection ==="
MATCH=0
for i in $(seq 1 8); do
  sleep 6
  if grep -q -E 'StartHalf|SKIP_FE|PlayNow|playnow' logcat.txt 2>/dev/null; then MATCH=1; echo "match markers seen at poll $i"; break; fi
done
echo "MATCH_DETECTED=$MATCH"
shot_take after_wait

if [ "$MATCH" -eq 0 ]; then
  echo "=== fallback taps ==="
  adb shell input tap $(( W * 50 / 100 )) $(( H * 71 / 100 )) || true
  sleep 10
  adb shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
  sleep 8
  adb shell input swipe $(( W * 72 / 100 )) $(( H * 55 / 100 )) $(( W * 72 / 100 )) $(( H * 35 / 100 )) 400 || true
  sleep 2
  adb shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
  sleep 12
  adb shell input tap $(( W * 43 / 100 )) $(( H * 30 / 100 )) || true
  sleep 10
  adb shell input tap $(( W * 50 / 100 )) $(( H * 94 / 100 )) || true
  sleep 10
  adb shell input tap $(( W / 2 )) $(( H / 2 )) || true
  sleep 10
  adb shell input tap $(( W / 2 )) $(( H * 90 / 100 )) || true
  sleep 12
  shot_take after_taps
fi

echo "=== second-device input injection attempts ==="
adb shell input gamepad keyevent 96 2>&1 | tr -d '\r' | tee input_gamepad.txt || true
adb shell input keyboard keyevent 96 2>&1 | tr -d '\r' | tee input_keyboard.txt || true

NODE=$(grep -o '/dev/input/event[0-9]*' getevent.txt | head -1)
echo "first node: ${NODE:-none}"
# choose a non-touch device node
NODE2=$(python3 - <<'PY'
import re
txt = open('getevent.txt', errors='ignore').read()
blocks = re.split(r'\nadd device ', txt)
cands = []
for b in blocks[1:]:
    m = re.search(r'/dev/input/event\d+', b)
    n = re.search(r'name:\s*"([^"]*)"', b)
    if not m: continue
    name = n.group(1) if n else ''
    if 'touch' in name.lower(): continue
    if 'EV_KEY' not in b: continue
    cands.append((m.group(0), name))
print(cands[0][0] if cands else '')
PY
)
echo "second node chosen: ${NODE2:-none}"
if [ -n "${NODE2:-}" ]; then
  adb shell sendevent "$NODE2" 1 304 1 || true
  adb shell sendevent "$NODE2" 0 0 0 || true
  sleep 1
  adb shell sendevent "$NODE2" 1 304 0 || true
  adb shell sendevent "$NODE2" 0 0 0 || true
  echo "sendevent sent to $NODE2"
fi
sleep 8
shot_take after_input

echo "=== more probes by tapping the screen (any input) ==="
adb shell input tap $(( W / 2 )) $(( H / 2 )) || true
sleep 10
shot_take after_tap2
sleep 20
shot_take late

echo "=== dumpsys input after injection ==="
adb shell dumpsys input 2>&1 | tr -d '\r' | grep -i -E 'Device [0-9]+:|Name:|Sources:' | head -60 | tee inputdev_after.txt || true

kill $LOGPID 2>/dev/null || true
adb logcat -d -v time > logcat_dump.txt || true

echo "=== CTL probe lines ==="
grep -h -E '\[CTL|\[CTLFE' logcat.txt logcat_dump.txt | head -200 | tee ctl.txt || true
cat ctl.txt || true

echo "=== controller-ish engine lines ==="
grep -i -E 'ControllerSide|SetHomeController|controller id|ControllerConnected|ControllerDisconnected|GamepadControl|controller count|numUsers|LocalUser' logcat.txt logcat_dump.txt | head -80 | tee ctl_engine.txt || true
cat ctl_engine.txt || true

echo "=== match / playnow lines ==="
grep -i -E 'SKIP_FE|playnow|StartHalf|IniLoad|user.ini nKeys' logcat.txt logcat_dump.txt | head -60 | tee playnow.txt || true
cat playnow.txt || true

echo "=== SUMMARY ==="
echo "SDK=$(cat sdk.txt 2>/dev/null)"
echo "INSTALL=$(grep -o 'Success' install.txt | head -1)"
echo "PID=$(cat pid.txt 2>/dev/null)"
echo "ALIVE=$(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')"
echo "INI=$(grep -o 'user.ini nKeys\[[0-9]*\]' logcat.txt | head -1)"
echo "NKEYS=$(grep -o 'nKeys\[[0-9]*\]' playnow.txt | head -1)"
echo "CTL_LINES=$(wc -l < ctl.txt 2>/dev/null)"
echo "MATCH=$MATCH"
echo "SHOTS=$(ls s*.png 2>/dev/null | wc -l)"
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit "$FAIL"
