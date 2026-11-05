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

  Control files live in /tmp with the prefix clrest_ (as above); with the environment variable CLREST_CTL=<dir>
  they are <dir>/<name> instead (e.g. <dir>/stop, <dir>/requests.log, <dir>/conns), so two testers do not collide.
  More controls (all optional, old behaviour when missing):
    single_mode   text200 (200 + HTML) | empty200 | json400 (400 + Club Log JSON error) | html400
    batch_mode    also whole422 | whole400 (the batch request refused as a whole) | text200
    del_mode      also whole422 | whole400 | text200 | empty200 | nginx405 (POST /qso/deletions)
    delete_mode   text200 | html404 | json404other | nginx405 (DELETE /qso/<id>; nginx405 = what the real
                  clublog.org answered on 2026-11-05)
    srv_retry_after  raw Retry-After header value sent with the 503 of token cl_srv (seconds or HTTP-date)
    delay         milliseconds to wait before every answer (response timeout tests)
  Second argument 'noreply2': HTTP/1.1, answers the first request of a connection, then reads the second one
  and closes the socket without any answer (a kept connection that dies under the request).
  Environment CLREST_TLS_CERT / CLREST_TLS_KEY (PEM files): the server speaks HTTPS.
"""
import json, os, sys, time
from http.server import BaseHTTPRequestHandler, HTTPServer

CTL = os.environ.get('CLREST_CTL', '')


def ctl(name):
    return os.path.join(CTL, name) if CTL else '/tmp/clrest_' + name


def ctlread(name, default=''):
    try:
        return open(ctl(name)).read().strip() or default
    except Exception:
        return default


NGINX405 = '<html>\r\n<head><title>405 Not Allowed</title></head>\r\n<body>\r\n<center><h1>405 Not Allowed</h1></center>\r\n<hr><center>nginx</center>\r\n</body>\r\n</html>\r\n'

SEEN = {}
NEXT = [1000]
LOG = ctl('requests.log')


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
        delay = ctlread('delay')
        if delay:
            time.sleep(int(delay) / 1000.0)
        if isinstance(obj, str):
            b = obj.encode()
            ctype = 'text/html'
        else:
            b = json.dumps(obj).encode()
            ctype = 'application/json'
        self.send_response(code)
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.send_header('Content-Type', ctype)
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
        if os.path.exists(ctl('stop')):
            return self.reply(500, {'message': 'maintenance'})
        if tok == 'cl_limit':
            try:
                ra = int(open(ctl('retry_after')).read().strip())
            except Exception:
                ra = 30
            return self.reply(429, {'error': {'code': 'rate_limited', 'message': 'Allowance used up',
                                              'details': {'retry_after': ra}}}, {'Retry-After': str(ra)})
        if tok == 'cl_srv':
            ra = ctlread('srv_retry_after')
            return self.reply(503, {'message': 'Service unavailable'}, {'Retry-After': ra} if ra else None)
        if tok not in ('cl_good', 'cl_test'):
            return self.reply(403, {'message': 'Invalid token'})
        if self.command == 'DELETE':
            if not self.path.startswith('/api/v1/qso/'):
                return self.reply(404, {'message': 'not found'})
            qid = self.path[len('/api/v1/qso/'):]
            dm = ctlread('delete_mode')
            if dm == 'nginx405':
                return self.reply(405, NGINX405)
            if dm == 'text200':
                return self.reply(200, '<html><body>Welcome</body></html>')
            if dm == 'html404':
                return self.reply(404, '<html><body>404 Not Found</body></html>')
            if dm == 'json404other':
                return self.reply(404, {'message': 'route not found'})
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
            mode = ctlread('del_mode', 'results')
            if mode == 'nginx405':
                return self.reply(405, NGINX405)
            if mode in ('whole422', 'whole400'):
                return self.reply(int(mode[5:]), {'error': {'code': 'invalid_request', 'message': 'qsoids must be integers',
                                                            'details': None}})
            if mode == 'text200':
                return self.reply(200, '<html>OK</html>')
            if mode == 'empty200':
                return self.reply(200, '')
            res = [{'qsoid': q, 'status': 'deleted' if forget(str(q)) else 'not_found'} for q in ids]
            if mode == 'noid':
                return self.reply(200, {'results': [{'status': x['status']} for x in res]})
            if mode == 'broken':
                return self.reply(200, {'ok': True})
            return self.reply(200, {'results': res})
        if self.path == '/api/v1/qso':
            sm = ctlread('single_mode')
            if sm == 'text200':
                return self.reply(200, '<html><body>Club Log</body></html>')
            if sm == 'empty200':
                return self.reply(200, '')
            if sm == 'json400' or (sm == 'json400bad' and 'BAD400' in j.get('adif', '')):
                return self.reply(400, {'error': {'code': 'invalid_adif', 'message': 'ADIF record could not be parsed',
                                                  'details': None}})
            if sm == 'html400':
                return self.reply(400, '<html><body>400 Bad Request</body></html>')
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
            mode = ctlread('batch_mode', 'results')
            if mode in ('whole422', 'whole400'):
                return self.reply(int(mode[5:]), {'error': {'code': 'invalid_request', 'message': 'request body not valid',
                                                            'details': None}})
            if mode == 'text200':
                return self.reply(200, '<html>OK</html>')
            res = [decide(q.get('adif', ''))[1] for q in qs]
            if tok == 'cl_test':
                for r in res:
                    if r.get('qsoid') is not None:
                        r['qsoid'] = None   # a test-mode token stores nothing and returns no qsoid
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
    CONNFILE = ctl('conns')

    def setup(self):
        CONNS[0] += 1
        with open(self.CONNFILE, 'w') as f:
            f.write(str(CONNS[0]))
        super().setup()


class Dropper(KeepAlive):
    # answers as HTTP/1.1 (no "Connection: close") but closes the socket after every answer,
    # like a server whose keep-alive time ran out just before the next request
    CONNFILE = ctl('conns_drop')

    def handle(self):
        self.handle_one_request()


class NoReply2(KeepAlive):
    # answers the first request of a connection; reads the second one and closes without a byte of answer
    CONNFILE = ctl('conns_noreply')

    def handle(self):
        self.handle_one_request()
        if self.close_connection:
            return
        line = self.rfile.readline(65537)
        hdr = {}
        while True:
            h = self.rfile.readline(65537)
            if h in (b'\r\n', b'\n', b''):
                break
            k, _, v = h.decode('latin-1').partition(':')
            hdr[k.strip().lower()] = v.strip()
        body = self.rfile.read(int(hdr.get('content-length', '0')))
        with open(LOG, 'a') as f:
            f.write('%s (no answer) auth=%s body=%s\n' % (line.decode('latin-1').strip(),
                                                         hdr.get('authorization', '')[7:], body.decode('utf-8', 'replace')))
        self.close_connection = True


if __name__ == '__main__':
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
    mode = sys.argv[2] if len(sys.argv) > 2 else ''
    if mode in ('keepalive', 'dropper', 'noreply2'):
        from http.server import ThreadingHTTPServer
        srv = ThreadingHTTPServer(('127.0.0.1', port), {'keepalive': KeepAlive, 'dropper': Dropper,
                                                        'noreply2': NoReply2}[mode])
    else:
        srv = HTTPServer(('127.0.0.1', port), H)
    if os.environ.get('CLREST_TLS_CERT'):
        import ssl
        cx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        cx.load_cert_chain(os.environ['CLREST_TLS_CERT'], os.environ.get('CLREST_TLS_KEY'))
        srv.socket = cx.wrap_socket(srv.socket, server_side=True)
    srv.serve_forever()
