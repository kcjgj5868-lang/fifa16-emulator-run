import sys, io
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'DIP7' in s:
    print('ALREADY'); sys.exit(0)
m = 'return MainFlow'
i = s.rfind(m)
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- DIP7
do
  local __d7 = MainFlow.new
  MainFlow.new = function(self, init)
    local o = __d7(self, init)
    pcall(function()
      local svc
      pcall(function() svc = o.api("DebugConsoleService") end)
      local n = 0
      if svc then
        local cmds = {
          "DIRECTIP_HOST 1", "DIRECTIP_PORT 3600", "DIRECTIP_ADDR 10.0.2.2",
          "directip host", "directip host 3600", "directip", "showconsole",
          "onln setinterface 10.0.2.2", "memdump"
        }
        for i = 1, #cmds do
          local ok = pcall(function() svc.ExecCommand(cmds[i]) end)
          if ok then n = n + 1 end
        end
      end
      o:showPopupWithOkButton("DIP7", "svc=" .. (svc and "1" or "0") .. " sent=" .. tostring(n))
    end)
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print('DIP7_INJECTED')
