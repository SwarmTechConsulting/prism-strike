#!/usr/bin/env python3
"""A stand-in for the web hub's game API (src/routes/api/public-routes/game/*), for
headless tests: link codes are approved on the first poll, and match reports are
checked the way the hub checks them, then appended to <out>/reports.jsonl.

    python3 tools/hub_mock.py <port> <out-dir>
"""
import json
import secrets
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(sys.argv[1])
OUT = sys.argv[2]
links = {}  # code -> {"poll": secret, "player": id}
tokens = {}  # token -> player id
match_ids = set()
counter = [0]


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def _json(self, code, body):
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def _body(self):
        n = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(n) or b"{}")

    def _caller(self):
        auth = self.headers.get("Authorization", "")
        return tokens.get(auth[7:]) if auth.startswith("Bearer ") else None

    def do_GET(self):
        if self.path == "/api/public-routes/game/me":
            pid = self._caller()
            if not pid:
                return self._json(401, {"error": "Unauthorized"})
            return self._json(200, {"player": {"id": pid, "display_name": pid, "level": 1}})
        self._json(404, {})

    def do_POST(self):
        body = self._body()
        if self.path == "/api/public-routes/game/link-start":
            code = "%04d-TEST" % len(links)
            links[code] = {"poll": secrets.token_hex(32)}
            return self._json(200, {"code": code, "poll_secret": links[code]["poll"],
                                    "verify_url": "http://127.0.0.1:%d/link?code=%s" % (PORT, code), "expires_in": 600, "interval": 2})
        if self.path == "/api/public-routes/game/link-poll":
            link = links.get(body.get("code"))
            if not link or link.get("poll") != body.get("poll_secret"):
                return self._json(404, {"status": "unknown"})
            counter[0] += 1
            pid = "player%d" % counter[0]
            token = secrets.token_hex(32)
            tokens[token] = pid
            link["poll"] = None
            return self._json(200, {"status": "linked", "token": token, "player": {"id": pid, "display_name": pid, "level": 1}})
        if self.path == "/api/public-routes/game/match-results":
            pid = self._caller()
            if not pid:
                return self._json(401, {"error": "Unauthorized"})
            if not str(body.get("schema", "")).startswith("prismstrike.match"):
                return self._json(400, {"error": "Invalid request"})
            if body.get("match_id") in match_ids:
                return self._json(409, {"error": "Match already recorded"})
            humans = [p for p in body.get("players", []) if not p.get("bot")]
            if pid not in [p.get("hub_id") for p in humans]:
                return self._json(403, {"error": "The reporting player is not in this match"})
            match_ids.add(body["match_id"])
            with open(OUT + "/reports.jsonl", "a") as f:
                f.write(json.dumps({"reporter": pid, "report": body}) + "\n")
            credited = sorted({p.get("hub_id") for p in humans if p.get("hub_id") in tokens.values()})
            return self._json(200, {"ok": True, "match_id": body["match_id"], "credited": credited})
        if self.path == "/api/public-routes/game/unlink":
            return self._json(200, {"ok": True})
        self._json(404, {})


ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
