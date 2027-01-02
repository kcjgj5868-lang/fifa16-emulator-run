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
do
  local __dip_new = MainFlow.new
  MainFlow.new = function(self, init)
    local o = __dip_new(self, init)
    local ok, err = pcall(function()
      local f = io.open("/sdcard/dip.txt", "a")
      local function log(msg)
        if f then f:write(msg .. "\\n"); f:flush() end
        print("[DIP] " .. msg)
      end
      local svc
      local okapi, e1 = pcall(function() svc = o.api("DebugConsoleService") end)
      log("API ok=" .. tostring(okapi) .. " svc=" .. tostring(svc) .. " err=" .. tostring(e1))
      if not svc then return end
      local cmds = {
        "DIRECTIP_HOST", "DIRECTIP_ADDR", "DIRECTIP_PORT", "DIRECTIP_WARNING",
        "DIRECTIP_HOST 1", "DIRECTIP_ADDR 10.0.2.2", "DIRECTIP_PORT 25200",
        "directip", "directip host 25200", "directip client 10.0.2.2 25200",
        "onln setinterface 10.0.2.2", "showconsole"
      }
      for i = 1, #cmds do
        local c = cmds[i]
        local a, b = pcall(function() return svc.ExecCommand(c) end)
        local a2, b2 = pcall(function() return svc:ExecCommand(c) end)
        log("CMD [" .. c .. "] dot_ok=" .. tostring(a) .. " dot_ret=" .. tostring(b) ..
            " colon_ok=" .. tostring(a2) .. " colon_ret=" .. tostring(b2))
      end
      log("DONE")
    end)
    print("DIP_INJECT_NEW ok=" .. tostring(ok) .. " err=" .. tostring(err))
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print('DIP_INJECTED')
