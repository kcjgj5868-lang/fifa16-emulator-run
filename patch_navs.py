import io, sys
base = sys.argv[1]
qm = base + '/data/data/ux/flows/mainflow/gamemodes/QuickMatch/QuickMatch.nav'
mm = base + '/data/data/ux/flows/mainflow/gamemodes/pregame/matchmaking/matchmaking.nav'
pg = base + '/data/data/ux/flows/mainflow/gamemodes/fut/pregame/pregame.nav'

s = io.open(qm, 'r', encoding='latin-1').read()
n = s.count('"flow": "offline"')
s = s.replace('"flow": "offline"', '"flow": "online"')
io.open(qm, 'w', encoding='latin-1').write(s)
print('QM offline_count=%d online_now=%d' % (n, s.count('"flow": "online"')))

m = io.open(mm, 'r', encoding='latin-1').read()
if '"friendly"' not in m:
    i = m.find('"RedirectInitMatchMaking"')
    j = m.find('"transitions"', i)
    k = m.find('[', j)
    block = '''
								{
									"event":   "friendly",
									"cond":    ["==", ".gamemode", "real"],
									"targets": ["InitRealSeasonsMatchMaking"]
								},'''
    m = m[:k+1] + block + m[k+1:]
    io.open(mm, 'w', encoding='latin-1').write(m)
print('MM friendly=%d' % m.count('"friendly"'))

import re
p = io.open(pg, 'r', encoding='latin-1').read()
pat = re.compile(r'"event":(\s*)"online",(\s*)"targets":\s*\["TeamSelect"\]')
m2 = pat.search(p)
if m2:
    repl = '"event":%s"online",%s"targets": ["PendingPeer"]' % (m2.group(1), m2.group(2))
    p2 = p[:m2.start()] + repl + p[m2.end():]
    io.open(pg, 'w', encoding='latin-1').write(p2)
    print('PG_PATCHED online_target=PendingPeer at %d' % m2.start())
else:
    print('PG_PATTERN_MISSING')
