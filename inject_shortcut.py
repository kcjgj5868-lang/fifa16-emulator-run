import sys, io
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'SC_INJECT' in s:
    print('ALREADY'); sys.exit(0)
m = 'return MainHub'
i = s.rfind(m)
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- SC_INJECT
do
  local __sc = MainHub.new
  MainHub.new = function(self, init)
    local o = __sc(self, init)
    pcall(function()
      local ok, err = pcall(function() o.nav.Event(nil, "evt_shortcut_to_fut_online_friendly") end)
      o.nav.Event(nil, "evt_show_popup", {title = "SC", message = "fired=" .. (ok and "ok" or "err") .. " " .. tostring(err), buttons = { {label = "LTXT_CMN_OK", clickEvents = {"evt_hide_popup"}} }})
    end)
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print('SC_INJECTED')
