import sys, io
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'DIP6A' in s:
    print('ALREADY'); sys.exit(0)
m = 'return MainFlow'
i = s.rfind(m)
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- DIP6A
do
  local __d6 = MainFlow.new
  MainFlow.new = function(self, init)
    local o = __d6(self, init)
    pcall(function()
      local svc
      pcall(function() svc = o.api("DebugConsoleService") end)
      local avail, reveal = "no", "no"
      if svc then
        pcall(function() avail = tostring(svc.IsConsoleAvailable()) end)
        pcall(function() reveal = tostring(svc.IsRevealMenuEnabled()) end)
        pcall(function() svc.EnableRevealMenu() end)
      end
      o:showPopupWithOkButton("DIP6A", "svc=" .. (svc and "1" or "0") .. " avail=" .. avail .. " reveal=" .. reveal)
    end)
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print('MF_INJECTED')
