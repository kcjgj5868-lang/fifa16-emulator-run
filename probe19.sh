#!/bin/bash
set -u
echo "=== extract data tree ==="
mkdir -p data_only
tar -xf pack.tar -C data_only data || echo TAR_FAIL
UXD=data_only/data/data/ux
find $UXD -name '*.lua' -o -name '*.nav' -o -name '*.vvm' -o -name '*.layout' -o -name '*.dd' -o -name '*.lreq' | sort > uxlist.txt || true
wc -l uxlist.txt
echo "=== pack ux tree ==="
tar -czf ux.tgz -C data_only/data/data ux || echo UXTAR_FAIL
ls -l ux.tgz
echo "=== extract libfifa.so from apk ==="
python3 - <<'PY'
import zipfile
z = zipfile.ZipFile('app.apk')
so = [n for n in z.namelist() if n.endswith('.so')]
print('SO_COUNT', len(so))
print('\n'.join(so[:40]))
pick = [n for n in so if 'fifa' in n.lower()]
if not pick:
    pick = [n for n in so if 'main' in n.lower()] or so[:1]
print('PICK', pick)
d = z.read(pick[0])
open('libfifa.so', 'wb').write(d)
print('LIBSIZE', len(d))
PY
ls -l libfifa.so
tar -czf libfifa.tgz libfifa.so || echo LIBTAR_FAIL
ls -l libfifa.tgz
echo "=== strings ==="
if command -v strings >/dev/null; then strings -n 4 libfifa.so > libstr_all.txt; else python3 - <<'PY'
import re
d = open('libfifa.so','rb').read()
out = []
cur = bytearray()
for b in d:
    if 32 <= b < 127:
        cur.append(b)
    else:
        if len(cur) >= 4: out.append(cur.decode('latin-1'))
        cur = bytearray()
if len(cur) >= 4: out.append(cur.decode('latin-1'))
open('libstr_all.txt','w').write('\n'.join(out))
PY
fi
wc -l libstr_all.txt
grep -i -E "direct|p2p|peer|invite|join|socket|matchmak|exchange|hostname|listen|bind|connect|udp|tcp|lan|adhoc|opponent" libstr_all.txt | sort -u | head -4000 > libstr.txt
wc -l libstr.txt
echo "=== lua/nav keyword hits ==="
grep -ril -E "directip|direct_ip|P2P|peer|opponent|invite|socket|host" $UXD 2>/dev/null | head -80 > lua_hits.txt || true
cat lua_hits.txt
echo "=== commit ==="
git config user.email "ci@local"; git config user.name "ci"
git add ux.tgz libfifa.tgz libstr.txt libstr_all.txt uxlist.txt lua_hits.txt 2>/dev/null
git commit -q -m "uxdump run" && git push -q origin HEAD:main && echo PUSHED || echo PUSH_FAIL
ls -l ux.tgz libfifa.tgz
exit 0
