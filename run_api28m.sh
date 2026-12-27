#!/bin/bash
# API 28 x86: second-controller probe v5.
# Normal boot to the main menu. Probe lives in the FE main-menu Lua (MainHub), which
# definitely loads, and reports values through the ENGINE log via SetTeam (proven channel).
# Then a tap sequence tries to start a match; the in-match ScoreClock probe reports again.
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

echo "=== push data (with probes) ==="
mkdir -p data_only
tar -xf pack.tar -C data_only data || true
cat > inject_ctl.py <<'INJ'
SC_PROBE = r'''
-- ===== CTL PROBE v4 (temporary test copy only) =====
_CTLCOUNT = 0
function _CTLlog(msg)
  pcall(function() print(msg) end)
  pcall(function() if _CTLLOG then _CTLLOG.Log("LUA", msg) end end)
  pcall(function()
    local paths = {"/sdcard/ctl.txt", "/data/local/tmp/ctl.txt"}
    for i = 1, #paths do
      local f = io.open(paths[i], "a")
      if f then f:write(msg .. "\n"); f:close() end
    end
  end)
end
function _CTLreport(gs, gsetup, label, value)
  pcall(function()
    _CTLlog("[CTL] report " .. label .. "=" .. tostring(value))
    if gsetup then gsetup.SetTeam(tonumber(value) or 99, 241) end
  end)
end
function _CTLprobe(tag, gs, gsetup)
  if not gs then _CTLlog("[CTL] no GameStateService"); return end
  _CTLlog("[CTL] probe " .. tag)
  for i = 0, 3 do
    local ok, v = pcall(function() return gs.GetControllerSide(i) end)
    _CTLlog("[CTL] GetControllerSide(" .. i .. ") ok=" .. tostring(ok) .. " v=" .. tostring(v))
    if gsetup then pcall(function() gsetup.SetTeam(tonumber(v) or 99, 241) end) end
  end
  local o1, v1 = pcall(function() return gs.IsGamepadControllerConnected() end)
  _CTLlog("[CTL] pad=" .. tostring(v1))
end
function _CTLtick(tag)
  _CTLCOUNT = _CTLCOUNT + 1
  local n = _CTLCOUNT
  if n == 1 then _CTLprobe("n1-" .. tostring(tag), _CTLGS, _CTLGSETUP) end
  if n == 3 then
    pcall(function()
      local ok, v = pcall(function() return _CTLGS.SetControllerSide(1, 1) end)
      _CTLlog("[CTL] SET SetControllerSide(1,1) ok=" .. tostring(ok) .. " ret=" .. tostring(v))
      _CTLprobe("after-set", _CTLGS, _CTLGSETUP)
    end)
  end
end
-- ===== END CTL PROBE v4 =====
'''

FE_PROBE = r'''
-- ===== FE CTL PROBE v4 (temporary test copy only) =====
function _FECtlLog(msg)
  pcall(function() print(msg) end)
  pcall(function()
    local f = io.open("/sdcard/ctlfe.txt", "a")
    if f then f:write(msg .. "\n"); f:close() end
  end)
end
function _FECtlRun(api)
  _FECtlLog("[CTLFE] start")
  local gs, gsetup
  local ok1, a = pcall(function() return api("GameStateService") end)
  if ok1 then gs = a end
  local ok2, b = pcall(function() return api("GameSetupService") end)
  if ok2 then gsetup = b end
  _FECtlLog("[CTLFE] gs=" .. tostring(gs ~= nil) .. " gsetup=" .. tostring(gsetup ~= nil))
  if not gs then return end
  _CTLGS = gs
  _CTLGSETUP = gsetup
  -- proof-of-life marker in the engine log
  if gsetup then pcall(function() gsetup.SetTeam(77, 241) end) end
  _FECtlLog("[CTLFE] marker SetTeam(77,241) sent")
  for i = 0, 3 do
    local ok, v = pcall(function() return gs.GetControllerSide(i) end)
    _FECtlLog("[CTLFE] GetControllerSide(" .. i .. ") ok=" .. tostring(ok) .. " v=" .. tostring(v))
    if gsetup then pcall(function() gsetup.SetTeam(tonumber(v) or 99, 241) end) end
  end
  local okp, pad = pcall(function() return gs.IsGamepadControllerConnected() end)
  _FECtlLog("[CTLFE] pad=" .. tostring(pad))
  local okc, chg = pcall(function() return gs.HasChangedControllers() end)
  _FECtlLog("[CTLFE] changed=" .. tostring(chg))
  local oks, sret = pcall(function() return gs.SetControllerSide(1, 1) end)
  _FECtlLog("[CTLFE] SetControllerSide(1,1) ok=" .. tostring(oks) .. " ret=" .. tostring(sret))
  local okh, hret = pcall(function() return gs.SetHomeController(1, 0, false) end)
  _FECtlLog("[CTLFE] SetHomeController(1,0,false) ok=" .. tostring(okh) .. " ret=" .. tostring(hret))
  for i = 0, 3 do
    local ok, v = pcall(function() return gs.GetControllerSide(i) end)
    _FECtlLog("[CTLFE] AFTER GetControllerSide(" .. i .. ") ok=" .. tostring(ok) .. " v=" .. tostring(v))
    if gsetup then pcall(function() gsetup.SetTeam(tonumber(v) or 99, 241) end) end
  end
  _FECtlLog("[CTLFE] done")
end
-- ===== END FE CTL PROBE v4 =====
'''

