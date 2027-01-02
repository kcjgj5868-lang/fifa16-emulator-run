import sys, io
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'DIP10' in s:
    print('ALREADY'); sys.exit(0)
i = s.rfind('return MainFlow')
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- DIP10
do
  local __d10 = MainFlow.new
  MainFlow.new = function(self, init)
    local o = __d10(self, init)
    pcall(function()
      local svc
      pcall(function() svc = o.api("DebugConsoleService") end)
      if not svc then o:showPopupWithOkButton("DIP10", "nosvc") return end
      local L = {}
      local function cut(v)
        local t = tostring(v)
        if #t > 12 then t = string.sub(t, 1, 12) end
        return t
      end
      local function add(k, f)
        local ok, v = pcall(f)
        local t = ok and cut(v) or ("E:" .. cut(v))
        L[#L+1] = k .. "=" .. t
        pcall(function() print("DIP10 " .. k .. " = " .. tostring(v)) end)
      end
      add("av", function() return svc.IsConsoleAvailable() end)
      add("c1", function() return svc.ExecCommand("help") end)
      add("c2", function() return svc.ExecCommand("DIRECTIP_HOST 1") end)
      add("c3", function() return svc.ExecCommand("DIRECTIP_ADDR 10.0.2.2") end)
      add("c4", function() return svc.ExecCommand("DIRECTIP_PORT 3600") end)
      add("c5", function() return svc.ExecCommand("directip") end)
      add("av2", function() return svc.IsConsoleAvailable() end)
      pcall(function() print("DIP10 LINE " .. table.concat(L, " ")) end)
      o:showPopupWithOkButton("DIP10", table.concat(L, " "))
    end)
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print('DIP10_INJECTED')
