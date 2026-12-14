// Tests the invite code mailbox (src/lib/invite.server.js) against an in-memory entity store.
// Run: npm run test:hub
import assert from "node:assert/strict";
const inv = await import("../src/lib/invite.server.js");

let n = 0;
const db = {};
const entity = (name) => {
  db[name] = [];
  return {
    filter: async (q, o = {}) => ({ items: db[name].filter((r) => Object.entries(q).every(([k, v]) => r[k] === v)).slice(0, o.limit || 1e9) }),
    create: async (d) => { const r = { id: `id${++n}`, ...d }; db[name].push(r); return r; },
    update: async (id, d) => Object.assign(db[name].find((x) => x.id === id), d),
    delete: async (id) => { db[name] = db[name].filter((x) => x.id !== id); },
  };
};
const sr = { entities: { InviteRoom: entity("InviteRoom"), InviteGuest: entity("InviteGuest") } };
const rejects = async (p, status) => assert.equal(await p.then(() => 0, (e) => e.status), status);

// codes: 6 unambiguous symbols, typed case- and dash-insensitively
for (let i = 0; i < 200; i++) assert.match(inv.newInviteCode(), /^[A-HJKMNP-Z2-9]{6}$/);
assert.equal(inv.normaliseInviteCode("k7q-f2m"), "K7QF2M");
assert.equal(inv.normaliseInviteCode("K7QF2O"), "");
assert.equal(inv.normaliseInviteCode("K7QF2"), "");

// host opens a room, a guest joins, they swap messages both ways
const host = await inv.createRoom(sr, { name: "Mira", protocol: 3 });
assert.match(host.secret, /^[a-f0-9]{64}$/);
assert.ok(!JSON.stringify(db).includes(host.secret), "secrets are stored hashed");
await rejects(inv.joinRoom(sr, { code: "ZZZZZZ", protocol: 3, peer_id: 5 }), 404);
await rejects(inv.joinRoom(sr, { code: host.code, protocol: 2, peer_id: 5 }), 409);
const guest = await inv.joinRoom(sr, { code: host.code.toLowerCase(), name: "Jo", protocol: 3, peer_id: 5 });
assert.equal(guest.host_name, "Mira");
await rejects(inv.joinRoom(sr, { code: host.code, protocol: 3, peer_id: 5 }), 409);

const asHost = await inv.resolveCaller(sr, host.code, host.secret);
const asGuest = await inv.resolveCaller(sr, host.code, guest.secret);
assert.equal(asHost.role, "host");
assert.equal(asGuest.role, "guest");
await rejects(inv.resolveCaller(sr, host.code, "a".repeat(64)), 403);

await inv.send(sr, asGuest, { messages: [{ t: "offer", sdp: "v=0" }] });
await inv.send(sr, await inv.resolveCaller(sr, host.code, guest.secret), { messages: [{ t: "cand", mid: "0", index: 0, cand: "candidate:1" }] });
let hp = await inv.poll(sr, await inv.resolveCaller(sr, host.code, host.secret));
assert.deepEqual(hp.guests.map((g) => [g.peer_id, g.name, g.messages.map((m) => m.t)]), [[5, "Jo", ["offer", "cand"]]]);
await inv.send(sr, asHost, { peer_id: 5, messages: [{ t: "answer", sdp: "v=0" }] });
await rejects(inv.send(sr, asHost, { peer_id: 9, messages: [{ t: "answer" }] }), 404);
await rejects(inv.send(sr, asHost, { messages: [{ t: "answer" }] }), 400);
const gp = await inv.poll(sr, await inv.resolveCaller(sr, host.code, guest.secret));
assert.deepEqual(gp.messages.map((m) => m.t), ["answer"]);

// mailboxes are bounded
const big = Array.from({ length: 20 }, () => ({ t: "cand", cand: "x".repeat(1000) }));
await inv.send(sr, await inv.resolveCaller(sr, host.code, guest.secret), { messages: big });
await inv.send(sr, await inv.resolveCaller(sr, host.code, guest.secret), { messages: big });
await rejects(inv.send(sr, await inv.resolveCaller(sr, host.code, guest.secret), { messages: big }), 413);
assert.equal(inv.sendInput.safeParse({ code: "X", secret: host.secret, messages: [{ t: "evil" }] }).success, false);

// room limit
for (let i = 0; i < inv.MAX_GUESTS - 1; i++) await inv.joinRoom(sr, { code: host.code, protocol: 3, peer_id: 100 + i });
await rejects(inv.joinRoom(sr, { code: host.code, protocol: 3, peer_id: 99 }), 429);

// an idle room expires and the sweep deletes it with its guests; closing works at once
db.InviteRoom[0].last_seen_at = new Date(Date.now() - inv.ROOM_IDLE_MS - 1000).toISOString();
await rejects(inv.resolveCaller(sr, host.code, host.secret), 410);
await rejects(inv.joinRoom(sr, { code: host.code, protocol: 3, peer_id: 7 }), 404);
const second = await inv.createRoom(sr, { protocol: 3 });
assert.equal(db.InviteRoom.length, 1);
assert.equal(db.InviteGuest.length, 0);
await inv.deleteRoom(sr, (await inv.resolveCaller(sr, second.code, second.secret)).room);
assert.equal(db.InviteRoom.length, 0);

// ICE servers: STUN only without a TURN key; Cloudflare's answer is passed through
const stun = await inv.iceServers("", "");
assert.ok(stun[0].urls[0].startsWith("stun:"));
const fakeFetch = async (url, init) => {
  assert.ok(url.includes("/turn/keys/key1/credentials/generate-ice-servers"));
  assert.equal(init.headers.Authorization, "Bearer tok");
  return { ok: true, json: async () => ({ iceServers: [{ urls: ["stun:stun.cloudflare.com:3478"] }, { urls: ["turn:turn.cloudflare.com:3478?transport=udp"], username: "u", credential: "c" }] }) };
};
const turn = await inv.iceServers("key1", "tok", { fetchImpl: fakeFetch });
assert.deepEqual(turn[1], { urls: ["turn:turn.cloudflare.com:3478?transport=udp"], username: "u", credential: "c" });
assert.deepEqual(await inv.iceServers("key1", "tok", { fetchImpl: async () => ({ ok: false }) }), stun);
console.log("invite.server tests passed");
