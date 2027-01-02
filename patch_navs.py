import io, sys, json
base = sys.argv[1]
qm = base + '/data/data/ux/flows/mainflow/gamemodes/QuickMatch/QuickMatch.nav'
pg = base + '/data/data/ux/flows/mainflow/gamemodes/fut/pregame/pregame.nav'

s = io.open(qm, 'r', encoding='latin-1').read()
n = s.count('"flow": "offline"')
s = s.replace('"flow": "offline"', '"flow": "online"')
io.open(qm, 'w', encoding='latin-1').write(s)
print('QM offline_count=%d online_now=%d' % (n, s.count('"flow": "online"')))

p = io.open(pg, 'r', encoding='latin-1').read()
d = json.loads(p)
MARK = ['PlayOrSimSelect', 'PlayOrSim', 'TeamSelect', 'MatchMaking', 'PendingPeer', 'WaitingForOpponent', 'P2PExchange', 'KitSelect', 'StartMatch', 'FlowBranch']
found = []
def walk(node):
    nm = node.get('name')
    if nm in MARK:
        found.append(nm)
        tag = 'PG-' + nm.upper()[:12]
        act = ["showWarning", [{"title": tag, "message": tag,
               "buttons": [{"label": "LTXT_CMN_OK", "clickEvents": ["array", "evt_hide_popup"]}]}]]
        oe = node.get('onEnter') or []
        node['onEnter'] = [act] + oe
    for c in node.get('states', []) or []:
        walk(c)
for st in d.get('states', []):
    walk(st)
io.open(pg, 'w', encoding='latin-1').write(json.dumps(d, indent=4))
print('PG_MARKED %s' % ','.join(found))
