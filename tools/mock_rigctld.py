#!/usr/bin/env python3
# usage: python3 tools/mock_rigctld.py [port]   (default 4533; cqrlog config [TRX1] model=1 host=localhost RigCtldPort=4533 RunRigCtld=0 poll=500 ChkVfo=0)
# controllable fake rigctld (extended protocol, "+" commands). Control files (read on every command):
#   /tmp/rig_chunk  N  : send replies in N-byte chunks with 15 ms gaps (split lines)
#   /tmp/rig_delay  MS : delay each reply by MS milliseconds
#   /tmp/rig_errn   N  : every Nth get_freq answers RPRT -5
#   /tmp/rig_stop      : accept commands but never answer
#   /tmp/rig_closeafter N : close each client connection N seconds after it connected
import socket, threading, time, os, sys
PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 4533
cnt = {'f': 0}
def rd(name, default=0):
    try: return int(open(name).read().strip())
    except Exception: return default
def reply(cmd):
    n = cmd.lstrip('+;\\').split()[0] if cmd.strip() else ''
    if n in ('get_freq', 'f'):
        cnt['f'] += 1
        e = rd('/tmp/rig_errn')
        if e and cnt['f'] % e == 0: return "get_freq:\nRPRT -5\n"
        return "get_freq:\nFrequency: 7035000\nRPRT 0\n"
    if n in ('get_mode', 'm'): return "get_mode:\nMode: CW\nPassband: 500\nRPRT 0\n"
    if n in ('get_vfo', 'v'): return "get_vfo:\nVFO: VFOA\nRPRT 0\n"
    if n == 'dump_caps': return "dump_caps:\nCaps dump for model: 1\nModel name:\tDummy\nRPRT 0\n"
    if n == 'chk_vfo': return "chk_vfo:\nChkVFO: 0\nRPRT 0\n"
    return n + ":\nRPRT 0\n"
def send(c, data):
    ch = rd('/tmp/rig_chunk')
    if ch:
        b = data.encode()
        for i in range(0, len(b), ch):
            c.sendall(b[i:i+ch]); time.sleep(0.015)
    else:
        c.sendall(data.encode())
def handle(c):
    buf = b''
    ca = rd('/tmp/rig_closeafter')   # close the client connection N seconds after connect (rigctld dying)
    if ca: threading.Timer(ca, lambda: (c.shutdown(socket.SHUT_RDWR), c.close())).start()
    try:
        while True:
            d = c.recv(4096)
            if not d: break
            buf += d
            while b'\n' in buf:
                line, buf = buf.split(b'\n', 1)
                cmd = line.decode().strip()
                if os.path.exists('/tmp/rig_stop'): continue
                parts = [y if y.startswith('+') else '+' + y for y in cmd.replace(' +', '\n+').split('\n')]
                for p in parts:
                    dl = rd('/tmp/rig_delay')
                    if dl: time.sleep(dl / 1000.0)
                    send(c, reply(p))
    except Exception as e: print('err', e, flush=True)
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", PORT)); s.listen(5)
while True:
    c, a = s.accept(); print('conn', a, flush=True)
    threading.Thread(target=handle, args=(c,), daemon=True).start()
