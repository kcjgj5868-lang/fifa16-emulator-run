import struct, sys, os
OBB, DEST = sys.argv[1], sys.argv[2]
WANT = ['data\\ux\\flows\\mainflow\\gamemodes\\fut\\pregame\\pregame.nav',
        'data\\ux\\flows\\mainflow\\gamemodes\\pregame\\p2pexchange\\p2pexchange.nav',
        'data\\ux\\flows\\mainflow\\gamemodes\\fut\\play\\play.nav',
        'data\\ux\\flows\\mainflow\\gamemodes\\pregame\\matchmaking\\matchmaking.nav',
        'data\\ux\\flows\\mainflow\\gamemodes\\pregame\\matchmaking\\checkwifi.nav',
        'data\\ux\\flows\\mainflow\\gamemodes\\QuickMatch\\QuickMatch.nav']
f = open(OBB, 'rb')
head = f.read(16)
assert head[:4] == b'BIG4'
arc, nfiles, first = struct.unpack('>3I', head[4:16])
pos = 16
found = {}
for i in range(nfiles):
    f.seek(pos)
    off, ln = struct.unpack('>2I', f.read(8))
    name = b''
    while True:
        c = f.read(1)
        if c == b'\x00': break
        name += c
    nm = name.decode('latin1')
    nxt = f.tell()
    if nm in WANT:
        f.seek(off); found[nm] = f.read(ln)
    pos = nxt
for nm, data in found.items():
    rel = nm.replace('data\\ux\\', 'data/data/ux/').replace('\\', '/')
    out = os.path.join(DEST, rel)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    if nm.endswith('QuickMatch.nav'):
        before = data
        data = data.replace(b'"flow": "offline"', b'"flow": "online"')
        print('QMPATCH %s -> %s' % (b'offline' in before, b'"flow": "online"' in data))
    open(out, 'wb').write(data)
    print('WROTE %s %d' % (out, len(data)))
print('COUNT %d' % len(found))
