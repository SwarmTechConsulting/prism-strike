// Invite codes for online play without port forwarding (godot/docs/invite-codes.md).
//
// The host's game opens a room and gets a short code (e.g. K7QF2M). Friends type the
// code; their game joins the room, and both games swap WebRTC connection details
// (offer, answer, ICE candidates) through this small mailbox until a direct
// peer-to-peer link is up. When a direct link is impossible (strict NATs), the games
// fall back to the TURN relay whose short-lived credentials this hands out.
//
// The hub only passes a few small messages per player at join time; match traffic
// never goes through it. Every caller is anonymous (friends need no hub account), so
// rooms and guests are guarded by random secrets, stored only as SHA-256 hashes,
// every input is bounded, and rooms expire a few minutes after the host stops polling.
import { z } from "zod";
import { randomSecret, sha256 } from "@/lib/hub.server";

export const INVITE_CODE_LENGTH = 6;
export const ROOM_IDLE_MS = 3 * 60 * 1000; // host stopped polling for this long: room is gone
export const ROOM_MAX_MS = 12 * 60 * 60 * 1000;
export const ROOM_TOUCH_MS = 60 * 1000;
export const MAX_GUESTS = 12; // guest records per room, failed attempts included
export const MAX_MAILBOX = 80; // messages kept per direction per guest
export const POLL_INTERVAL = 1; // seconds, a hint for the game
const MAX_MAILBOX_CHARS = 48 * 1024;
// No 0/O, 1/I/L: codes are read aloud and typed by hand. 32 symbols.
const CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789!";
const CODE_SYMBOLS = CODE_ALPHABET.slice(0, 31);

const STUN_ONLY = [{ urls: ["stun:stun.cloudflare.com:3478", "stun:stun.l.google.com:19302"] }];

export function newInviteCode() {
  // Rejection sampling over the low 5 bits keeps every symbol equally likely.
  let out = "";
  while (out.length < INVITE_CODE_LENGTH) {
    for (const b of crypto.getRandomValues(new Uint8Array(16))) {
      const c = CODE_ALPHABET[b & 31];
      if (c !== "!" && out.length < INVITE_CODE_LENGTH) out += c;
    }
  }
  return out;
}

export const normaliseInviteCode = (code) => {
  const clean = String(code || "").toUpperCase().replace(/[^A-Z0-9]/g, "");
  if (clean.length !== INVITE_CODE_LENGTH) return "";
  return [...clean].every((c) => CODE_SYMBOLS.includes(c)) ? clean : "";
};

// ------------------------------------------------------------------ input schemas
const signal = z.object({
  t: z.enum(["offer", "answer", "cand", "bye"]),
  sdp: z.string().max(12000).optional(),
  mid: z.string().max(64).optional(),
  index: z.number().int().min(0).max(64).optional(),
  cand: z.string().max(1024).optional(),
});

export const createInput = z.object({
  name: z.string().trim().max(16).optional().catch(undefined),
  protocol: z.number().int().min(0).max(1000),
});

export const joinInput = z.object({
  code: z.string().max(16),
  name: z.string().trim().max(16).optional().catch(undefined),
  protocol: z.number().int().min(0).max(1000),
  peer_id: z.number().int().min(2).max(2147483647),
});

export const pollInput = z.object({
  code: z.string().max(16),
  secret: z.string().regex(/^[a-f0-9]{64}$/),
});

export const sendInput = pollInput.extend({
  peer_id: z.number().int().min(2).max(2147483647).optional(),
  messages: z.array(signal).min(1).max(20),
});

// ------------------------------------------------------------------ helpers
export class InviteError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

const parseBox = (text) => {
  try {
    const v = JSON.parse(text || "[]");
    return Array.isArray(v) ? v : [];
  } catch {
    return [];
  }
};

const roomAlive = (room, now = Date.now()) =>
  room &&
  room.status === "open" &&
  now - Date.parse(room.last_seen_at || room.created_at) < ROOM_IDLE_MS &&
  now - Date.parse(room.created_at) < ROOM_MAX_MS;

async function findRoom(sr, code) {
  const clean = normaliseInviteCode(code);
  if (!clean) return null;
  const page = await sr.entities.InviteRoom.filter({ code: clean, status: "open" }, { limit: 1 });
  const room = page.items?.[0];
  return roomAlive(room) ? room : null;
}

/** Works out who is calling from the room code and secret: the host or one guest. */
export async function resolveCaller(sr, code, secret) {
  const room = await findRoom(sr, code);
  if (!room) throw new InviteError(410, "This invite code has expired. Ask the host for a new one.");
  const hash = await sha256(secret);
  if (hash === room.host_hash) return { room, role: "host" };
  const page = await sr.entities.InviteGuest.filter({ room_id: room.id, secret_hash: hash }, { limit: 1 });
  const guest = page.items?.[0];
  if (!guest) throw new InviteError(403, "Not part of this game.");
  return { room, role: "guest", guest };
}

/** Deletes a few rooms (and their guests) that expired, so the tables stay small. */
export async function sweepRooms(sr) {
  const page = await sr.entities.InviteRoom.filter({}, { sort: "created_date", limit: 20 });
  const now = Date.now();
  for (const room of page.items || []) {
    if (roomAlive(room, now)) continue;
    await deleteRoom(sr, room);
  }
}

