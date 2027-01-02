import io, sys, json
base = sys.argv[1]
qm = base + '/data/data/ux/flows/mainflow/gamemodes/QuickMatch/QuickMatch.nav'
pg = base + '/data/data/ux/flows/mainflow/gamemodes/pregame/PreGame.nav'

s = io.open(qm, 'r', encoding='latin-1').read()
n = s.count('"flow": "offline"')
s = s.replace('"flow": "offline"', '"flow": "online"')
io.open(qm, 'w', encoding='latin-1').write(s)
print('QM offline_count=%d online_now=%d' % (n, s.count('"flow": "online"')))

d = json.loads(io.open(pg, 'r', encoding='latin-1').read())

def warn(tag):
    return ["showWarning", [{"title": tag, "message": tag,
            "buttons": [{"label": "LTXT_CMN_OK", "clickEvents": ["array", "evt_hide_popup"]}]}]]

init = None
parent = None
def walk(node):
    global init, parent
    for c in node.get('states', []) or []:
        if c.get('name') == 'InitPregame':
            init = c
            parent = node
        walk(c)
walk(d)

if init is None or parent is None:
    print('PG_NO_INITPREGAME'); sys.exit(1)

tr = init.setdefault('transitions', [])
if not any(t.get('event') == 'online' for t in tr):
    tr.append({"event": "online", "targets": ["OnlineWait"]})
init['onEnter'] = [warn('PG-INITPREGAME')] + (init.get('onEnter') or [])

st = parent.get('states', [])
if not any(x.get('name') == 'OnlineWait' for x in st):
    st.append({
        "name": "OnlineWait",
        "onEnter": [
            warn('PG-ONLINEWAIT'),
            ["beginPrivateMatchFlow"]
        ],
        "onExit": [],
        "transitions": [
            {"event": "evt_on_opponent_ready", "targets": ["StartMatch"]},
            {"event": "evt_direct_ip_failed", "targets": ["ExitPregame"]},
            {"event": "evt_cancel_waiting", "targets": ["ExitPregame"]}
        ]
    })
io.open(pg, 'w', encoding='latin-1').write(json.dumps(d, indent=4))
print('PG_ONLINE_WAIT_ADDED states=%d' % len(st))
