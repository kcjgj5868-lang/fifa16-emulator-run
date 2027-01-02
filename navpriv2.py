import sys, io, json
p = sys.argv[1]
act = sys.argv[2] if len(sys.argv) > 2 else 'createPrivateLobby'
s = io.open(p, 'r', encoding='latin-1').read()
d = json.loads(s)
ts = None
def walk(n):
    global ts
    if n.get('name') == 'TeamSelect' and ts is None: ts = n
    for c in n.get('states', []) or []: walk(c)
for st in d.get('states', []): walk(st)
if ts is None:
    print('NO_TEAMSEL'); sys.exit(1)
ts['onEnter'] = [[act]]
out = json.dumps(d, indent=4)
io.open(p, 'w', encoding='latin-1').write(out)
print('NAV_%s_SET size %d' % (act.upper(), len(out)))
