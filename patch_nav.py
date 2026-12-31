import struct, sys, os, json
OBB = sys.argv[1]
f = open(OBB, 'r+b')
head = f.read(16)
assert head[:4] == b'BIG4', head[:4]
arc, nfiles, first_off = struct.unpack('>3I', head[4:16])
toc = {}
pos = 16
for i in range(nfiles):
    f.seek(pos)
    off, ln = struct.unpack('>2I', f.read(8))
    name = b''
    while True:
        c = f.read(1)
        if c == b'\x00': break
        name += c
    toc[name.decode('latin1')] = (pos, off, ln)
    pos = f.tell()
order = sorted(toc.values(), key=lambda v: v[1])
def avail(off):
    for p2, o2, l2 in order:
        if o2 > off: return o2 - off
    return os.path.getsize(OBB) - off

def edit(name, fn):
    if name not in toc:
        print('MISSING', name); return False
    pos, off, ln = toc[name]
    f.seek(off); data = f.read(ln)
    nd = fn(data)
    if nd is None:
        print('NOCHANGE', name); return False
    av = avail(off)
    print('%s: old=%d new=%d avail=%d' % (name, ln, len(nd), av))
    if len(nd) > av:
        print('NO_ROOM', name); return False
    f.seek(off); f.write(nd + b'\x00'*(av-len(nd)))
    f.seek(pos+4); f.write(struct.pack('>I', len(nd)))
    return True

MM = r'data\ux\flows\mainflow\gamemodes\pregame\matchmaking\matchmaking.nav'
PPF = r'data\ux\flows\mainflow\gamemodes\pregame\p2pexchange\p2pexchange.nav'
PG = r'data\ux\flows\mainflow\gamemodes\real\pregame\pregame.nav'
TGT = os.environ.get('NAVTARGET', 'Searching')

def mm(d):
    # compress whitespace to make room
    d2 = d.replace(b'"event":   ', b'"event": ').replace(b'"title":      ', b'"title": ').replace(b'"message":    ', b'"message": ')
    ins = b'"initial": {"targets": ["' + TGT.encode() + b'"]},'
    for nl in (b'\r\n', b'\n'):
        old = b'"unloadOverlay"]' + nl + b'\t\t\t],' + nl + b'\t\t\t"states":'
        if old in d2:
            new = b'"unloadOverlay"]' + nl + b'\t\t\t],' + nl + b'\t\t\t' + ins + nl + b'\t\t\t"states":'
            return d2.replace(old, new, 1)
    print('MM pattern not found'); return None

def pp(d):
    old = b'"targets": ["TeamExchangeRedirect"]'
    if old not in d:
        print('PP pattern not found'); return None
    return d.replace(old, b'"targets": ["WaitForTeamExchange"]', 1)

def pg(d):
    for nl in (b'\r\n', b'\n'):
        old = b'"event":   "offline",' + nl + b'                                    "targets": ["StartMatch"]'
        new = b'"event":   "offline",' + nl + b'                                    "targets": ["MatchMaking"]'
        if old in d:
            return d.replace(old, new, 1)
    print('PG pattern not found'); return None

mode=os.environ.get('NAVMODE','both')  # both|mm|pg|pp|none
if mode=='pp':
    TGT='P2PExchange'
print('NAVMODE=%s NAVTARGET=%s' % (mode,TGT))
ok1 = edit(MM, mm) if mode in ('both','mm','pp') else False
ok2 = edit(PG, pg) if mode in ('both','pg','pp') else False
ok3 = edit(PPF, pp) if mode=='pp' else False
if mode=='none': print('NAVMODE=none: no nav edits')
f.close()
print('DONE ok1=%s ok2=%s ok3=%s' % (ok1, ok2, ok3))
