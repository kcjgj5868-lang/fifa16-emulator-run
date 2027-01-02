import sys, io, os, re
d = sys.argv[1]
if not os.path.isdir(d):
    print('NODIR ' + d); sys.exit(0)
for fn in sorted(os.listdir(d)):
    if not fn.endswith('.lua'):
        continue
    p = os.path.join(d, fn)
    try:
        s = io.open(p, 'r', encoding='latin-1').read()
    except Exception as e:
        print('READFAIL %s %s' % (fn, e)); continue
    if 'MK_' in s:
        continue
    ms = list(re.finditer(r'return\s+([A-Za-z_][A-Za-z0-9_]*)\s*$', s, re.M))
    if not ms:
        print('SKIP %s' % fn); continue
    name = ms[-1].group(1)
    i = ms[-1].start()
    tag = fn.replace('.lua', '')[:14]
    block = ('-- MK_%s\n' % tag) + '''do
  local __mk = %s.new
  if __mk then
    %s.new = function(self, init)
      local o = __mk(self, init)
      pcall(function() if o and o.showPopupWithOkButton then o:showPopupWithOkButton("MK", "%s") end end)
      return o
    end
  end
end
''' % (name, name, tag)
    io.open(p, 'w', encoding='latin-1').write(s[:i] + block + s[i:])
    print('INJ %s -> %s' % (fn, name))
print('DONE')
