import sys, io
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'KIT_INJECT' in s:
    print('ALREADY'); sys.exit(0)
m = 'return KitSelect'
i = s.rfind(m)
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- KIT_INJECT
do
  local __o = KitSelect.new
  KitSelect.new = function(self, init)
    local o = __o(self, init)
    local ok, err = pcall(function()
      o.nav.Event(nil, "evt_on_opponent_ready")
    end)
    print("KIT_INJECT_FIRED ok=" .. tostring(ok) .. " err=" .. tostring(err))
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print('KIT_INJECTED')
