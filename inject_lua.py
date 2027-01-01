import sys, io
path = sys.argv[1]
src = io.open(path, 'r', encoding='latin-1').read()
if 'INJECT_TEST' in src:
    print('ALREADY'); sys.exit(0)
marker = 'return MainFlow'
i = src.rfind(marker)
if i < 0:
    print('NO_MARKER'); sys.exit(1)
block = '''-- INJECT_TEST
do
  local __orig_new = MainFlow.new
  MainFlow.new = function(self, init)
    local o = __orig_new(self, init)
    local ok, err = pcall(function()
      o:showPopupWithOkButton("INJECT TEST", "LUA CONTROL OK")
    end)
    print("INJECT_NEW_DONE ok=" .. tostring(ok) .. " err=" .. tostring(err))
    return o
  end
end
'''
out = src[:i] + block + src[i:]
io.open(path, 'w', encoding='latin-1').write(out)
print('INJECTED')
