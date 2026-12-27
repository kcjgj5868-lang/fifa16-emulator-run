#!/bin/bash
# API 28 x86: second-controller probe v3.
# Single fresh first launch (SKIP_FE play-now), probe output through FOUR channels:
#   engine log (SetTeam), Lua log channel, files on disk, and the on-screen scoreboard.
set -u

FAIL=0
fail() { echo "FAIL: $*"; FAIL=1; }

echo "=== abilist ==="
adb shell getprop ro.product.cpu.abilist | tr -d '\r' | tee abilist.txt
adb shell getprop ro.build.version.sdk | tr -d '\r' | tee sdk.txt || true
if ! grep -q 'armeabi-v7a' abilist.txt; then echo "=== SKIP: armeabi-v7a missing ==="; exit 0; fi

echo "=== root ==="
adb root || true
adb wait-for-device
adb shell setenforce 0 || true
adb logcat -G 16M || true
adb logcat -c || true

echo "=== push obb ==="
adb shell mkdir -p /sdcard/Android/obb/com.ea.gp.fifaworld /sdcard/Android/data/com.ea.gp.fifaworld || true
mkdir -p obb_only
tar -xf pack.tar -C obb_only obb || true
adb push obb_only/obb/. /sdcard/Android/obb/com.ea.gp.fifaworld/ || true
rm -rf obb_only

echo "=== push data (with probe) ==="
mkdir -p data_only
tar -xf pack.tar -C data_only data || true
cat > inject_ctl.py <<'INJ'
PROBE = r'''
-- ===== CTL PROBE v3 (temporary test copy only) =====
_CTLCOUNT = 0
function _CTLlog(msg)
  pcall(function() print(msg) end)
  pcall(function() if _CTLLOG then _CTLLOG.Log("LUA", msg) end end)
  pcall(function()
    local paths = {"/sdcard/ctl.txt", "/data/local/tmp/ctl.txt", "/sdcard/Android/data/com.ea.gp.fifaworld/ctl.txt"}
    for i = 1, #paths do
      local f = io.open(paths[i], "a")
      if f then f:write(msg .. "\n"); f:close() end
    end
  end)
end
function _CTLshow(home, away, marker)
  pcall(function()
    if _CTLIM then
      _CTLIM.Publish("bnd_homeScore_text", tostring(home))
      _CTLIM.Publish("bnd_awayScore_text", tostring(away))
      _CTLIM.Publish("bnd_time_text", tostring(marker))
    end
  end)
end
function _CTLprobe(tag)
  local gs = _CTLGS
  local out = tag .. " "
  if not gs then _CTLlog("[CTL] no GameStateService"); _CTLshow(0, 0, "NOGS"); return end
  for i = 0, 3 do
    local ok, v = pcall(function() return gs.GetControllerSide(i) end)
    out = out .. "c" .. i .. "=" .. tostring(v) .. (ok and "" or "(err)") .. " "
  end
  local o1, v1 = pcall(function() return gs.IsGamepadControllerConnected() end)
  local o2, v2 = pcall(function() return gs.HasChangedControllers() end)
  out = out .. "pad=" .. tostring(v1) .. " changed=" .. tostring(v2)
  _CTLlog("[CTL] " .. out)
  _CTLshow(7, 7, "C0")
end
function _CTLset()
  local gs = _CTLGS
  if not gs then return end
  local ok, v = pcall(function() return gs.SetControllerSide(1, 1) end)
  local ok2, v2 = pcall(function() return gs.SetHomeController(1, 0, false) end)
  _CTLlog("[CTL] SET SetControllerSide(1,1) ok=" .. tostring(ok) .. " ret=" .. tostring(v) ..
          " SetHomeController(1,0,false) ok=" .. tostring(ok2) .. " ret=" .. tostring(v2))
  local o3, v3 = pcall(function() return gs.GetControllerSide(1) end)
  local o4, v4 = pcall(function() return gs.GetControllerSide(0) end)
  _CTLlog("[CTL] AFTER c0=" .. tostring(v4) .. " c1=" .. tostring(v3))
  _CTLshow(v4, v3, "C1")
end
function _CTLtick(tag)
  _CTLCOUNT = _CTLCOUNT + 1
  local n = _CTLCOUNT
  if n == 1 then _CTLprobe("n1-" .. tostring(tag)) end
  if n == 3 then _CTLset() end
  if n == 6 or n == 12 or n == 24 then _CTLprobe("n" .. tostring(n) .. "-" .. tostring(tag)) end
end
-- ===== END CTL PROBE v3 =====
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
          '    _CTLIM = o.im\n'
          '    local ok, s = pcall(function() return o.api("GameStateService") end)\n'
          '    if ok then _CTLGS = s end\n'
          '    local ok2, l = pcall(function() return o.api("LoggingService") end)\n'
          '    if ok2 then _CTLLOG = l end\n'
          '    _CTLlog("[CTL] BOOT probe alive gs=" .. tostring(_CTLGS ~= nil))\n'
          '    local ok3 = pcall(function() o.services.GameSetupService.SetTeam(0, 241) end)\n'
          '    _CTLlog("[CTL] BOOT SetTeam(0,241) ok=" .. tostring(ok3))\n'
          '    _CTLprobe("boot")\n'
          '  end)\n', before=False)
    patch(sc, 'function ScoreClock:handleEvent(eventType, data)\n', '  pcall(_CTLtick, "evt")\n', before=False)
    patch(sc, 'function ScoreClock:updateGameTime(subtype, hideshow, subtypestr, msg)\n', '  pcall(_CTLtick, "time")\n', before=False)

mt = 'data_only/data/data/ux/flows/mainflow/gamemodes/pregame/PlayMatch/Match.lua'
FE = r'''
    -- CTL PRE-MATCH
    pcall(function()
      local gs = o.services.gameState
      local a = tostring(gs.GetControllerSide(0))
      local b = tostring(gs.GetControllerSide(1))
      local ok, v = pcall(function() return gs.SetControllerSide(1, 1) end)
      print("[CTLFE] pre c0=" .. a .. " c1=" .. b .. " set ok=" .. tostring(ok) .. " ret=" .. tostring(v))
      pcall(function()
        local f = io.open("/sdcard/ctlfe.txt", "a")
        if f then f:write("[CTLFE] pre c0=" .. a .. " c1=" .. b .. " set ok=" .. tostring(ok) .. " ret=" .. tostring(v) .. "\n"); f:close() end
      end)
    end)
