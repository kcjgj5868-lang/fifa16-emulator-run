import io, sys
base = sys.argv[1]
qm = base + '/data/data/ux/flows/mainflow/gamemodes/QuickMatch/QuickMatch.nav'
mm = base + '/data/data/ux/flows/mainflow/gamemodes/pregame/matchmaking/matchmaking.nav'
s = io.open(qm, 'r', encoding='latin-1').read()
n = s.count('"flow": "offline"')
s = s.replace('"flow": "offline"', '"flow": "online"')
io.open(qm, 'w', encoding='latin-1').write(s)
print('QM offline_count=%d online_now=%d' % (n, s.count('"flow": "online"')))
m = io.open(mm, 'r', encoding='latin-1').read()
i = m.find('"RedirectInitMatchMaking"')
if i < 0:
    print('MM_NO_MARKER'); sys.exit(1)
j = m.find('"transitions"', i)
k = m.find('[', j)
block = '''
								{
									"event":   "friendly",
									"cond":    ["==", ".gamemode", "real"],
									"targets": ["InitRealSeasonsMatchMaking"]
								},'''
m2 = m[:k+1] + block + m[k+1:]
io.open(mm, 'w', encoding='latin-1').write(m2)
print('MM friendly_inserted=%d len_before=%d len_after=%d' % (m2.count('"friendly"'), len(m), len(m2)))
