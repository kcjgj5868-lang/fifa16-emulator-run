#!/bin/bash
# API 28 x86: second-controller probe v2.
# Phase A: SKIP_FE play-now with ORIGINAL data  -> is the match stable?
# Phase B: same, with the Lua probe + SetControllerSide(1,1) -> what does the engine answer?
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

echo "=== push data (original first) ==="
mkdir -p data_only
tar -xf pack.tar -C data_only data || true
adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true

echo "=== ini: skip front-end play-now, LUA channel on ==="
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
echo "--- user_playnow.ini ---"
cat user_playnow.ini
for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini /data/user/0/com.ea.gp.fifaworld/files/user.ini /data/user/0/com.ea.gp.fifaworld/user.ini ; do
  adb shell mkdir -p "$(dirname "$p")" || true
  adb push user_playnow.ini "$p" || true
done
for p in /sdcard/Android/data/com.ea.gp.fifaworld/test.ini /sdcard/Android/data/com.ea.gp.fifaworld/debug.ini ; do
  adb push user_playnow.ini "$p" || true
done
for f in platform.ini product.ini ; do adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true
adb shell rm -f /sdcard/ctl.txt || true

echo "=== install ==="
adb install -r app.apk 2>&1 | tee install.txt
if grep -q 'Success' install.txt; then echo "INSTALL=SUCCESS"; else echo "INSTALL=FAILED"; fail "install failed"; fi
adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true

echo "=== PHASE A: original data, SKIP_FE play-now ==="
adb logcat -c || true
timeout 200 adb logcat -v time > logcatA.txt &
LOGPID=$!
adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 3
echo "pidA: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')"
sleep 30
adb exec-out screencap -p > a1.png || true
sleep 20
adb exec-out screencap -p > a2.png || true
echo "aliveA: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')"
grep -c -E 'StartHalf' logcatA.txt || true
kill $LOGPID 2>/dev/null || true
adb logcat -d -v time > logcatA_dump.txt || true
echo "=== PHASE A tail ==="
tail -60 logcatA_dump.txt | tee phaseA_tail.txt || true
echo "=== PHASE A crash lines ==="
grep -i -E 'FATAL|beginning of crash|has died|Force finishing|ANR |AndroidRuntime|signal 11|SIGSEGV|libfifa' logcatA_dump.txt | head -40 | tee phaseA_crash.txt || true

echo "=== inject probes into the pushed copy ==="
cat > inject_ctl.py <<'INJ'
PROBE = r'''
-- ===== CTL PROBE v2 (temporary test copy only) =====
_CTLCOUNT = 0
function _CTLlog(msg)
  pcall(function() print(msg) end)
  pcall(function() if _CTLLOG then _CTLLOG.Log("LUA", msg) end end)
  pcall(function()
    local f = io.open("/sdcard/ctl.txt", "a")
    if f then f:write(msg .. "\n"); f:close() end
  end)
end
function _CTLprobe(tag)
  _CTLlog("[CTL] ===== " .. tostring(tag) .. " =====")
  local gs = _CTLGS
  if not gs then _CTLlog("[CTL] no GameStateService") return end
  for i = 0, 5 do
    local ok, v = pcall(function() return gs.GetControllerSide(i) end)
    _CTLlog("[CTL] GetControllerSide(" .. i .. ") ok=" .. tostring(ok) .. " v=" .. tostring(v))
  end
  local o1, v1 = pcall(function() return gs.IsGamepadControllerConnected() end)
  _CTLlog("[CTL] IsGamepadControllerConnected ok=" .. tostring(o1) .. " v=" .. tostring(v1))
  local o2, v2 = pcall(function() return gs.HasChangedControllers() end)
  _CTLlog("[CTL] HasChangedControllers ok=" .. tostring(o2) .. " v=" .. tostring(v2))
  local o3, v3 = pcall(function() return gs.GetPreferedControllerId(1) end)
  _CTLlog("[CTL] GetPreferedControllerId(1) ok=" .. tostring(o3) .. " v=" .. tostring(v3))
end
function _CTLset()
  local gs = _CTLGS
  if not gs then return end
  _CTLlog("[CTL] ===== SET controller 1 -> side 1 =====")
  local ok, v = pcall(function() return gs.SetControllerSide(1, 1) end)
  _CTLlog("[CTL] SetControllerSide(1,1) ok=" .. tostring(ok) .. " v=" .. tostring(v))
  local ok2, v2 = pcall(function() return gs.SetHomeController(1, 0, false) end)
  _CTLlog("[CTL] SetHomeController(1,0,false) ok=" .. tostring(ok2) .. " v=" .. tostring(v2))
  for i = 0, 5 do
    local o3, v3 = pcall(function() return gs.GetControllerSide(i) end)
    _CTLlog("[CTL] after GetControllerSide(" .. i .. ") ok=" .. tostring(o3) .. " v=" .. tostring(v3))
  end
end
function _CTLtick(tag)
  _CTLCOUNT = _CTLCOUNT + 1
  local n = _CTLCOUNT
  if n == 1 then _CTLprobe("n1-" .. tostring(tag)) end
  if n == 2 then _CTLprobe("n2-" .. tostring(tag)) end
  if n == 3 then _CTLset() end
  if n == 4 or n == 8 or n == 16 or n == 32 then _CTLprobe("n" .. tostring(n) .. "-" .. tostring(tag)) end
end
-- ===== END CTL PROBE v2 =====
'''

def patch(path, old, add, before=True):
    s = open(path, encoding='utf-8', errors='ignore').read()
    if old not in s:
        print('ANCHOR MISSING in', path); return False
    s = s.replace(old, (add + old) if before else (old + add), 1)
    open(path, 'w', encoding='utf-8').write(s)
    print('patched', path, 'new size', len(s))
    return True

