import sys, io
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'DIP3_INJECT' in s:
    print('ALREADY'); sys.exit(0)
m = 'return MainFlow'
i = s.rfind(m)
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- DIP3_INJECT
do
  local function cut(v)
    local t = tostring(v)
    if t == nil then t = "nil" end
    if string.len(t) > 42 then t = string.sub(t, 1, 42) end
    return t
  end
  local __dip3_new = MainFlow.new
  MainFlow.new = function(self, init)
    local o = __dip3_new(self, init)
    pcall(function()
      local parts = {}
      local svc
      pcall(function() svc = o.api("DebugConsoleService") end)
      parts[#parts+1] = "S=" .. (svc and "1" or "0")
      local iook = false
      local wok = false
      pcall(function()
        iook = (io ~= nil)
        local f = io.open("/sdcard/Android/data/com.ea.gp.fifaworld/dip.txt", "w")
        if f then wok = true; f:close() end
      end)
      parts[#parts+1] = "io=" .. (iook and "1" or "0") .. " w=" .. (wok and "1" or "0")
      if svc then
        local function ex(c)
          local a, r = pcall(function() return svc.ExecCommand(c) end)
          if not a then return "ERR" end
          return cut(r)
        end
        parts[#parts+1] = "H[" .. ex("DIRECTIP_HOST") .. "]"
        parts[#parts+1] = "A[" .. ex("DIRECTIP_ADDR") .. "]"
        parts[#parts+1] = "P[" .. ex("DIRECTIP_PORT") .. "]"
        parts[#parts+1] = "d[" .. ex("directip") .. "]"
        parts[#parts+1] = "sH[" .. ex("DIRECTIP_HOST 1") .. "]"
        parts[#parts+1] = "sA[" .. ex("DIRECTIP_ADDR 10.0.2.2") .. "]"
      end
      o:showPopupWithOkButton("DIP3", table.concat(parts, " "))
    end)
    return o
  end
end
'''
io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
print('DIP3_INJECTED')
