import sys, io
p = sys.argv[1]
cls = sys.argv[2]
tag = sys.argv[3]
s = io.open(p, 'r', encoding='latin-1').read()
if ('-- ' + tag) in s:
    print('ALREADY'); sys.exit(0)
m = 'return ' + cls
i = s.rfind(m)
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- ''' + tag + '''
do
  local __old = ''' + cls + '''.new
  ''' + cls + '''.new = function(self, init)
    local o = __old(self, init)
    pcall(function()
      local ok1 = pcall(function() o.nav.Event(nil, "evt_match_session_recieved") end)
      local ok2 = pcall(function() o.nav.Event(nil, "evt_on_opponent_ready") end)
      o.nav.Event(nil, "evt_show_popup", {title = "''' + tag + '''",
        message = "sess=" .. (ok1 and "ok" or "err") .. " ready=" .. (ok2 and "ok" or "err"),
        buttons = { {label = "LTXT_CMN_OK", clickEvents = {"evt_hide_popup"}} }})
    end)
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print(tag + '_INJECTED')
