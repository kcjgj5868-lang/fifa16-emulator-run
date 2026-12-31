import struct, os
M1=b'ZQ7MARKERZQ7'; M2=b'ZQ7CTRLZQ7'; KEY=b'DIRECTIP_HOST'; KP=b'DIRECTIP_PORT'
rows=[]
for line in open('maps.txt'):
    p=line.split()
    if len(p)<5: continue
    a,b=p[0].split('-')
    rows.append((int(a,16), int(b,16), p[1], p[5] if len(p)>5 else ''))
ranges=[]
for f in sorted(os.listdir('.')):
    if f.startswith('dump_') and f.endswith('.bin'):
        try: st=int(f[5:-4],16)
        except ValueError: continue
        d=open(f,'rb').read()
        if d: ranges.append((st,d))
ranges.sort()
print('ANNO|DUMPS|%d ranges %d bytes' % (len(ranges), sum(len(d) for _,d in ranges)))
def scan(pat):
    out=[]
    for st,d in ranges:
        i=0
        while True:
            j=d.find(pat,i)
            if j<0: break
            out.append(st+j); i=j+1
    return out
c1=scan(M1); c2=scan(M2); c3=scan(KEY); c4=scan(KP)
print('ANNO|DIP_MARKER|%d occ %s' % (len(c1),' '.join(hex(x) for x in c1[:4])))
print('ANNO|CTRL_MARKER|%d occ %s' % (len(c2),' '.join(hex(x) for x in c2[:4])))
print('ANNO|KEYNAMES|DIRECTIP_HOST=%d DIRECTIP_PORT=%d' % (len(c3),len(c4)))
def seg(a,before,after):
    for st,d in ranges:
        if st<=a<st+len(d):
            off=a-st; s=max(0,off-before); e=min(len(d),off+after)
            return st+s, d[s:e]
    return None,None
if c1:
    a=c1[0]
    base,data=seg(a,0x120,0x1e0)
    if data is not None:
        for i in range(0,len(data),32):
            ch=data[i:i+32]
            txt=''.join(chr(c) if 32<=c<127 else '.' for c in ch)
            print('ANNO|WIN_%03x|%s' % (base+i-0x120, txt))
    lo,hi=a-0x400,a+0x400
    refs=[]
    for st,d in ranges:
        for off in range(0,len(d)-4,4):
            v=struct.unpack_from('<I',d,off)[0]
            if lo<=v<=hi: refs.append((st+off,v))
    print('ANNO|INREFS|%d refs into node window: %s' % (len(refs),' '.join('%s->%s'%(hex(r),hex(v)) for r,v in refs[:8])))
    print('ANNO|VERDICT|DIRECTIP_HOST value in memory at 0x%x' % a)
else:
    print('ANNO|VERDICT|marker absent again')