def patch(path, old, add, before=True):
    s = open(path, encoding='utf-8', errors='ignore').read()
    if old not in s:
        print('ANCHOR MISSING in', path); return False
    s = s.replace(old, (add + old) if before else (old + add), 1)
    open(path, 'w', encoding='utf-8').write(s)
    print('patched', path, 'new size', len(s))
    return True

# in-match probe
sc = 'data_only/data/data/ux/flows/ingameflow/huds/ScoreClock/ScoreClock.lua'
if patch(sc, 'function ScoreClock:new(init)', SC_PROBE, before=True):
    patch(sc, '    TeamService = o.api("TeamService")\n  }\n',
          '    TeamService = o.api("TeamService")\n  }\n'
          '  pcall(function()\n'
          '    local ok, s = pcall(function() return o.api("GameStateService") end)\n'
          '    if ok then _CTLGS = s end\n'
          '    local ok2, l = pcall(function() return o.api("LoggingService") end)\n'
          '    if ok2 then _CTLLOG = l end\n'
          '    local ok3, g2 = pcall(function() return o.api("GameSetupService") end)\n'
          '    if ok3 then _CTLGSETUP = g2 end\n'
          '    _CTLprobe("boot", _CTLGS, _CTLGSETUP)\n'
          '  end)\n', before=False)
    patch(sc, 'function ScoreClock:handleEvent(eventType, data)\n', '  pcall(_CTLtick, "evt")\n', before=False)

# FE main-menu probe
mh = 'data_only/data/data/ux/flows/mainflow/gamemodes/MainMenu/MainHub.lua'
if patch(mh, 'function MainHub:new(init)', FE_PROBE, before=True):
    patch(mh, '    SquadManagementService = o.api("SquadMgtService")\n  }\n',
          '    SquadManagementService = o.api("SquadMgtService")\n  }\n'
          '  pcall(function() _FECtlRun(o.api) end)\n', before=False)
INJ
python3 inject_ctl.py || fail "probe injection failed"
adb push data_only/data/. /sdcard/Android/data/com.ea.gp.fifaworld/ || true
adb shell "grep -c 'FE CTL PROBE v4' /sdcard/Android/data/com.ea.gp.fifaworld/data/data/ux/flows/mainflow/gamemodes/MainMenu/MainHub.lua" | tee probe_injected.txt || true
adb shell "grep -c 'CTL PROBE v4' /sdcard/Android/data/com.ea.gp.fifaworld/data/data/ux/flows/ingameflow/huds/ScoreClock/ScoreClock.lua" | tee probe_injected_sc.txt || true
rm -rf data_only

echo "=== ini ==="
cat > user_ctl.ini <<'INI'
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
for p in /sdcard/Android/data/com.ea.gp.fifaworld/user.ini /sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini /data/user/0/com.ea.gp.fifaworld/files/user.ini /data/user/0/com.ea.gp.fifaworld/user.ini ; do
  adb shell mkdir -p "$(dirname "$p")" || true
  adb push user_ctl.ini "$p" || true
done
for p in /sdcard/Android/data/com.ea.gp.fifaworld/test.ini /sdcard/Android/data/com.ea.gp.fifaworld/debug.ini ; do
  adb push user_ctl.ini "$p" || true
done
for f in platform.ini product.ini ; do adb push "$f" "/sdcard/Android/data/com.ea.gp.fifaworld/$f" || true ; done
adb shell 'chmod -R 777 /sdcard/Android/data/com.ea.gp.fifaworld' || true
adb shell rm -f /sdcard/ctl.txt /sdcard/ctlfe.txt /data/local/tmp/ctl.txt || true

echo "=== install (fresh) ==="
adb uninstall com.ea.gp.fifaworld || true
adb install -r app.apk 2>&1 | tee install.txt
if grep -q 'Success' install.txt; then echo "INSTALL=SUCCESS"; else echo "INSTALL=FAILED"; fail "install failed"; fi
adb shell pm grant com.ea.gp.fifaworld android.permission.READ_EXTERNAL_STORAGE || true
adb shell pm grant com.ea.gp.fifaworld android.permission.WRITE_EXTERNAL_STORAGE || true

