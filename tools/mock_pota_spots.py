#!/usr/bin/env python3
"""Mock of the pota.app spot API for tests (plain http).
   python3 tools/mock_pota_spots.py 8090 [spots.json]

   /v1/spots, /spot/activator  the JSON list (built-in sample or the given file); gzip when the request
                               has Accept-Encoding: gzip (like the real server)
   /v1/broken                  HTTP 500            /v1/notarray   200 with a JSON object (no list)
   /err500                     HTTP 500            /slow          answers after 5 s
   /html                       an HTML page (200)  /gzipbad       Content-Encoding: gzip with garbage
   /mutable                    an empty list for the first request, the sample list afterwards
   /hits                       JSON counters of the requests per path
   /sota/spots                 SOTA API spot list (api-db2.sota.org.uk/api/spots/N/all/all shape, gzip when asked)
   /sota/deprecated            the "DEPRECATED" stub the retired SOTA endpoints answer

   Point the app at it with  [POTA] SpotUrl=http://127.0.0.1:8090/v1/spots  (configuration row)."""
import sys, time, json, gzip
from http.server import BaseHTTPRequestHandler, HTTPServer

SAMPLE = [
    {"spotId": 1, "activator": "JK1DUL/1", "frequency": "7005", "mode": "CW", "reference": "JP-1309",
     "parkName": None, "name": "Hadano Tokawa Prefectural Park", "spotTime": "2026-11-03T00:25:10",
     "comments": "", "invalid": None},
    {"spotId": 2, "activator": "JR9SLB/9", "frequency": "7005", "mode": "CW", "reference": "JP-2164",
     "parkName": None, "name": "Fukui Prefectural Children’s Science Museum(Angel Land Fukui)",
     "spotTime": "2026-11-03T00:50:00", "comments": "", "invalid": None},
    {"spotId": 3, "activator": "JF4IQS/4", "frequency": "7020", "mode": "CW", "reference": "JP-0023",
     "parkName": None, "name": "Setonaikai National Park", "spotTime": "2026-11-03T00:01:00",
     "comments": "", "invalid": None},
    # club call spotted as the activator, the people are in `operators`
    {"spotId": 4, "activator": "JA0CLUB", "operators": "JA0AAA, JA0BBB", "frequency": "14250", "mode": "SSB",
     "reference": "JP-0500", "name": "Club Test Park", "spotTime": "2026-11-03T00:40:00", "comments": ""},
    # a newer QRT spot and an older one that is still active: the active one wins
    {"spotId": 5, "activator": "JA9QRT", "frequency": "7010", "mode": "CW", "reference": "JP-0600",
     "name": "Gone QRT Park", "spotTime": "2026-11-03T01:00:00", "comments": "QRT, thanks for the contacts"},
    {"spotId": 6, "activator": "JA9QRT", "frequency": "7010", "mode": "CW", "reference": "JP-0601",
     "name": "Still Active Park", "spotTime": "2026-11-03T00:30:00", "comments": "CQ POTA"},
]

SOTA_SAMPLE = [
    {"id": 420435, "timeStamp": "2026-11-03T03:16:54.610263Z", "activatorCallsign": "7K3LXA/1", "activatorName": "Arata",
     "callsign": "7K3LXA", "comments": "", "frequency": 21.059, "mode": "CW", "summitCode": "JA/KN-020",
     "summitName": "Gongendaira", "AltM": 569, "AltFt": 1867, "points": 2, "type": "NORMAL"},
    {"id": 420433, "timeStamp": "2026-11-03T03:09:56.955660Z", "activatorCallsign": "VK3XE", "activatorName": "Alan",
     "callsign": "VK3XE", "comments": "Qrt", "frequency": 14.309, "mode": "SSB", "summitCode": "VK3/VN-027",
     "summitName": "Mt Gordon", "AltM": 764, "AltFt": 2507, "points": 4, "type": "QRT"},
    {"id": 420431, "timeStamp": "2026-11-03T03:01:45.842386Z", "activatorCallsign": "VK3XE", "activatorName": "Alan",
     "callsign": "VK3XE", "comments": "", "frequency": 14.309, "mode": "SSB", "summitCode": "VK3/VN-027",
     "summitName": "Mt Gordon", "AltM": 764, "AltFt": 2507, "points": 4, "type": "NORMAL"},
    {"id": 420402, "timeStamp": "2026-11-03T01:10:04.064708Z", "activatorCallsign": "JA1BJT", "activatorName": "Toshiro",
     "callsign": "JP1XRI", "comments": None, "frequency": 430.21, "mode": "SSB", "summitCode": "JA/YN-059",
     "summitName": "Ougiyama", "AltM": 1138, "AltFt": 3734, "points": 8, "type": None},
]
SOTA_DEPRECATED = [{"id": None, "userID": None, "timeStamp": "2026-11-03T02:53:54", "comments": "This API endpoint is deprecated.",
                    "callsign": None, "associationCode": "DEPRECATED", "summitCode": "DEPRECATED",
                    "activatorCallsign": "DEPRECATED", "activatorName": None, "frequency": "", "mode": "",
                    "summitDetails": "DEPRECATED", "highlightColor": None}]


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def body_json(self, data):
        body = json.dumps(data, ensure_ascii=False).encode('utf-8')
        self.send_response(200)
        self.send_header('Content-Type', 'application/json; charset=utf-8')
        if 'gzip' in self.headers.get('Accept-Encoding', ''):
            body = gzip.compress(body)
            self.send_header('Content-Encoding', 'gzip')
        return body

    def do_GET(self):
        path = self.path.split('?')[0]
        hits = self.server.hits
        hits[path] = hits.get(path, 0) + 1
        if path in ('/v1/spots', '/spot/activator'):
            body = self.body_json(self.server.spots)
        elif path == '/sota/spots':
            body = self.body_json(SOTA_SAMPLE)
        elif path == '/sota/deprecated':
            body = self.body_json(SOTA_DEPRECATED)
        elif path == '/mutable':
            body = self.body_json([] if hits[path] == 1 else self.server.spots)
        elif path == '/v1/notarray':
            body = self.body_json({"error": "no list"})
        elif path == '/hits':
            body = json.dumps(hits).encode('utf-8')
            self.send_response(200)
        elif path in ('/err500', '/v1/broken'):
            body = b'boom'
            self.send_response(500)
        elif path == '/slow':
            time.sleep(5)
            body = b'[]'
            self.send_response(200)
        elif path == '/html':
            body = b'<html><body>502 Bad Gateway</body></html>'
            self.send_response(200)
            self.send_header('Content-Type', 'text/html')
        elif path == '/gzipbad':
            body = b'this is not gzip data at all, just text'
            self.send_response(200)
            self.send_header('Content-Encoding', 'gzip')
        else:
            body = b'not found'
            self.send_response(404)
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        try:
            self.wfile.write(body)
        except BrokenPipeError:
            pass


if __name__ == '__main__':
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8090
    srv = HTTPServer(('127.0.0.1', port), H)
    srv.hits = {}
    srv.spots = json.load(open(sys.argv[2], encoding='utf-8')) if len(sys.argv) > 2 else SAMPLE
    srv.serve_forever()
