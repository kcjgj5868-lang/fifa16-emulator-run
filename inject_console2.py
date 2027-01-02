import sys, io
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'DIP_INJECT' in s:
    print('ALREADY'); sys.exit(0)
m = 'return MainFlow'
i = s.rfind(m)
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- DIP_INJECT
DIP_LOG_PATH = "/sdcard/Android/data/com.ea.gp.fifaworld/dip.txt"
function DIP_log(msg)
  pcall(function() print("[DIP] " .. tostring(msg)) end)
  pcall(function()
    local f = io.open(DIP_LOG_PATH, "a")
    if f then f:write(tostring(msg) .. "\\n"); f:flush(); f:close() end
  end)
end
function DIP_run(svc)
  local cmds = {
    "DIRECTIP_HOST", "DIRECTIP_ADDR", "DIRECTIP_PORT",
    "DIRECTIP_HOST 1", "DIRECTIP_ADDR 10.0.2.2", "DIRECTIP_PORT 25200",
    "directip ?", "help directip", "directip",
    "onln setinterface 10.0.2.2", "showconsole"
  }
  for i = 1, #cmds do
    local c = cmds[i]
    local a, b = pcall(function() return svc.ExecCommand(c) end)
    DIP_log("CMD [" .. c .. "] ok=" .. tostring(a) .. " ret=" .. tostring(b))
  end
  DIP_log("BATTERY_DONE")
end
do
  local __dip_new = MainFlow.new
  MainFlow.new = function(self, init)
    local o = __dip_new(self, init)
    local ok, err = pcall(function()
      DIP_log("MAINFLOW_NEW reached")
      local svc, e1
      local okapi = pcall(function() svc = o.api("DebugConsoleService") end)
      DIP_log("API ok=" .. tostring(okapi) .. " svc=" .. tostring(svc) .. " err=" .. tostring(e1))
      pcall(function()
        o:showPopupWithOkButton("DIP PROBE", "svc=" .. tostring(svc ~= nil))
      end)
      if svc then DIP_run(svc) end
    end)
    DIP_log("MAINFLOW_NEW ok=" .. tostring(ok) .. " err=" .. tostring(err))
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print('DIP_INJECTED')
