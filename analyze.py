import struct, sys, os

def load_maps():
    rows=[]
    for line in open('maps.txt'):
        p=line.split()
        if len(p)<6: continue
        a,b=p[0].split('-')
        rows.append((int(a,16), int(b,16), p[1], int(p[2],16), p[5]))
    return rows

rows=load_maps()
lib=[r for r in rows if r[4].endswith('libfifa.so')]
if not lib:
    print('ANNO|LIB_MAPS|NONE')
    sys.exit(0)
base=min(r[0]-r[3] for r in lib)
print('ANNO|LIB_BASE_CALC|0x%x ranges=%d' % (base, len(lib)))

ranges=[]
for f in sorted(os.listdir('.')):
    if f.startswith('dump_') and f.endswith('.bin'):
        try: st=int(f[5:-4],16)
        except ValueError: continue
        d=open(f,'rb').read()
        if d: ranges.append((st,d))
ranges.sort()
print('ANNO|DUMPS|%d ranges total=%d' % (len(ranges), sum(len(d) for _,d in ranges)))

# self-calibrate the load base from a string we know is in the file
probe=b'SetControllerSide\x00'
cal=None
for st,d in ranges:
    j=d.find(probe)
    if j>=0:
        cal=st+j-0x2488c09
        print('ANNO|CALIB|found at 0x%x base=0x%x delta_vs_calc=%d' % (st+j, cal, cal-base))
        break
if cal is None:
    print('ANNO|CALIB|NOT_FOUND')
else:
    base=cal

libso=open('libfifa.so','rb').read()

def cstr_off(v):
    off=v-base
    if off<0 or off>=len(libso): return None
    e=libso.find(b'\0', off)
    if e<0 or e-off>64: return None
    s=libso[off:e]
    if not s or any(c<32 or c>126 for c in s): return None
    return s.decode('latin1')

def word_at(addr):
    for st,d in ranges:
        if st<=addr<st+len(d)-3:
            return struct.unpack_from('<I', d, addr-st)[0]
    return None

def find_refs(rt):
    pat=struct.pack('<I', rt); hits=[]
    for st,d in ranges:
        i=0
        while True:
            j=d.find(pat,i)
            if j<0: break
            hits.append(st+j); i=j+1
    return hits

def exec_ranges():
    return [(r[0],r[1]) for r in lib if 'x' in r[2]]

def func_start(addr):
    for st,en in exec_ranges():
        if st<=addr<en:
            for back in range(0, 8192, 4):
                w=word_at(addr-back)
                if w is None: break
                if (w & 0xFFFF0000)==0xE92D0000 and (w & 0x4000):
                    return addr-back
            return None
    return None

targets=[('DIRECTIP_HOST',0x2469cba),('DIRECTIP_PORT',0x246a50d),('DIRECTIP_ADDR',0x2469d03),
         ('DirectIPEstablished',0x246a245),('evt_direct_ip_acquired',0x247fe10),
         ('SetControllerSide',0x2488c09),('IsConsoleAvailable',0x2488688)]

for name,off in targets:
    rt=base+off
    hits=find_refs(rt)
    print('ANNO|REF_%s|%d refs: %s' % (name, len(hits), ' '.join(hex(h) for h in hits[:8])[:180]))
    for h in hits[:2]:
        parts=[]
        for delta in (-8,-4,4,8):
            v=word_at(h+delta)
            if v is None: continue
            s=cstr_off(v)
            parts.append(('+%d=' % delta) + (s if s else hex(v)))
        print('ANNO|NBR_%s_%x|%s' % (name, h, ' '.join(parts)[:180]))
        f=func_start(h)
        if f: print('ANNO|FUNC_%s_%x|0x%x' % (name, h, f))

# binding-table hunt: entries pointing at a name string, look for names containing Direct
seen={}
for name,off in [('SetControllerSide',0x2488c09)]:
    for h in find_refs(base+off):
        for delta in (-4,4):
            v=word_at(h+delta)
            if v is None: continue
            seen.setdefault((h+delta), v)
print('ANNO|BIND_ENTRIES|%d' % len(seen))