export async function deleteRoom(sr, room) {
  const guests = await sr.entities.InviteGuest.filter({ room_id: room.id }, { limit: MAX_GUESTS + 5 });
  for (const g of guests.items || []) await sr.entities.InviteGuest.delete(g.id).catch(() => {});
  await sr.entities.InviteRoom.delete(room.id).catch(() => {});
}

// ------------------------------------------------------------------ actions
export async function createRoom(sr, { name, protocol }) {
  await sweepRooms(sr).catch(() => {});
  let code = "";
  for (let i = 0; i < 5 && !code; i++) {
    const candidate = newInviteCode();
    if (!(await findRoom(sr, candidate))) code = candidate;
  }
  if (!code) throw new InviteError(503, "Could not make a code. Try again.");
  const secret = randomSecret();
  const now = new Date().toISOString();
  await sr.entities.InviteRoom.create({
    code,
    host_hash: await sha256(secret),
    host_name: name || "Host",
    protocol,
    status: "open",
    created_at: now,
    last_seen_at: now,
  });
  return { code, secret };
}

export async function joinRoom(sr, { code, name, protocol, peer_id }) {
  const room = await findRoom(sr, code);
  if (!room) throw new InviteError(404, "No game with that code. Check it, or ask the host for a new one.");
  if (room.protocol !== protocol) throw new InviteError(409, "Version mismatch: the host runs a different build.");
  const guests = (await sr.entities.InviteGuest.filter({ room_id: room.id }, { limit: MAX_GUESTS + 1 })).items || [];
  if (guests.length >= MAX_GUESTS) throw new InviteError(429, "Too many players tried this code. Ask the host for a new one.");
  if (guests.some((g) => g.peer_id === peer_id)) throw new InviteError(409, "Try joining again.");
  const secret = randomSecret();
  await sr.entities.InviteGuest.create({
    room_id: room.id,
    peer_id,
    name: name || "Player",
    secret_hash: await sha256(secret),
    to_host: "[]",
    to_guest: "[]",
  });
  return { secret, host_name: room.host_name };
}

/** Host: every guest and the messages they sent. Guest: the messages the host sent. */
export async function poll(sr, caller) {
  const { room, role, guest } = caller;
  if (role === "guest") return { role, messages: parseBox(guest.to_guest) };
  if (Date.now() - Date.parse(room.last_seen_at || room.created_at) > ROOM_TOUCH_MS) {
    await sr.entities.InviteRoom.update(room.id, { last_seen_at: new Date().toISOString() });
  }
  const guests = (await sr.entities.InviteGuest.filter({ room_id: room.id }, { limit: MAX_GUESTS })).items || [];
  return {
    role,
    guests: guests.map((g) => ({ peer_id: g.peer_id, name: g.name, messages: parseBox(g.to_host) })),
  };
}

/** Appends messages to the other side's mailbox. A guest always writes to the host. */
export async function send(sr, caller, { peer_id, messages }) {
  const { room, role } = caller;
  let guest = caller.guest;
  if (role === "host") {
    if (!peer_id) throw new InviteError(400, "peer_id is required");
    guest = ((await sr.entities.InviteGuest.filter({ room_id: room.id, peer_id }, { limit: 1 })).items || [])[0];
    if (!guest) throw new InviteError(404, "That player left.");
  }
  const field = role === "host" ? "to_guest" : "to_host";
  const box = parseBox(guest[field]).concat(messages);
  const text = JSON.stringify(box);
  if (box.length > MAX_MAILBOX || text.length > MAX_MAILBOX_CHARS) {
    throw new InviteError(413, "Too many messages. Try joining again.");
  }
  await sr.entities.InviteGuest.update(guest.id, { [field]: text });
  return { ok: true, count: box.length };
}

// ------------------------------------------------------------------ ICE servers
/**
 * STUN finds each player's public address; TURN relays the traffic when no direct path
 * exists. With a Cloudflare TURN key set as hub secrets (CF_TURN_KEY_ID and
 * CF_TURN_API_TOKEN), each player gets credentials valid for `ttl` seconds.
 * Without them, games still connect wherever STUN is enough (most home routers).
 */
export async function iceServers(keyId, apiToken, { ttl = 6 * 3600, fetchImpl = fetch } = {}) {
  if (!keyId || !apiToken) return STUN_ONLY;
  try {
    const res = await fetchImpl(
      `https://rtc.live.cloudflare.com/v1/turn/keys/${encodeURIComponent(keyId)}/credentials/generate-ice-servers`,
      {
        method: "POST",
        headers: { Authorization: `Bearer ${apiToken}`, "Content-Type": "application/json" },
        body: JSON.stringify({ ttl }),
      },
    );
    if (!res.ok) return STUN_ONLY;
    const data = await res.json();
    const list = Array.isArray(data.iceServers) ? data.iceServers : data.iceServers ? [data.iceServers] : [];
    const servers = list
      .map((s) => ({
        urls: (Array.isArray(s.urls) ? s.urls : [s.urls]).filter((u) => typeof u === "string"),
        ...(s.username ? { username: String(s.username), credential: String(s.credential || "") } : {}),
      }))
      .filter((s) => s.urls.length > 0);
    return servers.length ? servers : STUN_ONLY;
  } catch {
    return STUN_ONLY;
  }
}
