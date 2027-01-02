import socket, select, time
ports = [3600, 3659, 25200, 42230]
socks = []
for p in ports:
    try:
        s = socket.socket()
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        s.bind(('0.0.0.0', p))
        s.listen(5)
        socks.append(s)
    except Exception as e:
        open('nc3600.txt', 'a').write('bind_fail %d %s\n' % (p, e))
out = open('nc3600.txt', 'a', buffering=1)
out.write('listening on %s\n' % ports)
end = time.time() + 300
while time.time() < end:
    try:
        r, _, _ = select.select(socks, [], [], 1.0)
    except Exception:
        break
    for s in r:
        try:
            c, a = s.accept()
        except Exception:
            continue
        out.write('CONNECT from %s on %s\n' % (str(a), s.getsockname()))
        c.settimeout(4)
        try:
            out.write('DATA %r\n' % c.recv(400))
        except Exception as e:
            out.write('recv_err %s\n' % e)
        c.close()
out.write('done\n')
