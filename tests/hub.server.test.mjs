// Tests the web hub's match ingest, profile and link-code logic against an in-memory entity store.
// Run: npm run test:hub
import assert from "node:assert/strict";
const hub = await import("../src/lib/hub.server.js");

// in-memory fake of the entity SDK
let n = 0;
const db = {};
const match = (rec, q) => Object.entries(q).every(([k, v]) => (v && typeof v === "object" && "$gt" in v ? rec[k] > v.$gt : rec[k] === v));
const entity = (name) => {
  db[name] = [];
  return {
    filter: async (q, o = {}) => ({ items: db[name].filter((r) => match(r, q)).slice(0, o.limit || 1e9) }),
    get: async (id) => { const r = db[name].find((x) => x.id === id); if (!r) throw Object.assign(new Error("nf"), { status: 404 }); return r; },
    create: async (d) => { const r = { id: `id${++n}`, ...d }; db[name].push(r); return r; },
    bulkCreate: async (arr) => arr.forEach((d) => db[name].push({ id: `id${++n}`, ...d })),
    update: async (id, d) => Object.assign(db[name].find((x) => x.id === id), d),
  };
};
const sr = { entities: Object.fromEntries(["PlayerProfile", "GameMatch", "MatchPlayer", "GameLink"].map((e) => [e, entity(e)])) };

const alice = await hub.ensureProfile(sr, { id: "u1", full_name: "Alice Smith" });
const bob = await hub.ensureProfile(sr, { id: "u2", full_name: "" });
assert.equal(alice.display_name, "Alice");
assert.match(bob.display_name, /^Operative-/);
assert.equal((await hub.ensureProfile(sr, { id: "u1" })).id, alice.id);

const report = {
  schema: "prismstrike.match/1", match_id: "0f9c2b9e-1111-4222-8333-444455556666", game_version: "0.5.0", platform: "Linux",
  online: true, mode: "tdm", map: "lumen_terrace", started_at: "2026-12-14T07:00:00Z", ended_at: "2026-12-14T07:05:00Z",
  duration_s: 300.2, score: { blue: 25, red: 19 }, winner: "blue", reporter_id: "abc",
  players: [
    { slot: 0, name: "Alice", team: "blue", hero: "nova", role: "fighter", bot: false, bot_difficulty: null, hub_id: alice.id, kills: 9, deaths: 3, damage: 2410, healing: 0, ultimates: 2, mvp: true, abilities: 12, damage_taken: 1800, headshot_kills: 2, seconds_played: 300, left_early: false },
    { slot: 1, name: "Bob", team: "red", hero: "aegis", bot: false, hub_id: bob.id, kills: 4, deaths: 6, damage: 1500, healing: 900, ultimates: 1, mvp: false },
    { slot: 2, name: "Mallory", team: "red", hero: "prism", bot: false, hub_id: "doesnotexist", kills: 1, deaths: 5, damage: 400, healing: 0, ultimates: 0, mvp: false },
    { slot: 3, name: "Vex", team: "blue", hero: "cinder", bot: true, bot_difficulty: "normal", hub_id: "", kills: 5, deaths: 4, damage: 1900, healing: 0, ultimates: 1, mvp: false },
  ],
};
const parsed = hub.matchReportSchema.parse(report);
const res = await hub.ingestMatch(sr, parsed, alice.id);
assert.deepEqual(res.credited.sort(), [alice.id, bob.id].sort());
const a = await sr.entities.PlayerProfile.get(alice.id);
assert.equal(a.wins, 1); assert.equal(a.kills, 9); assert.equal(a.mvps, 1); assert.equal(a.matches_played, 1);
const b = await sr.entities.PlayerProfile.get(bob.id);
assert.equal(b.losses, 1); assert.equal(b.healing_done, 900);
assert.equal(db.MatchPlayer.length, 4);
assert.equal(db.MatchPlayer.find((l) => l.name === "Mallory").player_id, "");
assert.equal(db.MatchPlayer.find((l) => l.name === "Vex").is_bot, true);
assert.equal(db.GameMatch[0].human_count, 3);
// duplicate
await assert.rejects(hub.ingestMatch(sr, parsed, alice.id), (e) => e.status === 409);
// reporter not in match
await assert.rejects(hub.ingestMatch(sr, { ...parsed, match_id: "other-match-id-123" }, "someone"), (e) => e.status === 403);
// bad payloads
assert.equal(hub.matchReportSchema.safeParse({ ...report, schema: "x/1" }).success, false);
assert.equal(hub.matchReportSchema.safeParse({ ...report, players: [] }).success, false);
assert.equal(hub.matchReportSchema.safeParse({ ...report, players: Array(13).fill(report.players[0]) }).success, false);
assert.equal(hub.matchReportSchema.safeParse({ ...report, match_id: "../../x" }).success, false);
// the telemetry thread's earlier field names are accepted too
const alt = hub.matchReportSchema.parse({ ...report, schema: "prismstrike.match_result/1", match_id: "alt-1234567", players: [{ ...report.players[0], damage: undefined, damage_dealt: 77, is_bot: false, bot: undefined }] });
assert.equal(alt.players[0].damage_dealt, 77);
// hero summary
const rows = [{ hero: "nova", result: "win", count: 3, sum_kills: 30, sum_deaths: 9, sum_damage: 6000, sum_healing: 0 }, { hero: "nova", result: "loss", count: 1, sum_kills: 2, sum_deaths: 4, sum_damage: 900, sum_healing: 0 }];
const s = hub.summariseHeroRows(rows).find((h) => h.hero === "nova");
assert.equal(s.games, 4); assert.equal(s.win_rate, 0.75); assert.equal(s.avg_kills, 8);
// codes and hashes
assert.match(hub.newLinkCode(), /^[A-Z2-9]{4}-[A-Z2-9]{4}$/);
assert.equal(hub.normaliseCode("abcd 2345"), "ABCD-2345");
assert.equal(hub.normaliseCode("abc"), "");
assert.equal((await hub.sha256("x")).length, 64);
console.log("hub.server tests passed; xp for Alice", a.xp, "level", a.level);
