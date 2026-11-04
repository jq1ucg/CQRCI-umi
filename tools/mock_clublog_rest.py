#!/usr/bin/env python3
"""Local mock of the Club Log REST API (real-time upload) for tests. NEVER talks to clublog.org.

  python3 tools/mock_clublog_rest.py [port=8765]

  POST /api/v1/qso        {"call":..,"adif":..}        -> 201 created / 200 duplicate / 422 rejected
  POST /api/v1/qso/batch  {"qsos":[{..},..]}           -> 200 {"results":[...]} (see batch mode)
  DELETE /api/v1/qso/<id>                              -> 200 {"status":"deleted"} / 404 (unknown id)
  POST /api/v1/qso/deletions {"qsoids":[..]}           -> 200 {"results":[{"qsoid":..,"status":"deleted"|"not_found"}]}
                                                          (shape from /tmp/clrest_del_mode: results (default) | noid | broken)
  Authorization: Bearer cl_good   -> accepted
                 cl_test          -> accepted, qsoid null (test-mode token)
                 cl_limit         -> 429 + Retry-After header and error.details.retry_after
                                     (seconds from the file /tmp/clrest_retry_after, default 30)
                 cl_srv           -> 503
                 anything else    -> 403 {"message":"Invalid token"}
  ADIF containing  <CALL:6>BADQSO  -> 422 rejected;  WARN -> created + warning
  Batch reply shape from the file /tmp/clrest_batch_mode: results (default) | array | broken | count
  Every request is appended to /tmp/clrest_requests.log as one line:  METHOD PATH auth=<token> body=<json>
  Second argument 'keepalive': HTTP/1.1, the number of TCP connections is written to /tmp/clrest_conns;
  'dropper': the same but the socket is closed after every answer (no Connection: close header).
  Control: /tmp/clrest_stop (while it exists every request gets 500).
"""
import json, os, sys
from http.server import BaseHTTPRequestHandler, HTTPServer

SEEN = {}
NEXT = [1000]
LOG = '/tmp/clrest_requests.log'


def decide(adif):
    if 'BADQSO' in adif:
        return 422, {'status': 'rejected', 'message': 'QSO rejected: invalid band'}
    if adif in SEEN:
        return 200, {'status': 'duplicate', 'qsoid': SEEN[adif]}
    NEXT[0] += 1
    SEEN[adif] = NEXT[0]
    r = {'status': 'created', 'qsoid': NEXT[0]}
    if 'WARN' in adif:
        r['warning'] = 'Band adjusted'
    return 201, r


def forget(qid):
    for k, v in list(SEEN.items()):
        if str(v) == str(qid):
            del SEEN[k]
            return True
    return False


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def reply(self, code, obj, headers=None):
        b = json.dumps(obj).encode()
        self.send_response(code)
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def do_DELETE(self):
        self.do_POST()

    def do_POST(self):
        n = int(self.headers.get('Content-Length', '0'))
        body = self.rfile.read(n).decode('utf-8', 'replace')
        auth = self.headers.get('Authorization', '')
        tok = auth[7:] if auth.startswith('Bearer ') else ''
        with open(LOG, 'a') as f:
            f.write('%s %s auth=%s ctype=%s body=%s\n' % (self.command, self.path, tok, self.headers.get('Content-Type', ''), body))
        if os.path.exists('/tmp/clrest_stop'):
            return self.reply(500, {'message': 'maintenance'})
        if tok == 'cl_limit':
            try:
                ra = int(open('/tmp/clrest_retry_after').read().strip())
            except Exception:
                ra = 30
            return self.reply(429, {'error': {'code': 'rate_limited', 'message': 'Allowance used up',
                                              'details': {'retry_after': ra}}}, {'Retry-After': str(ra)})
        if tok == 'cl_srv':
            return self.reply(503, {'message': 'Service unavailable'})
        if tok not in ('cl_good', 'cl_test'):
            return self.reply(403, {'message': 'Invalid token'})
        if self.command == 'DELETE':
            if not self.path.startswith('/api/v1/qso/'):
                return self.reply(404, {'message': 'not found'})
            qid = self.path[len('/api/v1/qso/'):]
            if not forget(qid):
                return self.reply(404, {'error': {'code': 'not_found', 'message': 'No such QSO', 'details': None}})
            return self.reply(200, {'status': 'deleted', 'qsoid': int(qid)})
        try:
            j = json.loads(body)
        except Exception:
            return self.reply(400, {'message': 'bad json'})
        if self.path == '/api/v1/qso/deletions':
            ids = j.get('qsoids') or []
            if not 1 <= len(ids) <= 100:
                return self.reply(422, {'message': 'between 1 and 100 qsoids'})
            res = [{'qsoid': q, 'status': 'deleted' if forget(str(q)) else 'not_found'} for q in ids]
            mode = 'results'
            try:
                mode = open('/tmp/clrest_del_mode').read().strip() or 'results'
            except Exception:
                pass
            if mode == 'noid':
                return self.reply(200, {'results': [{'status': x['status']} for x in res]})
            if mode == 'broken':
                return self.reply(200, {'ok': True})
            return self.reply(200, {'results': res})
        if self.path == '/api/v1/qso':
            if not j.get('call') or not j.get('adif'):
                return self.reply(422, {'status': 'rejected', 'message': 'call and adif are required'})
            code, r = decide(j['adif'])
            if tok == 'cl_test' and r.get('qsoid') is not None:
                r['qsoid'] = None
            return self.reply(code, r)
        if self.path == '/api/v1/qso/batch':
            qs = j.get('qsos') or []
            if not 1 <= len(qs) <= 100:
                return self.reply(422, {'message': 'between 1 and 100 contacts'})
            res = [decide(q.get('adif', ''))[1] for q in qs]
            if tok == 'cl_test':
                for r in res:
                    if r.get('qsoid') is not None:
                        r['qsoid'] = None   # a test-mode token stores nothing and returns no qsoid
            mode = 'results'
            try:
                mode = open('/tmp/clrest_batch_mode').read().strip() or 'results'
            except Exception:
                pass
            if mode == 'array':
                return self.reply(200, res)
            if mode == 'broken':
                return self.reply(200, {'ok': True})
            if mode == 'count':
                return self.reply(200, {'results': res[:-1]})
            return self.reply(200, {'results': res})
        self.reply(404, {'message': 'not found'})


CONNS = [0]


class KeepAlive(H):
    # HTTP/1.1 keep-alive: counts the TCP connections in /tmp/clrest_conns
    protocol_version = 'HTTP/1.1'
    CONNFILE = '/tmp/clrest_conns'

    def setup(self):
        CONNS[0] += 1
        with open(self.CONNFILE, 'w') as f:
            f.write(str(CONNS[0]))
        super().setup()


class Dropper(KeepAlive):
    # answers as HTTP/1.1 (no "Connection: close") but closes the socket after every answer,
    # like a server whose keep-alive time ran out just before the next request
    CONNFILE = '/tmp/clrest_conns_drop'

    def handle(self):
        self.handle_one_request()


if __name__ == '__main__':
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
    mode = sys.argv[2] if len(sys.argv) > 2 else ''
    if mode in ('keepalive', 'dropper'):
        from http.server import ThreadingHTTPServer
        ThreadingHTTPServer(('127.0.0.1', port), KeepAlive if mode == 'keepalive' else Dropper).serve_forever()
    else:
        HTTPServer(('127.0.0.1', port), H).serve_forever()
