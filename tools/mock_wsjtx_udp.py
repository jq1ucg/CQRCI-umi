#!/usr/bin/env python3
"""
Mock WSJT-X (UDP, QDataStream protocol schema 2) for headless tests of CQRLOG's WSJT-X remote mode and the
WSJT-X monitor window (fMonWsjtx), without a real WSJT-X.

It sends to CQRLOG (default 127.0.0.1:2237): a Heartbeat (type 0) and a Status (type 1, dial frequency, FT8)
every cycle, then a burst of Decode messages (type 2) with CQ / reply lines; a new "period" every --period s.

Usage:
    python3 tools/mock_wsjtx_udp.py [--host 127.0.0.1] [--port 2237] [--period 3] [--decodes 20] [--cycles 0]

cqrlog config (DB row cqrlog_config.config_file of the log, or ~/.config/cqrlog/<N>cqrlog.cfg):
    [wsjt]
    ip=127.0.0.1
    port=2237
Then in New QSO press Ctrl+J (remote mode for WSJT-X); the WSJT-X monitor opens ([Window] MonWsjtx, default on).
"""
import argparse
import random
import socket
import struct
import time

MAGIC = 0xADBCCBDA
SCHEMA = 2
ID = b"WSJT-X"

CALLS = ["JA1ABC", "W1AW", "DL1XYZ", "VK2AB", "JH7QXJ", "K3LR", "OH2BH", "UA9AA", "BV2AA", "HL1VAU",
         "PY2XB", "ZL1BQD", "EA8AA", "VE3XN", "JR1AIB", "JA8CJY", "G4ABC", "F5XYZ", "I2ABC", "SP9XX"]
GRIDS = ["PM95", "FN31", "JO62", "QF56", "QM07", "FN20", "KP20", "MO05", "PL04", "PM37",
         "GG66", "RF73", "IL18", "FN03", "PM96", "QN02", "IO91", "JN18", "JN45", "KN09"]


def u32(v): return struct.pack(">I", v)
def i32(v): return struct.pack(">i", v)
def u64(v): return struct.pack(">Q", v)
def b(v): return struct.pack(">?", v)
def u8(v): return struct.pack(">B", v)
def dbl(v): return struct.pack(">d", v)


def utf8(s):
    if s is None:
        return u32(0xFFFFFFFF)
    e = s.encode()
    return u32(len(e)) + e


def head(t):
    return u32(MAGIC) + u32(SCHEMA) + u32(t) + utf8(ID.decode())


def heartbeat():
    return head(0) + u32(3) + utf8("2.6.1") + utf8("mock")


def status(dial, mode="FT8"):
    return (head(1) + u64(dial) + utf8(mode) + utf8("") + utf8("") + utf8(mode) + b(False) + b(False) + b(True)
            + u32(1500) + u32(1500) + utf8("JA1ZZZ") + utf8("PM95") + utf8("") + b(False) + utf8("") + b(False)
            + u8(0) + u32(10) + u32(15) + utf8("Default") + utf8(""))


def decode(ms, snr, dt, df, msg, mode="~"):
    return (head(2) + b(True) + u32(ms) + i32(snr) + dbl(dt) + u32(df) + utf8(mode) + utf8(msg)
            + b(False) + b(False))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=2237)
    ap.add_argument("--period", type=float, default=3.0)
    ap.add_argument("--decodes", type=int, default=20)
    ap.add_argument("--cycles", type=int, default=0, help="0 = run until killed")
    ap.add_argument("--dial", type=int, default=14074000)
    a = ap.parse_args()
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    dst = (a.host, a.port)
    n = 0
    sent = 0
    while a.cycles == 0 or n < a.cycles:
        s.sendto(heartbeat(), dst)
        s.sendto(status(a.dial), dst)
        t = time.gmtime()
        ms = ((t.tm_hour * 60 + t.tm_min) * 60 + (t.tm_sec // 15) * 15) * 1000
        for k in range(a.decodes):
            i = random.randrange(len(CALLS))
            j = random.randrange(len(CALLS))
            if k % 3 == 0:
                msg = "CQ %s %s" % (CALLS[i], GRIDS[i])
            elif k % 3 == 1:
                msg = "%s %s %s" % (CALLS[j], CALLS[i], GRIDS[i])
            else:
                msg = "%s %s R%+03d" % (CALLS[j], CALLS[i], random.randint(-20, 5))
            s.sendto(decode(ms, random.randint(-24, 10), round(random.uniform(-0.5, 0.8), 1),
                            random.randint(200, 2800), msg), dst)
            sent += 1
            time.sleep(0.02)
        n += 1
        print("cycle %d: %d decodes sent (total %d)" % (n, a.decodes, sent), flush=True)
        time.sleep(a.period)


if __name__ == "__main__":
    main()
