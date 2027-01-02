import sys, io
p = sys.argv[1]
s = io.open(p, 'r', encoding='latin-1').read()
if '"event":   "friendly"' in s:
    print('ALREADY'); sys.exit(0)
key = '"targets": ["InitRealSeasonsMatchMaking"]'
i = s.find(key)
if i < 0:
    print('NO_ANCHOR'); sys.exit(1)
j = s.find(']', i + len(key))
if j < 0:
    print('NO_CLOSE'); sys.exit(1)
head = s[:j].rstrip()
tail = s[j:]
add = ',\n\t\t\t\t{\n\t\t\t\t\t"event":   "friendly",\n\t\t\t\t\t"targets": ["InitRealSeasonsMatchMaking"]\n\t\t\t\t}\n\t\t\t\t'
s = head + add + tail
io.open(p, 'w', encoding='latin-1').write(s)
print('NAV_FRIENDLY_ADDED at %d size %d' % (j, len(s)))
