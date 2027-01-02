import sys, io
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'DISP_INJECT' in s:
    print('ALREADY'); sys.exit(0)
m = 'return MainFlow'
i = s.rfind(m)
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- DISP_INJECT
do
  local __d = MainFlow.new
  MainFlow.new = function(self, init)
    local o = __d(self, init)
    pcall(function()
      local svc
      pcall(function() svc = o.api("DebugConsoleService") end)
      if svc then
        pcall(function() svc.ExecCommand("displaymemory full") end)
        pcall(function() svc.ExecCommand("memdump") end)
      end
    end)
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print('DISP_INJECTED')
