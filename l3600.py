import socket, time
s = socket.socket()
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(('0.0.0.0', 3600))
s.listen(5)
s.settimeout(1.0)
end = time.time() + 260
out = open('nc3600.txt', 'w', buffering=1)
out.write('listening\n')
while time.time() < end:
    try:
        c, a = s.accept()
    except socket.timeout:
        continue
    out.write('CONNECT from %s\n' % str(a))
    c.settimeout(3)
    try:
        out.write('DATA %r\n' % c.recv(400))
    except Exception as e:
        out.write('recv_err %s\n' % e)
    c.close()
out.write('done\n')
