import sys, io
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'DIP5_INJECT' in s:
    print('ALREADY'); sys.exit(0)
m = 'return MainFlow'
i = s.rfind(m)
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- DIP5_INJECT
do
  local function cv(v)
    local t = tostring(v)
    if string.len(t) > 30 then t = string.sub(t, 1, 30) end
    return t
  end
  local __dip5_new = MainFlow.new
  MainFlow.new = function(self, init)
    local o = __dip5_new(self, init)
    pcall(function()
      local parts = {}
      local svc, pg
      pcall(function() svc = o.api("DebugConsoleService") end)
      pcall(function() pg = o.services.Pregame end)
      parts[#parts+1] = "svc=" .. (svc and "1" or "0")
      parts[#parts+1] = "pg=" .. (pg and "1" or "0")
      if svc then
        local a, avail = pcall(function() return svc.IsConsoleAvailable() end)
        parts[#parts+1] = "avail=" .. cv(avail)
        pcall(function() svc.EnableRevealMenu() end)
        local b, rev = pcall(function() return svc.IsRevealMenuEnabled() end)
        parts[#parts+1] = "reveal=" .. cv(rev)
      end
      if pg then
        local c, st = pcall(function() return pg.GetPrivateMatchConnectionState() end)
        parts[#parts+1] = "pcs0=" .. cv(st)
        local d, inpg = pcall(function() return pg.IsInPregameState() end)
        parts[#parts+1] = "inpg=" .. cv(inpg)
        local e, r1 = pcall(function() return pg.beginPrivateMatchFlow() end)
        parts[#parts+1] = "begin=" .. (e and "ok" or "err")
        local f, st2 = pcall(function() return pg.GetPrivateMatchConnectionState() end)
        parts[#parts+1] = "pcs1=" .. cv(st2)
      end
      if svc then
        pcall(function() svc.ExecCommand("DIRECTIP_HOST 1") end)
        pcall(function() svc.ExecCommand("DIRECTIP_PORT 25200") end)
        pcall(function() svc.ExecCommand("directip") end)
        parts[#parts+1] = "cmds=sent"
      end
      o:showPopupWithOkButton("DIP5", table.concat(parts, " "))
    end)
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print('DIP5_INJECTED')
