import sys, io
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'FR_INJECT' in s:
    print('ALREADY'); sys.exit(0)
m = 'return FriendlyTeamSelect'
i = s.rfind(m)
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- FR_INJECT
do
  local __o = FriendlyTeamSelect.new
  FriendlyTeamSelect.new = function(self, init)
    local o = __o(self, init)
    local ok, err = pcall(function()
      local f = io.open("/sdcard/fr.txt", "a")
      if f then f:write("FR_NEW reached\\n"); f:close() end
      print("FR_INJECT_FIRED ok=" .. tostring(ok) .. " err=" .. tostring(err))
      o.nav.Event(nil, "evt_on_opponent_ready")
      local f2 = io.open("/sdcard/fr.txt", "a")
      if f2 then f2:write("FR_EVENT sent evt_on_opponent_ready\\n"); f2:close() end
    end)
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print('FR_INJECTED')
