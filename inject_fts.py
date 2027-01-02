import sys, io
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'DIP6B' in s:
    print('ALREADY'); sys.exit(0)
m = 'return FriendlyTeamSelect'
i = s.rfind(m)
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- DIP6B
do
  local __d6 = FriendlyTeamSelect.new
  FriendlyTeamSelect.new = function(self, init)
    local o = __d6(self, init)
    pcall(function()
      local pg, pcs, inpg, side = "no", "no", "no", "no"
      pcall(function() pg = o.services.Pregame and "1" or "0" end)
      pcall(function() pcs = tostring(o.services.Pregame.GetPrivateMatchConnectionState()) end)
      pcall(function() inpg = tostring(o.services.Pregame.IsInPregameState()) end)
      pcall(function() side = tostring(o.userSide) end)
      o.nav.Event(nil, "evt_show_popup", {title = "DIP6B", message = "pg=" .. pg .. " pcs=" .. pcs .. " inpg=" .. inpg .. " side=" .. side,
        buttons = { {label = "LTXT_CMN_OK", clickEvents = {"evt_hide_popup"}} }})
    end)
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print('FTS_INJECTED')
