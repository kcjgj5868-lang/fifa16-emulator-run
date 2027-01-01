import struct, sys, hashlib

OBB = sys.argv[1]
MODE = sys.argv[2] if len(sys.argv) > 2 else 'flip'
TARGET_INI = 'data\\iniData.big'

def toc(d, base=0):
    arc, nfiles, first = struct.unpack('>3I', d[base+4:base+16])
    assert d[base:base+4] == b'BIG4'
    pos = base + 16
    out = []
    for i in range(nfiles):
        off, ln = struct.unpack('>2I', d[pos:pos+8]); pos += 8
        e = d.index(b'\x00', pos)
        name = d[pos:e].decode('latin1'); pos = e + 1
        out.append((name, off, ln))
    return out

f = open(OBB, 'r+b')
head = f.read(16)
assert head[:4] == b'BIG4'
arc, nfiles, first = struct.unpack('>3I', head[4:16])
pos = 16
entry = None
for i in range(nfiles):
    f.seek(pos)
    off, ln = struct.unpack('>2I', f.read(8))
    name = b''
    while True:
        c = f.read(1)
        if c == b'\x00': break
        name += c
    if name.decode('latin1') == TARGET_INI:
        entry = (pos, off, ln)
    pos = f.tell()
if entry is None:
    print('MISSING_BIG'); sys.exit(1)
tocpos, off, ln = entry
f.seek(off); big = f.read(ln)
subs = toc(big, 0)
sub = [s for s in subs if s[0] == 'platform.ini'][0]
name, soff, slen = sub
data = big[soff:soff+slen]
open('platform_ini_orig.bin', 'wb').write(data)
print('PLATFORM_INI_LEN=%d MD5=%s' % (slen, hashlib.md5(data).hexdigest()))
print('OBB_MD5_BEFORE=%s' % hashlib.md5(open(OBB, 'rb').read()).hexdigest())

if MODE == 'dump':
    sys.exit(0)

if MODE == 'flip':
    needle = b'SKIP_BOOTFLOW = 0'
    repl = b'SKIP_BOOTFLOW = 1'
    i = data.find(needle)
    print('NEEDLE_AT=%d' % i)
    if i < 0:
        print('NEEDLE_MISSING'); sys.exit(1)
    new = data[:i] + repl + data[i+len(needle):]
    assert len(new) == len(data)
    big2 = big[:soff] + new + big[soff+slen:]
    assert len(big2) == len(big)
    f.seek(off); f.write(big2)
    f.flush(); f.close()
    print('ABS_OFFSET=%d' % (off + soff + i))
    print('OBB_MD5_AFTER=%s' % hashlib.md5(open(OBB, 'rb').read()).hexdigest())
    sys.exit(0)

print('UNKNOWN_MODE'); sys.exit(1)
