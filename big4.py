#!/usr/bin/env python3
"""Minimal EA BIG4 archive reader/rebuilder (FIFA 16 mobile OBB).

Layout (verified against main.13.com.ea.gp.fifaworld.obb):
  char[4]  "BIG4"
  u32be    archive size field (value in the shipped archive does NOT equal the
           real file size; it is preserved verbatim on rebuild)
  u32be    file count
  u32be    first-file-offset field (= end of the file table + 8 in the shipped file)
  repeat file count:
    u32be  data offset
    u32be  data length
    char[] name, NUL terminated, '\' separators, no padding
  then data blocks, each starting at an offset aligned to 64 bytes, zero padded

Usage:
  big4.py list    ARCHIVE
  big4.py verify  ARCHIVE
  big4.py rebuild SRC DST [--align N] [--reverse] [--preserve-slack]
  big4.py compare ORIG REBUILT
"""
import sys, struct, hashlib, os

def parse(path):
    with open(path, 'rb') as f:
        head = f.read(16)
        if head[:4] != b'BIG4':
            raise SystemExit('not a BIG4 archive: %r' % head[:4])
        arc, nfiles, first_off = struct.unpack('>3I', head[4:16])
        pos = 16
        recs = []
        f.seek(pos)
        for _ in range(nfiles):
            off, ln = struct.unpack('>2I', f.read(8))
            name = bytearray()
            while True:
                c = f.read(1)
                if not c or c == b'\x00':
                    break
                name += c
            recs.append((off, ln, bytes(name)))
            pos = f.tell()
        return dict(arc=arc, nfiles=nfiles, first_off=first_off, table_end=pos, recs=recs, size=os.path.getsize(path))

def cmd_list(a):
    p = parse(a)
    print('files=%d arc_size_field=%d first_off_field=%d table_end=%d size=%d'
          % (p['nfiles'], p['arc'], p['first_off'], p['table_end'], p['size']))
    for off, ln, name in p['recs']:
        print('%d\t%d\t%s' % (off, ln, name.decode('latin1')))

def cmd_verify(a):
    p = parse(a)
    bad = 0
    prev_end = 0
    for off, ln, name in p['recs']:
        if off % 64 or off < p['table_end'] or off + ln > p['size'] or off < prev_end:
            bad += 1
            if bad <= 5:
                print('BAD %s off=%d len=%d table_end=%d size=%d' % (name.decode('latin1'), off, ln, p['table_end'], p['size']))
        prev_end = off + ln
    print('files=%d bad=%d last_end=%d size=%d ok=%s'
          % (p['nfiles'], bad, prev_end, p['size'], bad == 0 and prev_end == p['size']))

def cmd_cat(archive, name):
    p = parse(archive)
    key = name.encode('latin1')
    for off, ln, nm in p['recs']:
        if nm == key:
            with open(archive, 'rb') as f:
                f.seek(off)
                sys.stdout.buffer.write(f.read(ln))
            return 0
    raise SystemExit('not found: %s' % name)

