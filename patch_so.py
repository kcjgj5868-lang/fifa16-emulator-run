import sys, hashlib, shutil
src = sys.argv[1]
dst = sys.argv[2]
OFF = 0xade9c0
BEFORE = bytes.fromhex('0f40bde8')  # placeholder, will read actual
PATCH = bytes.fromhex('0100a0e31eff2fe1')  # mov r0,#1 ; bx lr
d = bytearray(open(src, 'rb').read())
before = bytes(d[OFF:OFF+len(PATCH)])
shutil.copy(src, dst + '.bak')
d[OFF:OFF+len(PATCH)] = PATCH
open(dst, 'wb').write(d)
print('SRC %s md5 %s' % (src, hashlib.md5(open(src,'rb').read()).hexdigest()))
print('BAK %s.bak md5 %s' % (dst, hashlib.md5(open(dst+'.bak','rb').read()).hexdigest()))
print('PATCHED %s md5 %s' % (dst, hashlib.md5(open(dst,'rb').read()).hexdigest()))
print('OFFSET 0x%x' % OFF)
print('BEFORE ' + ' '.join('%02x' % b for b in before))
print('AFTER  ' + ' '.join('%02x' % b for b in PATCH))
