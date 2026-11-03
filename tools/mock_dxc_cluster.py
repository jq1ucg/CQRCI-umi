#!/usr/bin/env python3
"""
Mock DX cluster (telnet) for headless tests of CQRLOG's DXCluster window.

It accepts clients, sends a "login:" prompt, reads the login line and answers with a short welcome + prompt.
After that every NEW line appended to the inject file is sent to all connected clients as one line, so a test
decides exactly which spots appear and when (no random flood, unlike tools/mock_telnet_spots.py).

Usage:
    python3 tools/mock_dxc_cluster.py [port] [inject_file]     # defaults: 7300  /tmp/dxc_inject
    printf 'DX de JA1ABC:     7035.0  JA7DNO       CW CQ                          0556Z\n' >> /tmp/dxc_inject

cqrlog config (DB row cqrlog_config.config_file of the log, or ~/.config/cqrlog/<N>cqrlog.cfg):
    [DXCluster]
    Addr=127.0.0.1
    Port=7300
    Desc=Mock
    User=JQ1TST
    ConAfterRun=0
Then Window > DXCluster > Connect. Double clicking a spot line fills New QSO (TfrmNewQSO.NewQSOFromSpot).
Notes (see CLAUDE.md "ShowStatistic"): after a spot opens New QSO it covers the DXCluster window, so raise the
DXCluster window again (xdotool windowraise) before the next double click. Stop the mock by PID
(`ss -ltnp | grep :7300`), never with `pkill -f <name>` from a shell whose command line contains that name.
"""
import socket
import sys
import threading
import time

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 7300
INJECT = sys.argv[2] if len(sys.argv) > 2 else '/tmp/dxc_inject'
clients = []
lock = threading.Lock()


def client(conn):
    try:
        conn.sendall(b"login: ")
        conn.settimeout(10)
        try:
            conn.recv(256)
        except Exception:
            pass
        conn.settimeout(None)
        conn.sendall(b"\r\nHello, this is the mock cluster\r\nMOCK de CLUSTER >\r\n")
        with lock:
            clients.append(conn)
        while conn.recv(256):          # keep the connection open until the client goes away
            pass
    except Exception:
        pass
    finally:
        with lock:
            if conn in clients:
                clients.remove(conn)
        conn.close()


def injector():
    open(INJECT, 'a').close()
    pos = 0
    while True:
        with open(INJECT) as f:
            f.seek(0, 2)
            size = f.tell()
            if size < pos:             # file was truncated
                pos = 0
            f.seek(pos)
            data = f.read()
            pos = f.tell()
        for line in data.splitlines():
            if line.strip():
                with lock:
                    for c in list(clients):
                        try:
                            c.sendall((line + "\r\n").encode())
                        except Exception:
                            clients.remove(c)
        time.sleep(0.3)


def main():
    threading.Thread(target=injector, daemon=True).start()
    srv = socket.socket()
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(('127.0.0.1', PORT))
    srv.listen(5)
    print("mock DX cluster on 127.0.0.1:%d, inject file %s" % (PORT, INJECT), flush=True)
    while True:
        c, _ = srv.accept()
        threading.Thread(target=client, args=(c,), daemon=True).start()


if __name__ == '__main__':
    main()
