"""A fake maven.pkg.github.com for tests/upload-test.sh.

PUT stores a file and answers 201, or 409 when the path has a file already (as GitHub Packages does). SC (JSON, from
the environment) scripts the answers per path, one per PUT: store500 (store, answer 500: the file landed, the answer
did not), 429 (with Retry-After: 1), drop (store, close the connection), other (store other bytes, answer 409).
A POST writes the log of the PUTs to LOG.
"""
import http.server, sys, json, os
store={}; log=[]; hits={}
SC=json.loads(os.environ.get('SC','{}'))   # path -> list of actions for successive PUTs
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def do_HEAD(self): self.send_response(200 if self.path in store else 404); self.end_headers()
    def do_GET(self):
        if self.path in store: b=store[self.path]; self.send_response(200); self.send_header('Content-Length',str(len(b))); self.end_headers(); self.wfile.write(b)
        else: self.send_response(404); self.end_headers()
    def do_PUT(self):
        n=int(self.headers.get('Content-Length',0)); b=self.rfile.read(n)
        i=hits.get(self.path,0); hits[self.path]=i+1
        acts=SC.get(self.path,[]); act=acts[i] if i<len(acts) else 'ok'
        log.append(f"PUT {self.path} {act}")
        if act=='store500': store[self.path]=b; self.send_response(500); self.end_headers(); return
        if act=='429': self.send_response(429); self.send_header('Retry-After','1'); self.end_headers(); return
        if act=='drop': store[self.path]=b; self.close_connection=True; self.connection.shutdown(2); return
        if act=='other': store[self.path]=b'different'; self.send_response(409); self.end_headers(); return
        if self.path in store: self.send_response(409); self.end_headers(); return
        store[self.path]=b; self.send_response(201); self.end_headers()
    def do_POST(self):
        open(os.environ["LOG"],"w").write("\n".join(log)+"\n"); self.send_response(200); self.end_headers()
http.server.ThreadingHTTPServer(('127.0.0.1',int(sys.argv[1])),H).serve_forever()
