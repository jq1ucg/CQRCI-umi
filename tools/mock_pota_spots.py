#!/usr/bin/env python3
"""Mock of https://api.pota.app/spot/activator for tests (plain http).
   python3 tools/mock_pota_spots.py 8090 [spots.json]
   /spot/activator -> the JSON list (built-in sample or the given file), /err500 -> HTTP 500,
   /slow -> answers after 5 s, /html -> an HTML page (200).
   Point the app at it with  [POTA] SpotUrl=http://127.0.0.1:8090/spot/activator  (config row)."""
import sys, time, json
from http.server import BaseHTTPRequestHandler, HTTPServer

SAMPLE = [
    {"spotId": 1, "activator": "JK1DUL/1", "frequency": "7005", "mode": "CW", "reference": "JP-1309",
     "parkName": None, "name": "Hadano Tokawa Prefectural Park", "spotTime": "2026-11-03T00:25:10", "invalid": None},
    {"spotId": 2, "activator": "JR9SLB/9", "frequency": "7005", "mode": "CW", "reference": "JP-2164",
     "parkName": None, "name": "Fukui Prefectural Children’s Science Museum(Angel Land Fukui)",
     "spotTime": "2026-11-03T00:50:00", "invalid": None},
    {"spotId": 3, "activator": "JF4IQS/4", "frequency": "7020", "mode": "CW", "reference": "JP-0023",
     "parkName": None, "name": "Setonaikai National Park", "spotTime": "2026-11-03T00:01:00", "invalid": None},
]

class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass
    def do_GET(self):
        if self.path.startswith('/spot/activator'):
            body = json.dumps(self.server.spots, ensure_ascii=False).encode('utf-8')
            self.send_response(200); self.send_header('Content-Type', 'application/json; charset=utf-8')
        elif self.path.startswith('/err500'):
            body = b'boom'; self.send_response(500)
        elif self.path.startswith('/slow'):
            time.sleep(5); body = b'[]'; self.send_response(200)
        elif self.path.startswith('/html'):
            body = b'<html><body>502 Bad Gateway</body></html>'; self.send_response(200)
            self.send_header('Content-Type', 'text/html')
        else:
            body = b'not found'; self.send_response(404)
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        try:
            self.wfile.write(body)
        except BrokenPipeError:
            pass

if __name__ == '__main__':
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8090
    srv = HTTPServer(('127.0.0.1', port), H)
    srv.spots = json.load(open(sys.argv[2], encoding='utf-8')) if len(sys.argv) > 2 else SAMPLE
    srv.serve_forever()