sc = 'data_only/data/data/ux/flows/ingameflow/huds/ScoreClock/ScoreClock.lua'
if patch(sc, 'function ScoreClock:new(init)', PROBE, before=True):
    patch(sc, '    TeamService = o.api("TeamService")\n  }\n',
          '    TeamService = o.api("TeamService")\n  }\n'
          '  pcall(function()\n'
          '    local ok, s = pcall(function() return o.api("GameStateService") end)\n'
          '    if ok then _CTLGS = s end\n'
          '    local ok2, l = pcall(function() return o.api("LoggingService") end)\n'
          '    if ok2 then _CTLLOG = l end\n'
          '    _CTLprobe("new")\n'
          '  end)\n', before=False)
    patch(sc, 'function ScoreClock:handleEvent(eventType, data)\n', '  pcall(_CTLtick, "evt")\n', before=False)
    patch(sc, 'function ScoreClock:updateGameTime(subtype, hideshow, subtypestr, msg)\n', '  pcall(_CTLtick, "time")\n', before=False)

mt = 'data_only/data/data/ux/flows/mainflow/gamemodes/pregame/PlayMatch/Match.lua'
FE = r'''
    -- CTL PRE-MATCH: give the away side a second controller
    pcall(function()
      local gs = o.services.gameState
      print("[CTLFE] pre GetControllerSide(0)=" .. tostring(gs.GetControllerSide(0)) .. " (1)=" .. tostring(gs.GetControllerSide(1)))
      local ok, v = pcall(function() return gs.SetControllerSide(1, 1) end)
      print("[CTLFE] SetControllerSide(1,1) ok=" .. tostring(ok) .. " v=" .. tostring(v))
    end)
'''
patch(mt, '    else\n       --111\n    end\n', FE, before=False)
INJ
python3 inject_ctl.py || fail "probe injection failed"
adb push data_only/data/data/ux/flows/ingameflow/huds/ScoreClock/ScoreClock.lua /sdcard/Android/data/com.ea.gp.fifaworld/data/ux/flows/ingameflow/huds/ScoreClock/ScoreClock.lua || true
adb push data_only/data/data/ux/flows/mainflow/gamemodes/pregame/PlayMatch/Match.lua /sdcard/Android/data/com.ea.gp.fifaworld/data/ux/flows/mainflow/gamemodes/pregame/PlayMatch/Match.lua || true
adb shell "grep -c 'CTL PROBE' /sdcard/Android/data/com.ea.gp.fifaworld/data/ux/flows/ingameflow/huds/ScoreClock/ScoreClock.lua" | tee probe_injected.txt || true
rm -rf data_only

echo "=== PHASE B: probed data ==="
adb shell am force-stop com.ea.gp.fifaworld || true
sleep 3
adb logcat -c || true
timeout 260 adb logcat -v time > logcat.txt &
LOGPID=$!
adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 3
echo "pidB: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')"
sleep 35
adb exec-out screencap -p > b1.png || true
sleep 20
adb exec-out screencap -p > b2.png || true
sleep 20
adb exec-out screencap -p > b3.png || true
echo "aliveB: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')"
kill $LOGPID 2>/dev/null || true
adb logcat -d -v time > logcat_dump.txt || true

echo "=== probe output file ==="
adb shell cat /sdcard/ctl.txt 2>&1 | tr -d '\r' | tee ctl_file.txt || true

echo "=== probe lines in logcat ==="
grep -h -E '\[CTL' logcat.txt logcat_dump.txt | head -200 | tee ctl.txt || true

echo "=== game log files ==="
adb shell "find /sdcard/Android/data/com.ea.gp.fifaworld -maxdepth 3 \( -name '*.log' -o -name 'log_*.txt' -o -name '*.txt' \) 2>/dev/null" | tr -d '\r' | tee logfiles.txt || true
for f in $(adb shell "find /sdcard/Android/data/com.ea.gp.fifaworld/logs -type f 2>/dev/null" | tr -d '\r'); do
  echo "----- FILE $f -----"
  adb shell "tail -100 '$f'" 2>&1 | tr -d '\r' | head -100
done | tee gamelogs.txt || true

echo "=== PHASE B tail ==="
tail -80 logcat_dump.txt | tee phaseB_tail.txt || true
echo "=== PHASE B crash lines ==="
grep -i -E 'FATAL|beginning of crash|has died|Force finishing|ANR |AndroidRuntime|signal 11|SIGSEGV|libfifa' logcat_dump.txt | head -40 | tee phaseB_crash.txt || true
echo "=== phase B engine markers ==="
grep -i -E 'StartHalf|IniLoad|SetTeam\(\)|CommitKitSelect|controller' logcat_dump.txt | head -60 | tee phaseB_markers.txt || true

echo "=== SUMMARY ==="
echo "SDK=$(cat sdk.txt 2>/dev/null)"
echo "INSTALL=$(grep -o 'Success' install.txt | head -1)"
echo "ALIVE_A=$(grep -c . phaseA_tail.txt 2>/dev/null)"
echo "CTL_FILE_LINES=$(wc -l < ctl_file.txt 2>/dev/null)"
echo "CTL_LOGCAT_LINES=$(wc -l < ctl.txt 2>/dev/null)"
echo "INI=$(grep -o 'user.ini nKeys\[[0-9]*\]' logcatA_dump.txt | head -1)"
echo "MATCH_A=$(grep -c 'StartHalf' logcatA_dump.txt 2>/dev/null)"
echo "MATCH_B=$(grep -c 'StartHalf' logcat_dump.txt 2>/dev/null)"
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit "$FAIL"