echo "=== run ==="
adb logcat -c || true
timeout 500 adb logcat -v time 2>&1 | grep -v 'eglCodecCommon' > logcat_f.txt &
LOGPID=$!
adb shell am start -n com.ea.gp.fifaworld/.fifa || true
sleep 3
echo "pid: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')"

W=640; H=320
shot=0
shot_take() { shot=$((shot+1)); adb exec-out screencap -p > "m${shot}.png" || true; echo "m${shot} ($1)"; }

sleep 30
adb exec-out screencap > probe.raw || true
WW=$(python3 -c "import struct;d=open('probe.raw','rb').read(16);print(struct.unpack('<I',d[0:4])[0])" 2>/dev/null || echo 0)
HH=$(python3 -c "import struct;d=open('probe.raw','rb').read(16);print(struct.unpack('<I',d[4:8])[0])" 2>/dev/null || echo 0)
if [ "${WW:-0}" -ge 100 ] && [ "${HH:-0}" -ge 100 ]; then W=$WW; H=$HH; fi
echo "screen=${W}x${H}"
shot_take boot30
echo "--- fe probe file so far ---"
adb shell cat /sdcard/ctlfe.txt 2>&1 | tr -d '\r' | head -40 || true

sleep 20
shot_take menu50
adb shell cat /sdcard/ctlfe.txt 2>&1 | tr -d '\r' | head -40 || true

echo "=== first-run taps (start / age gate) ==="
adb shell input tap $(( W * 50 / 100 )) $(( H * 71 / 100 )) || true
sleep 14
shot_take tap_start
adb shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
sleep 12
shot_take tap_agree
adb shell input swipe $(( W * 72 / 100 )) $(( H * 55 / 100 )) $(( W * 72 / 100 )) $(( H * 35 / 100 )) 400 || true
sleep 2
adb shell input tap $(( W * 50 / 100 )) $(( H * 86 / 100 )) || true
sleep 14
shot_take tap_agree2
echo "--- ctlfe so far ---"
adb shell cat /sdcard/ctlfe.txt 2>&1 | tr -d '\r' | head -40 || true
adb shell input tap $(( W * 50 / 100 )) $(( H * 50 / 100 )) || true
sleep 12
shot_take tap_center
adb shell input tap $(( W * 50 / 100 )) $(( H * 90 / 100 )) || true
sleep 14
shot_take tap_bottom
echo "--- ctlfe after taps ---"
adb shell cat /sdcard/ctlfe.txt 2>&1 | tr -d '\r' | head -60 || true
echo "alive: $(adb shell pidof com.ea.gp.fifaworld | tr -d '\r')"

kill $LOGPID 2>/dev/null || true
adb logcat -d -v time > logcat_dump.txt || true

echo "=== probe files ==="
for f in /sdcard/ctlfe.txt /sdcard/ctl.txt /data/local/tmp/ctl.txt ; do
  echo "----- $f -----"
  adb shell cat "$f" 2>&1 | tr -d '\r' | head -60
done | tee ctl_file.txt || true

echo "=== SetTeam engine lines ==="
grep -h 'SetTeam() side is' logcat_f.txt logcat_dump.txt | head -60 | tee setteam.txt || true
echo "=== [CTL] lines ==="
grep -h -E '\[CTL' logcat_f.txt logcat_dump.txt | head -60 | tee ctl.txt || true
echo "=== engine markers ==="
grep -h -E 'StartHalf|IniLoad|CommitKitSelect' logcat_dump.txt | head -30 | tee markers.txt || true
echo "=== crash lines ==="
grep -i -E 'FATAL|beginning of crash|has died|Force finishing|ANR |AndroidRuntime|signal 11|SIGSEGV|Lua error|attempt to' logcat_dump.txt | head -30 | tee crash.txt || true

echo "=== SUMMARY ==="
echo "INSTALL=$(grep -o 'Success' install.txt | head -1)"
echo "INI=$(grep -o 'user.ini nKeys\[[0-9]*\]' logcat_dump.txt | head -1)"
echo "MATCH=$(grep -c 'StartHalf' logcat_dump.txt 2>/dev/null)"
echo "SETTEAM=$(grep -c 'SetTeam() side is' logcat_dump.txt 2>/dev/null)"
echo "CTLFE_FILE=$(adb shell wc -l /sdcard/ctlfe.txt 2>/dev/null | tr -d '\r' | awk '{print $1}')"
echo "RESULT=$([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit "$FAIL"
