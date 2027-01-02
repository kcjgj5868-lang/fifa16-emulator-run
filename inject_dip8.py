import sys, io
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'DIP8' in s:
    print('ALREADY'); sys.exit(0)
m = 'return MainFlow'
i = s.rfind(m)
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- DIP8
do
  local __d8 = MainFlow.new
  MainFlow.new = function(self, init)
    local o = __d8(self, init)
    pcall(function()
      local svc
      pcall(function() svc = o.api("DebugConsoleService") end)
      local avail = "no"
      local sent = 0
      if svc then
        pcall(function() avail = tostring(svc.IsConsoleAvailable()) end)
        if avail == "true" then
          local cmds = {
            "DIRECTIP_HOST 1", "DIRECTIP_PORT 3600", "DIRECTIP_ADDR 10.0.2.2",
            "directip", "directip host", "showconsole", "memdump"
          }
          for i = 1, #cmds do
            local ok = pcall(function() svc.ExecCommand(cmds[i]) end)
            if ok then sent = sent + 1 end
          end
        end
      end
      o:showPopupWithOkButton("DIP8", "svc=" .. (svc and "1" or "0") .. " avail=" .. avail .. " sent=" .. tostring(sent))
    end)
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print('DIP8_INJECTED')