'''
patch(mt, '    else\n       --111\n    end\n', FE, before=False)
INJ
python3 inject_ctl.py || fail "probe injection failed"
adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
adb shell "grep -c 'CTL PROBE v3' /sdcard/Android/data/com.ea.gp.fifaworld/data/ux/flows/ingameflow/huds/ScoreClock/ScoreClock.lua" | tee probe_injected.txt || true
rm -rf data_only

echo "=== ini ==="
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
for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini /data/user/0/com.ea.gp.fifaworld/files/user.ini /data/user/0/com.ea.gp.fifaworld/user.ini ; do
  adb shell mkdir -p "$(dirname "$p")" || true
  adb push user_playnow.ini "$p" || true
done
for p in /sdcard/Android/data/com.ea.gp.fifaworld/test.ini /sdcard/Android/data/com.ea.gp.fifaworld/debug.ini ; do
  adb push user_playnow.ini "$p" || true
done
for f in platform.ini product.ini ; do adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true
adb shell rm -f /sdcard/ctl.txt /sdcard/ctlfe.txt /sdcard/Android/data/com.ea.gp.fifaworld/ctl.txt /data/local/tmp/ctl.txt || true

echo "=== install (fresh) ==="
adb uninstall com.ea.gp.fifaworld || true
adb install -r app.apk 2>&1 | tee install.txt
if grep -q 'Success' install.txt; then echo "INSTALL=SUCCESS"; else echo "INSTALL=FAILED"; fail "install failed"; fi
adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true

echo "=== run (first launch) ==="
adb logcat -c || true
timeout 400 adb logcat -v time 2>&1 | grep -v 'eglCodecCommon' > logcat_f.txt &
LOGPID=$!
adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 3
echo "pid: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')"
sleep 30
adb exec-out screencap -p > c1.png || true
sleep 25
adb exec-out screencap -p > c2.png || true
sleep 25
adb exec-out screencap -p > c3.png || true
echo "alive: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')"
kill $LOGPID 2>/dev/null || true
adb logcat -d -v time > logcat_dump.txt || true

echo "=== probe files ==="
for f in /sdcard/ctl.txt /sdcard/ctlfe.txt /sdcard/Android/data/com.ea.gp.fifaworld/ctl.txt /data/local/tmp/ctl.txt ; do
  echo "----- $f -----"
  adb shell cat "$f" 2>&1 | tr -d '\r' | head -80
done | tee ctl_file.txt || true

echo "=== [CTL] lines in logcat ==="
grep -h -E '\[CTL' logcat_f.txt logcat_dump.txt | head -100 | tee ctl.txt || true

echo "=== engine markers (SetTeam / StartHalf / IniLoad) ==="
grep -h -E 'SetTeam\(\)|StartHalf|IniLoad|CommitKitSelect|controller' logcat_dump.txt | head -60 | tee markers.txt || true

echo "=== crash lines ==="
grep -i -E 'FATAL|beginning of crash|has died|Force finishing|ANR |AndroidRuntime|signal 11|SIGSEGV|Lua error|attempt to' logcat_dump.txt | head -40 | tee crash.txt || true

echo "=== logcat tail ==="
tail -40 logcat_dump.txt | tee tail.txt || true

echo "=== game log files ==="
adb shell "find /sdcard/Android/data/com.ea.gp.fifaworld -maxdepth 3 -name '*.log' -o -maxdepth 3 -name 'log_*' -o -maxdepth 3 -name '*.txt'" | tr -d '\r' | tee logfiles.txt || true
for f in $(adb shell "find /sdcard/Android/data/com.ea.gp.fifaworld/logs -type f 2>/dev/null" | tr -d '\r'); do
  echo "----- FILE $f -----"
  adb shell "tail -80 '$f'" 2>&1 | tr -d '\r' | head -80
done | tee gamelogs.txt || true

echo "=== SUMMARY ==="
echo "INSTALL=$(grep -o 'Success' install.txt | head -1)"
echo "INI=$(grep -o 'user.ini nKeys\[[0-9]*\]' logcat_dump.txt | head -1)"
echo "MATCH=$(grep -c 'StartHalf' logcat_dump.txt 2>/dev/null)"
echo "SETTEAM=$(grep -c 'SetTeam() side is' logcat_dump.txt 2>/dev/null)"
echo "CTL_LOGCAT=$(wc -l < ctl.txt 2>/dev/null)"
echo "CTL_FILE=$(wc -l < ctl_file.txt 2>/dev/null)"
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit "$FAIL"