def _rebuild(src, dst, align=64, reverse=False, preserve_slack=False, replace=None):
    p = parse(src)
    repl = {}
    if replace:
        for spec in replace:
            nm, path = spec.split('=', 1)
            repl[nm.encode('latin1')] = open(path, 'rb').read()
    order = list(reversed(p['recs'])) if reverse else list(p['recs'])
    tbl_len = sum(8 + len(n) + 1 for _, _, n in order)
    cur = ((16 + tbl_len + align - 1) // align) * align
    layout = []
    for src_off, ln, name in order:
        if name in repl:
            ln = len(repl[name])
        layout.append((cur, src_off, ln, name))
        cur = ((cur + ln + align - 1) // align) * align
    tbl = bytearray()
    for dst_off, src_off, ln, name in layout:
        tbl += struct.pack('>2I', dst_off, ln) + name + b'\x00'
    first = ((16 + len(tbl) + align - 1) // align) * align
    first_off_field = len(tbl) + 16 + 8
    total = layout[-1][0] + layout[-1][2]
    with open(src, 'rb') as f, open(dst, 'wb') as g:
        g.write(b'BIG4' + struct.pack('>3I', p['arc'], p['nfiles'], first_off_field))
        g.write(bytes(tbl))
        gap = first - 16 - len(tbl)
        if preserve_slack:
            f.seek(16 + len(tbl))
            g.write(f.read(gap))
        else:
            g.write(b'\x00' * gap)
        pos = first
        for i, (dst_off, src_off, ln, name) in enumerate(layout):
            if name in repl:
                g.write(repl[name])
            else:
                f.seek(src_off)
                g.write(f.read(ln))
            pos += ln
            if i != len(layout) - 1:
                nxt = layout[i + 1][0]
                g.write(b'\x00' * (nxt - pos))
                pos = nxt
    print('rebuilt %s -> %s files=%d align=%d reverse=%s size=%d (source %d)'
          % (src, dst, len(layout), align, reverse, os.path.getsize(dst), p['size']))

def cmd_compare(orig, rebuilt):
    a = parse(orig)
    b = parse(rebuilt)
    print('orig files=%d size=%d | rebuilt files=%d size=%d' % (a['nfiles'], a['size'], b['nfiles'], b['size']))
    if a['nfiles'] != b['nfiles']:
        print('RESULT=FAIL file count differs')
        return 1
    ma = {n: (o, l) for o, l, n in a['recs']}
    mb = {n: (o, l) for o, l, n in b['recs']}
    if set(ma) != set(mb):
        print('RESULT=FAIL name set differs (%d vs %d)' % (len(ma), len(mb)))
        return 1
    differ = 0
    same_bytes = 0
    order_same = [n for o, l, n in a['recs']] == [n for o, l, n in b['recs']]
    with open(orig, 'rb') as fa, open(rebuilt, 'rb') as fb:
        for name in ma:
            oa, la = ma[name]
            ob, lb = mb[name]
            if la != lb:
                differ += 1
                if differ <= 5:
                    print('LEN DIFF %s %d vs %d' % (name.decode('latin1'), la, lb))
                continue
            fa.seek(oa); da = fa.read(la)
            fb.seek(ob); db = fb.read(lb)
            if da != db:
                differ += 1
                if differ <= 5:
                    print('DATA DIFF %s' % name.decode('latin1'))
            else:
                same_bytes += 1
    print('table_order_same=%s identical_files=%d differing_files=%d' % (order_same, same_bytes, differ))
    h1 = hashlib.md5(open(orig, 'rb').read()).hexdigest() if a['size'] < 0 else _md5(orig)
    h2 = _md5(rebuilt)
    print('md5 orig=%s rebuilt=%s identical_bytes=%s' % (h1, h2, h1 == h2))
    ok = differ == 0
    print('RESULT=%s' % ('PASS' if ok else 'FAIL'))
    return 0 if ok else 1

def _md5(path):
    h = hashlib.md5()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 23), b''):
            h.update(chunk)
    return h.hexdigest()

if __name__ == '__main__':
    cmd = sys.argv[1]
    args = sys.argv[2:]
    flags = {a: True for a in args if a.startswith('--')}
    pos = [a for a in args if not a.startswith('--')]
    def opt(name, default):
        if name in flags:
            i = args.index(name)
            return int(args[i + 1]) if name == '--align' else True
        return default
    if cmd == 'cat':
        sys.exit(cmd_cat(pos[0], pos[1]))
    if cmd == 'list':
        cmd_list(pos[0])
    elif cmd == 'verify':
        cmd_verify(pos[0])
    elif cmd == 'rebuild':
        reps = [args[i + 1] for i, a in enumerate(args) if a == '--replace']
        _rebuild(pos[0], pos[1], align=opt('--align', 64), reverse='--reverse' in flags, preserve_slack='--preserve-slack' in flags, replace=reps)
    elif cmd == 'compare':
        sys.exit(cmd_compare(pos[0], pos[1]))
    else:
        raise SystemExit(__doc__)
