import struct, sys, os
MARK=b'ZQ7MARKERZQ7'
rows=[]
for line in open('maps.txt'):
    p=line.split()
    if len(p)<6: continue
    a,b=p[0].split('-')
    rows.append((int(a,16), int(b,16), p[1], int(p[2],16), p[5]))
ranges=[]
for f in sorted(os.listdir('.')):
    if f.startswith('dump_') and f.endswith('.bin'):
        try: st=int(f[5:-4],16)
        except ValueError: continue
        d=open(f,'rb').read()
        if d: ranges.append((st,d))
ranges.sort()
print('ANNO|DUMPS|%d ranges %d bytes' % (len(ranges), sum(len(d) for _,d in ranges)))
found=[]
for st,d in ranges:
    i=0
    while True:
        j=d.find(MARK,i)
        if j<0: break
        found.append(st+j); i=j+1
print('ANNO|MARKER|%d occurrences %s' % (len(found), ' '.join(hex(x) for x in found[:6])))
if not found:
    print('ANNO|VERDICT|marker never read into memory')
    sys.exit(0)
tgt=found[0]
pat=struct.pack('<I', tgt)
refs=[]
for st,d in ranges:
    i=0
    while True:
        j=d.find(pat,i)
        if j<0: break
        refs.append(st+j); i=j+1
print('ANNO|PTR_REFS|%d refs to 0x%x: %s' % (len(refs), tgt, ' '.join(hex(x) for x in refs[:8])))
for r in refs[:4]:
    for st,en,perm,off,path in rows:
        if st<=r<en:
            print('ANNO|REF_LOC_%x|in %s %s off=0x%x' % (r, perm, path, off))
            break
