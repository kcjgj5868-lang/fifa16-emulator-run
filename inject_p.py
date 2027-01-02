import sys, io
p = sys.argv[1]
tag = sys.argv[2]
cls = sys.argv[3]
call = sys.argv[4] if len(sys.argv) > 4 else ""
s = io.open(p, 'r', encoding='latin-1').read()
if ('-- ' + tag) in s:
    print('ALREADY'); sys.exit(0)
m = 'return ' + cls
i = s.rfind(m)
if i < 0:
    print('NO_MARKER'); sys.exit(1)
calllua = ''
if call == 'begin':
    calllua = 'local bok, be = pcall(function() o.services.Pregame.beginPrivateMatchFlow() end); r = r .. " begin=" .. (bok and "ok" or ("ERR:" .. tostring(be)))'
elif call == 'wait':
    calllua = 'local bok, be = pcall(function() o.services.Pregame.informWaitingOnOpponent() end); r = r .. " wait=" .. (bok and "ok" or ("ERR:" .. tostring(be)))'
elif call == 'accept':
    calllua = 'local bok, be = pcall(function() o.services.Pregame.enterAcceptInviteFlow() end); r = r .. " accept=" .. (bok and "ok" or ("ERR:" .. tostring(be)))'
block = '''-- ''' + tag + '''
do
  local __old = ''' + cls + '''.new
  ''' + cls + '''.new = function(self, init)
    local o = __old(self, init)
    pcall(function()
      local r = ""
      pcall(function() r = "pg=" .. (o.services.Pregame and "1" or "0") end)
      pcall(function() r = r .. " pcs=" .. tostring(o.services.Pregame.GetPrivateMatchConnectionState()) end)
      pcall(function() r = r .. " inpg=" .. tostring(o.services.Pregame.IsInPregameState()) end)
      pcall(function() r = r .. " side=" .. tostring(o.userSide) end)
      ''' + calllua + '''
      pcall(function() r = r .. " pcs2=" .. tostring(o.services.Pregame.GetPrivateMatchConnectionState()) end)
      o.nav.Event(nil, "evt_show_popup", {title = "''' + tag + '''", message = r,
        buttons = { {label = "LTXT_CMN_OK", clickEvents = {"evt_hide_popup"}} }})
    end)
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print(tag + '_INJECTED')
