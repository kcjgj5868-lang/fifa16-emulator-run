import struct, sys, os
M1=b'ZQ7MARKERZQ7'   # DIRECTIP_HOST value
M2=b'ZQ7CTRLZQ7'     # LOGGING FILENAME value (control: ini definitely parsed)
KEY=b'DIRECTIP_HOST' # the key name itself (lives in libfifa rodata)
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
c1=scan(M1); c2=scan(M2); c3=scan(KEY)
print('ANNO|CTRL_MARKER|%d occ %s' % (len(c2),' '.join(hex(x) for x in c2[:5])))
print('ANNO|DIP_MARKER|%d occ %s' % (len(c1),' '.join(hex(x) for x in c1[:5])))
print('ANNO|KEYNAME|%d occ %s' % (len(c3),' '.join(hex(x) for x in c3[:5])))
if c2 and not c1:
    print('ANNO|VERDICT|ini IS read (control present), DIRECTIP_HOST value NOT read')
elif c1:
    print('ANNO|VERDICT|DIRECTIP_HOST value present in memory')
else:
    print('ANNO|VERDICT|control marker also absent - user.ini not parsed at this path')
def where(a):
    for s,e,perm,path in rows:
        if s<=a<e: return '%s %s' % (perm, path or '[anon]')
    return '?'
for tag,lst in (('REF_CTRL',c2),('REF_DIP',c1)):
    if not lst: continue
    tgt=lst[0]; pat=struct.pack('<I',tgt); refs=[]
    for st,d in ranges:
        i=0
        while True:
            j=d.find(pat,i)
            if j<0: break
            refs.append(st+j); i=j+1
    print('ANNO|%s|%d ptrs to 0x%x: %s' % (tag,len(refs),tgt,' '.join('%s@%s'%(hex(r),where(r)) for r in refs[:5])))
