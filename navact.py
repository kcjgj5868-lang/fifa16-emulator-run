import sys, io, json
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if 'NAV_ACT' in s:
    print('ALREADY'); sys.exit(0)
d = json.loads(s)
ts = ks = None
def walk(n):
    global ts, ks
    if n.get('name') == 'TeamSelect' and ts is None: ts = n
    if n.get('name') == 'KitSelect' and ks is None: ks = n
    for c in n.get('states', []) or []: walk(c)
for st in d.get('states', []): walk(st)
if ts is None or ks is None:
    print('NO_STATES ts=%s ks=%s' % (ts is not None, ks is not None)); sys.exit(1)
ts['onEnter'] = [["showWarning", [{"title": "LTXT_POP_P2P_DISCONNECT", "message": "LTXT_POP_P2P_DISCONNECT_MESSAGE",
    "buttons": [{"label": "LTXT_CMN_OK", "clickEvents": ["array", "evt_hide_popup"]}]}]]]
ks['onEnter'] = [["createPrivateLobby"]]
out = json.dumps(d, indent=4)
io.open(p, 'w', encoding='latin-1').write(out)
print('NAV_ACT_SET size %d' % len(out))
