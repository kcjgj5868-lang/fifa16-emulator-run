import sys, io, json
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'NAV_PRIV' in s:
    print('ALREADY'); sys.exit(0)
d = json.loads(s)
target = None
def walk(n):
    global target
    if n.get('name') == 'TeamSelect' and target is None:
        target = n
    for c in n.get('states', []) or []:
        walk(c)
for st in d.get('states', []):
    walk(st)
if target is None:
    print('NO_TEAMSEL'); sys.exit(1)
target['onEnter'] = [["beginPrivateMatchFlow"]]
out = json.dumps(d, indent=4)
io.open(p, 'w', encoding='latin-1').write(out)
print('NAV_PRIV_SET size %d' % len(out))
