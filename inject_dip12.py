import sys, io
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'DIP12' in s:
    print('ALREADY'); sys.exit(0)
i = s.rfind('return MainFlow')
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- DIP12
do
  local __d12 = MainFlow.new
  MainFlow.new = function(self, init)
    local o = __d12(self, init)
    pcall(function()
      local svc
      pcall(function() svc = o.api("DebugConsoleService") end)
      if not svc then o:showPopupWithOkButton("DIP12", "nosvc") return end
      local L = {}
      local function add(k, f)
        local ok, v = pcall(f)
        L[#L+1] = k .. "=" .. (ok and tostring(v) or ("E:" .. tostring(v)))
        pcall(function() print("DIP12 " .. k .. " = " .. tostring(v)) end)
      end
      add("av", function() return svc.IsConsoleAvailable() end)
      add("d1", function() return svc.ExecCommand("DIRECTIP_HOST 1") end)
      add("d2", function() return svc.ExecCommand("DIRECTIP_ADDR 10.0.2.2") end)
      add("d3", function() return svc.ExecCommand("DIRECTIP_PORT 3600") end)
      add("d4", function() return svc.ExecCommand("directip") end)
      pcall(function() print("DIP12 LINE " .. table.concat(L, " ")) end)
      o:showPopupWithOkButton("DIP12", table.concat(L, " "))
      pcall(function() svc.ExecCommand("restart") end)
    end)
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print('DIP12_INJECTED')
