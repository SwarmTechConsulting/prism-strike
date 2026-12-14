#!/usr/bin/env python3
"""A stand-in for the web hub's game API (src/routes/api/public-routes/game/*), for
headless tests: link codes are approved on the first poll, and match reports are
checked the way the hub checks them, then appended to <out>/reports.jsonl.
Invite codes (invite-*) work like src/lib/invite.server.js, without expiry; the
codes it hands out are written to <out>/invites.txt, one per line.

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
rooms = {}  # code -> {"secret", "name", "protocol", "guests": {peer_id: {...}}}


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
        if self.path.startswith("/api/public-routes/game/invite-"):
            return self._invite(self.path.rsplit("/", 1)[1], body)
        self._json(404, {})

    def _invite(self, action, body):
        if action == "invite-create":
            code = "".join(secrets.choice("ABCDEFGHJKMNPQRSTUVWXYZ23456789") for _ in range(6))
            rooms[code] = {"secret": secrets.token_hex(32), "name": body.get("name") or "Host",
                           "protocol": body.get("protocol"), "guests": {}}
            with open(OUT + "/invites.txt", "a") as f:
                f.write(code + "\n")
            return self._json(200, {"code": code, "secret": rooms[code]["secret"], "poll_interval": 0.5, "ice_servers": []})
        room = rooms.get(str(body.get("code", "")).upper())
        if action == "invite-join":
            if not room:
                return self._json(404, {"error": "No game with that code."})
            if room["protocol"] != body.get("protocol"):
                return self._json(409, {"error": "Version mismatch: the host runs a different build."})
            pid = int(body["peer_id"])
            g = room["guests"][pid] = {"secret": secrets.token_hex(32), "name": body.get("name") or "Player", "to_host": [], "to_guest": []}
            return self._json(200, {"secret": g["secret"], "host_name": room["name"], "poll_interval": 0.5, "ice_servers": []})
        if not room:
            return self._json(410, {"error": "This invite code has expired."})
        secret = body.get("secret")
        guest = next((g for g in room["guests"].values() if g["secret"] == secret), None)
        if secret != room["secret"] and not guest:
            return self._json(403, {"error": "Not part of this game."})
        is_host = secret == room["secret"]
        if action == "invite-poll":
            if is_host:
                return self._json(200, {"role": "host", "guests": [{"peer_id": pid, "name": g["name"], "messages": g["to_host"]} for pid, g in room["guests"].items()]})
            return self._json(200, {"role": "guest", "messages": guest["to_guest"]})
        if action == "invite-send":
            if is_host:
                guest = room["guests"].get(body.get("peer_id"))
                if not guest:
                    return self._json(404, {"error": "That player left."})
                guest["to_guest"] += body["messages"]
            else:
                guest["to_host"] += body["messages"]
            return self._json(200, {"ok": True})
        if action == "invite-close" and is_host:
            rooms.pop(body["code"].upper(), None)
            return self._json(200, {"ok": True})
        return self._json(404, {})


ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
