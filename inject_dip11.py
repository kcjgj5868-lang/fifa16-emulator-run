import sys, io
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'DIP11' in s:
    print('ALREADY'); sys.exit(0)
i = s.rfind('return MainFlow')
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- DIP11
do
  local __d11 = MainFlow.new
  MainFlow.new = function(self, init)
    local o = __d11(self, init)
    pcall(function()
      local svc
      pcall(function() svc = o.api("DebugConsoleService") end)
      if not svc then o:showPopupWithOkButton("DIP11", "nosvc") return end
      local L = {}
      local function cut(v)
        local t = tostring(v)
        if #t > 14 then t = string.sub(t, 1, 14) end
        return t
      end
      local function add(k, f)
        local ok, v = pcall(f)
        local t = ok and cut(v) or ("E:" .. cut(v))
        L[#L+1] = k .. "=" .. t
        pcall(function() print("DIP11 " .. k .. " = " .. tostring(v)) end)
      end
      add("av", function() return svc.IsConsoleAvailable() end)
      add("sc", function() return svc.ExecCommand("showconsole") end)
      add("d1", function() return svc.ExecCommand("DIRECTIP_HOST 1") end)
      add("d2", function() return svc.ExecCommand("DIRECTIP_ADDR 10.0.2.2") end)
      add("d3", function() return svc.ExecCommand("DIRECTIP_PORT 3600") end)
      add("d4", function() return svc.ExecCommand("directip") end)
      add("d5", function() return svc.ExecCommand("directip 10.0.2.2 3600") end)
      add("on", function() return svc.ExecCommand("onln") end)
      pcall(function() print("DIP11 LINE " .. table.concat(L, " ")) end)
      o:showPopupWithOkButton("DIP11", table.concat(L, " "))
    end)
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print('DIP11_INJECTED')
