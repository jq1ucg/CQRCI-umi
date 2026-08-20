#!/usr/bin/env python3
"""
Local mock DX-cluster/RBN telnet server, for load-testing cqrlog's
DXCluster/RBN Monitor spot-processing code without any real network access.

Listens on a TCP port and, for every client that connects, immediately
floods it with synthetic RBN-skimmer-style spot lines ("DX de CALL-#: ...")
as fast as possible for a configurable duration. This is useful for
reproducing timing-sensitive bugs in the telnet receive path (e.g. races
between the DXCluster worker thread and the main thread) that only show up
under a heavy, sustained burst of spots - the kind seen during contests or
big FT8 openings.

Usage:
    python3 tools/mock_telnet_spots.py [port] [--duration SECONDS] [--rate LINES_PER_BATCH]

Then point cqrlog at it instead of a real cluster/RBN server, e.g. in
~/.config/cqrlog/<N>cqrlog.cfg:

    [DXCluster]
    Addr=127.0.0.1
    Port=<port>
    Desc=LocalLoadTest
    ConAfterRun=1

    [Skimmer]
    QSLEnable=1

...then open Window > DXCluster and click Connect. See DEVENV.md for the
full headless (Xvfb) test setup this is meant to be used with.
"""
import argparse
import socket
import threading
import random
import time

CALLS = ["W4UTZ", "TN8GD", "AC3NT", "W9ZPL", "KQ4SCY", "K1EDR", "WA6GXQ", "XE1SWW",
         "AB8XG", "K0EWS", "HI3ADI", "OR7K", "IQ4JO", "DM1MB", "WD9DZV", "KC1ZDZ",
         "ND9M", "EI8LC", "CU6AB", "CO8CF", "WP4SZA", "8D81RI", "EC3A", "KN4RNO",
         "UI6O", "R9JAU", "K3IBM", "TJ1GD", "PD4RJ", "PT7PT", "JA1XYZ", "VK2ABC"]
SKIMMERS = ["K9LC-#", "K1RA-4-#", "W2NNN-#", "CT1EYQ-#", "VU2PTT-#", "OE6ADD-#",
            "G4IRN-#", "WA7LNW-#"]
FREQS = [3573.00, 5357.00, 7074.00, 10136.00, 14074.00, 18100.00, 21074.00, 24915.00, 28074.00]


def spot_line():
    skimmer = random.choice(SKIMMERS)
    freq = random.choice(FREQS)
    call = random.choice(CALLS)
    db = random.randint(-25, 15)
    hz = random.randint(300, 2500)
    return f"DX de {skimmer}: {freq:8.2f}  {call:<12} FT8 {db} dB {hz}Hz CQ            0134Z\r\n"


def handle(conn, duration, batch_size):
    try:
        conn.sendall(b"login: \r\n")
        # don't bother reading the login response, just start flooding
        n = 0
        t0 = time.time()
        while time.time() - t0 < duration:
            batch = "".join(spot_line() for _ in range(batch_size))
            conn.sendall(batch.encode())
            n += batch_size
        print(f"[mock] sent {n} spot lines", flush=True)
    except (BrokenPipeError, ConnectionResetError):
        pass
    finally:
        conn.close()


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("port", nargs="?", type=int, default=17300)
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--duration", type=float, default=180, help="seconds to flood each connection (default: 180)")
    ap.add_argument("--rate", type=int, default=20, help="spot lines per write batch, sent back-to-back with no delay (default: 20)")
    args = ap.parse_args()

    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind((args.host, args.port))
    s.listen(5)
    print(f"[mock] listening on {args.host}:{args.port}", flush=True)
    while True:
        conn, addr = s.accept()
        print(f"[mock] connection from {addr}", flush=True)
        threading.Thread(target=handle, args=(conn, args.duration, args.rate), daemon=True).start()


if __name__ == "__main__":
    main()
