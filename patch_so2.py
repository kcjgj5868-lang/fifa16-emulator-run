import sys, hashlib, shutil
src = sys.argv[1]
dst = sys.argv[2]
OFF = 0x3cbcdc
PATCH = bytes.fromhex('0100a0e31eff2fe1')  # mov r0,#1 ; bx lr
d = bytearray(open(src, 'rb').read())
before = bytes(d[OFF:OFF+len(PATCH)])
shutil.copy(src, dst + '.bak')
d[OFF:OFF+len(PATCH)] = PATCH
open(dst, 'wb').write(d)
print('SRC md5 %s' % hashlib.md5(open(src,'rb').read()).hexdigest())
print('BAK md5 %s' % hashlib.md5(open(dst+'.bak','rb').read()).hexdigest())
print('PATCHED md5 %s' % hashlib.md5(open(dst,'rb').read()).hexdigest())
print('FUNCTION IsConsoleAvailable impl at 0x3cbcdc (reached via stub 0xade9bc registered for Lua method IsConsoleAvailable)')
print('OFFSET 0x%x' % OFF)
print('BEFORE ' + ' '.join('%02x' % b for b in before))
print('AFTER  ' + ' '.join('%02x' % b for b in PATCH))
