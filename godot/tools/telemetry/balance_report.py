#!/usr/bin/env python3
"""Hero balance report for PrismStrike.

Reads match results (schema prismstrike.match/1, see docs/match-result-schema.md)
and writes a self-contained HTML page with per-hero win rate, pick rate, K/D,
damage, healing and ability use, plus a plain-text summary on stdout.

Sources (pick one; stdlib only, no installs):
  --log FILE [FILE ...]   JSON-lines match logs. Default: this machine's
                          user://telemetry/matches.jsonl (every match you played).
  --posthog               Every player's matches from PostHog, via its query API.
                          Needs POSTHOG_PERSONAL_API_KEY (a personal API key with
                          query:read) and POSTHOG_PROJECT_ID; POSTHOG_APP_HOST
                          defaults to https://eu.posthog.com.

Filters: --days N, --mode tdm, --map lumen_terrace, --humans-only, --min-version 0.5.0.

Examples:
  python3 godot/tools/telemetry/balance_report.py --out balance.html
  python3 godot/tools/telemetry/balance_report.py --posthog --days 14 --humans-only --out balance.html
  godot/tools/telemetry/bot_sim.sh 40 && python3 godot/tools/telemetry/balance_report.py --log /tmp/prismstrike-sim.jsonl
"""

import argparse
import datetime as dt
import html
import json
import math
import os
import platform
import sys
import urllib.request

HEROES_JSON = os.path.join(os.path.dirname(__file__), "..", "..", "data", "heroes.json")
ROLE_ORDER = ["fighter", "mage", "healer"]


def default_log_path():
    home = os.path.expanduser("~")
    system = platform.system()
    if system == "Windows":
        base = os.path.join(os.environ.get("APPDATA", home), "Godot", "app_userdata")
    elif system == "Darwin":
        base = os.path.join(home, "Library", "Application Support", "Godot", "app_userdata")
    else:
        base = os.path.join(os.environ.get("XDG_DATA_HOME", os.path.join(home, ".local", "share")), "godot", "app_userdata")
    return os.path.join(base, "PrismStrike", "telemetry", "matches.jsonl")


# ------------------------------------------------------------------ loading
def rows_from_logs(paths):
    """One row per player line, with match fields copied in."""
    rows = []
    seen = set()
    for path in paths:
        for p in (path, path + ".old"):
            if not os.path.exists(p):
                continue
            with open(p, encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if not line:
                        continue
                    try:
                        m = json.loads(line)
                    except json.JSONDecodeError:
                        continue
                    if m.get("match_id") in seen:
                        continue
                    seen.add(m.get("match_id"))
                    rows.extend(rows_from_match(m))
    return rows


def rows_from_match(m):
    out = []
    for p in m.get("players", []):
        r = dict(p)
        for k in ("match_id", "mode", "map", "online", "game_version", "ended_at", "winner"):
            r[k] = m.get(k)
        r["result"] = "draw" if m.get("winner") == "draw" else ("win" if p.get("team") == m.get("winner") else "loss")
        out.append(r)
    return out


def rows_from_posthog(days):
    key = os.environ.get("POSTHOG_PERSONAL_API_KEY", "").strip()
    project = os.environ.get("POSTHOG_PROJECT_ID", "").strip()
    host = os.environ.get("POSTHOG_APP_HOST", "https://eu.posthog.com").strip().rstrip("/")
    if not key or not project:
        sys.exit("Set POSTHOG_PERSONAL_API_KEY and POSTHOG_PROJECT_ID (see godot/docs/telemetry.md).")
    rows = []
    offset = 0
    page = 50000
    while True:
        query = (
            "SELECT properties FROM events WHERE event = 'hero_result' "
            f"AND timestamp > now() - INTERVAL {int(days)} DAY ORDER BY timestamp LIMIT {page} OFFSET {offset}"
        )
        req = urllib.request.Request(
            f"{host}/api/projects/{project}/query/",
            data=json.dumps({"query": {"kind": "HogQLQuery", "query": query}}).encode(),
            headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json"},
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=120) as resp:
            data = json.load(resp)
        batch = data.get("results", [])
        for (props,) in batch:
            rows.append(json.loads(props) if isinstance(props, str) else props)
        if len(batch) < page:
            break
        offset += page
    return rows


# ------------------------------------------------------------------ stats
def wilson(wins, n, z=1.96):
    if n == 0:
        return (0.0, 0.0, 1.0)
    p = wins / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return (p, max(0.0, c - h), min(1.0, c + h))


def version_tuple(v):
    try:
        return tuple(int(x) for x in str(v).split("."))
    except ValueError:
        return (0,)


def summarise(rows, heroes):
    by = {}
    for r in rows:
        by.setdefault(r.get("hero", "?"), []).append(r)
    total_lines = len(rows)
    out = []
    for hid, rs in by.items():
        n = len(rs)
        decided = [r for r in rs if r.get("result") != "draw"]
        wins = sum(1 for r in decided if r.get("result") == "win")
        p, lo, hi = wilson(wins, len(decided))
        minutes = sum(float(r.get("seconds_played", 0)) for r in rs) / 60.0 or 1e-9
        kills = sum(int(r.get("kills", 0)) for r in rs)
        deaths = sum(int(r.get("deaths", 0)) for r in rs)
        h = heroes.get(hid, {})
        flag = ""
        if len(decided) >= 20 and lo > 0.5:
            flag = "strong"
        elif len(decided) >= 20 and hi < 0.5:
            flag = "weak"
        out.append({
            "hero": hid,
            "name": (h.get("callsign") or hid).title(),
            "role": r_role(rs, h),
            "lines": n,
            "matches": len({r.get("match_id") for r in rs}),
            "pick_share": n / total_lines if total_lines else 0,
            "decided": len(decided),
            "wins": wins,
            "win_rate": p, "win_lo": lo, "win_hi": hi,
            "kd": kills / max(1, deaths),
            "kills_10": kills / minutes * 10,
            "deaths_10": deaths / minutes * 10,
            "damage_10": sum(float(r.get("damage", 0)) for r in rs) / minutes * 10,
            "healing_10": sum(float(r.get("healing", 0)) for r in rs) / minutes * 10,
            "taken_10": sum(float(r.get("damage_taken", 0)) for r in rs) / minutes * 10,
            "abilities_min": sum(int(r.get("abilities", 0)) for r in rs) / minutes,
            "ults_10": sum(int(r.get("ultimates", 0)) for r in rs) / minutes * 10,
            "hs_kill_pct": sum(int(r.get("headshot_kills", 0)) for r in rs) / max(1, kills),
            "mvp_rate": sum(1 for r in rs if r.get("mvp")) / n,
            "split": damage_split(rs),
            "ult_secs": ult_secs(rs),
            "ult_kills_per": sum(int(r.get("ult_kills", 0) or 0) for r in rs) / max(1, sum(int(r.get("ultimates", 0)) for r in rs)),
            "flag": flag,
        })
    out.sort(key=lambda s: (ROLE_ORDER.index(s["role"]) if s["role"] in ROLE_ORDER else 9, -s["win_rate"]))
    return out


def damage_split(rs):
    """Weapon / ability / ultimate share of damage, from damage_by (game 0.5+); "" for older logs."""
    tot = {"weapon": 0.0, "ability": 0.0, "ultimate": 0.0}
    for r in rs:
        by = r.get("damage_by")
        if isinstance(by, str):
            try:
                by = json.loads(by)
            except ValueError:
                by = None
        if isinstance(by, dict):
            for k in tot:
                tot[k] += float(by.get(k, 0) or 0)
    total = sum(tot.values())
    if total <= 0:
        return ""
    return " / ".join(f"{tot[k] / total:.0%}" for k in ("weapon", "ability", "ultimate"))


def ult_secs(rs):
    """Average seconds to charge an ultimate, weighted by how many were charged (game 0.7+); 0 if unknown."""
    n = sum(int(r.get("ults_charged", 0) or 0) for r in rs)
    if n == 0:
        return 0.0
    return sum(float(r.get("ult_charge_s", 0) or 0) * int(r.get("ults_charged", 0) or 0) for r in rs) / n


def r_role(rs, h):
    return h.get("className") or next((r.get("role") for r in rs if r.get("role")), "")


def load_heroes():
    try:
        with open(HEROES_JSON, encoding="utf-8") as f:
            data = json.load(f)
        items = data.get("heroes", data) if isinstance(data, dict) else data
        if isinstance(items, dict):
            items = list(items.values())
        return {h["id"]: h for h in items if isinstance(h, dict) and "id" in h}
    except (OSError, ValueError, KeyError):
        return {}


# ------------------------------------------------------------------ output
def text_table(stats, meta):
    lines = [meta, ""]
    lines.append(f"{'Hero':<10} {'Role':<8} {'Lines':>6} {'Win%':>6} {'95% CI':>13} {'K/D':>5} {'Dmg/10m':>8} {'Heal/10m':>8} {'Abil/min':>8} {'Wpn/Abil/Ult dmg':>17} {'s/ult':>6} {'K/ult':>5}  Flag")
    for s in stats:
        lines.append(
            f"{s['name']:<10} {s['role']:<8} {s['lines']:>6} {s['win_rate']*100:>5.1f}% "
            f"{s['win_lo']*100:>5.1f}-{s['win_hi']*100:<5.1f}% {s['kd']:>5.2f} {s['damage_10']:>8.0f} {s['healing_10']:>8.0f} {s['abilities_min']:>8.2f} {s['split']:>17} {s['ult_secs']:>6.0f} {s['ult_kills_per']:>5.2f}  {s['flag']}"
        )
    return "\n".join(lines)


def svg_win_chart(stats):
    """Dot-and-whisker: win rate with its 95% interval per hero, 50% reference line."""
    row_h, left, width, right = 34, 120, 520, 60
    height = row_h * len(stats) + 46
    x = lambda v: left + v * width  # noqa: E731
    parts = [f'<svg viewBox="0 0 {left + width + right} {height}" role="img" aria-label="Win rate by hero with 95% intervals" class="chart">']
    for t in (0, 0.25, 0.5, 0.75, 1.0):
        parts.append(f'<line x1="{x(t):.1f}" x2="{x(t):.1f}" y1="8" y2="{height - 30}" class="{"ref" if t == 0.5 else "grid"}"/>')
        parts.append(f'<text x="{x(t):.1f}" y="{height - 10}" class="axis" text-anchor="middle">{int(t * 100)}%</text>')
    for i, s in enumerate(stats):
        y = 24 + i * row_h
        role = s["role"] if s["role"] in ROLE_ORDER else "other"
        tip = (f"{s['name']} ({s['role']}): {s['win_rate']*100:.1f}% win rate, 95% interval "
               f"{s['win_lo']*100:.0f} to {s['win_hi']*100:.0f}%, {s['decided']} decided games")
        parts.append(f'<g class="row"><title>{html.escape(tip)}</title>')
        parts.append(f'<rect x="0" y="{y - row_h / 2}" width="{left + width + right}" height="{row_h}" class="hit"/>')
        parts.append(f'<text x="{left - 14}" y="{y + 5}" class="label" text-anchor="end">{html.escape(s["name"])}</text>')
        parts.append(f'<line x1="{x(s["win_lo"]):.1f}" x2="{x(s["win_hi"]):.1f}" y1="{y}" y2="{y}" class="whisker {role}"/>')
        parts.append(f'<circle cx="{x(s["win_rate"]):.1f}" cy="{y}" r="6" class="dot {role}"/>')
        parts.append(f'<text x="{x(s["win_hi"]) + 10:.1f}" y="{y + 5}" class="value">{s["win_rate"]*100:.0f}%</text></g>')
    parts.append("</svg>")
    return "".join(parts)


def html_report(stats, meta, n_matches, n_lines):
    cols = [
        ("name", "Hero", "{}"), ("role", "Role", "{}"), ("lines", "Games", "{}"),
        ("pick_share", "Pick share", "{:.0%}"), ("win_rate", "Win rate", "{:.1%}"),
        ("win_ci", "95% interval", "{}"), ("kd", "K/D", "{:.2f}"), ("kills_10", "Kills/10m", "{:.1f}"),
        ("deaths_10", "Deaths/10m", "{:.1f}"), ("damage_10", "Damage/10m", "{:,.0f}"),
        ("healing_10", "Healing/10m", "{:,.0f}"), ("taken_10", "Taken/10m", "{:,.0f}"),
        ("abilities_min", "Abilities/min", "{:.2f}"), ("ults_10", "Ults/10m", "{:.2f}"),
        ("ult_secs", "Secs to ult", "{:.0f}"), ("ult_kills_per", "Kills per ult", "{:.2f}"),
        ("hs_kill_pct", "Headshot kills", "{:.0%}"), ("mvp_rate", "MVP", "{:.0%}"),
        ("split", "Damage: weapon / ability / ult", "{}"), ("flag", "Flag", "{}"),
    ]
    head = "".join(f"<th>{c[1]}</th>" for c in cols)
    body = []
    for s in stats:
        s = dict(s, win_ci=f"{s['win_lo']*100:.0f} to {s['win_hi']*100:.0f}%")
        tds = []
        for key, _, fmt in cols:
            v = s[key]
            cls = ' class="num"' if isinstance(v, (int, float)) else ""
            if key == "flag" and v:
                v = "▲ wins too often" if v == "strong" else "▼ wins too rarely"
                cls = f' class="flag {s["flag"]}"'
            elif key == "role":
                v = f'<span class="sw {s["role"]}"></span>{html.escape(str(v))}'
                tds.append(f"<td>{v}</td>")
                continue
            tds.append(f"<td{cls}>{html.escape(fmt.format(v)) if not isinstance(v, str) or key != 'flag' else v}</td>")
        body.append("<tr>" + "".join(tds) + "</tr>")
    generated = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    return f"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>PrismStrike hero balance</title>
<style>
.viz-root {{ color-scheme: light; --surface-1:#ffffff; --surface-2:#f6f6f8; --text-primary:#191919; --text-secondary:#666666;
  --grid:#e4e4e8; --ref:#9a9aa2; --fighter:#257de0; --mage:#f47230; --healer:#00b894; --other:#888888; }}
@media (prefers-color-scheme: dark) {{ :root:where(:not([data-theme="light"])) .viz-root {{ color-scheme: dark; --surface-1:#191919; --surface-2:#222226;
  --text-primary:#efefef; --text-secondary:#9c9c9c; --grid:#303036; --ref:#6c6c74; --fighter:#338ced; --mage:#e76624; --healer:#00a888; }} }}
body {{ margin:0; }}
.viz-root {{ background:var(--surface-1); color:var(--text-primary); font:15px/1.45 system-ui, -apple-system, "Segoe UI", sans-serif; padding:28px 32px 48px; min-height:100vh; box-sizing:border-box; }}
h1 {{ font-size:24px; margin:0 0 4px; }} h2 {{ font-size:17px; margin:32px 0 6px; }}
.meta, .note {{ color:var(--text-secondary); margin:0 0 4px; }}
.legend {{ display:flex; gap:18px; margin:10px 0 4px; color:var(--text-secondary); }}
.sw {{ display:inline-block; width:10px; height:10px; border-radius:50%; margin-right:6px; vertical-align:baseline; }}
.sw.fighter, .dot.fighter {{ background:var(--fighter); fill:var(--fighter); }} .whisker.fighter {{ stroke:var(--fighter); }}
.sw.mage, .dot.mage {{ background:var(--mage); fill:var(--mage); }} .whisker.mage {{ stroke:var(--mage); }}
.sw.healer, .dot.healer {{ background:var(--healer); fill:var(--healer); }} .whisker.healer {{ stroke:var(--healer); }}
.sw.other, .dot.other {{ background:var(--other); fill:var(--other); }} .whisker.other {{ stroke:var(--other); }}
.chart {{ width:100%; max-width:760px; display:block; }}
.chart .grid {{ stroke:var(--grid); stroke-width:1; }} .chart .ref {{ stroke:var(--ref); stroke-width:1.5; stroke-dasharray:4 4; }}
.chart .axis, .chart .value {{ fill:var(--text-secondary); font-size:12px; }} .chart .label {{ fill:var(--text-primary); font-size:14px; }}
.chart .whisker {{ stroke-width:2; stroke-linecap:round; }} .chart .dot {{ stroke:var(--surface-1); stroke-width:2; }}
.chart .hit {{ fill:transparent; }} .chart .row:hover .hit {{ fill:var(--surface-2); }}
table {{ border-collapse:collapse; margin-top:8px; font-variant-numeric:tabular-nums; }}
th, td {{ padding:6px 10px; border-bottom:1px solid var(--grid); text-align:left; white-space:nowrap; }}
th {{ color:var(--text-secondary); font-weight:600; font-size:13px; }} td.num {{ text-align:right; }}
.flag {{ font-weight:600; }}
.scroll {{ overflow-x:auto; }}
</style></head>
<body><div class="viz-root">
<h1>PrismStrike hero balance</h1>
<p class="meta">{html.escape(meta)}</p>
<p class="meta">{n_matches} matches, {n_lines} hero games. Generated {generated}.</p>
<h2>Win rate by hero</h2>
<p class="note">Dot is the win rate, the line is its 95% interval (draws left out). A hero is flagged only when the whole interval sits above or below 50% with at least 20 decided games.</p>
<div class="legend"><span><span class="sw fighter"></span>Fighter</span><span><span class="sw mage"></span>Mage</span><span><span class="sw healer"></span>Healer</span></div>
{svg_win_chart(stats)}
<h2>Per hero</h2>
<p class="note">Rates are per 10 minutes on the field, so heroes who joined late or left early compare fairly. Healing counts hero healing only, not health packs. Secs to ult is the average time from joining (or the last ultimate) to a full charge; Kills per ult counts kills whose final hit came from the ultimate.</p>
<div class="scroll"><table><thead><tr>{head}</tr></thead><tbody>{''.join(body)}</tbody></table></div>
</div></body></html>
"""


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--log", nargs="*", help="match log files (JSON lines)")
    ap.add_argument("--posthog", action="store_true", help="read hero_result events from PostHog")
    ap.add_argument("--days", type=int, default=30)
    ap.add_argument("--mode")
    ap.add_argument("--map")
    ap.add_argument("--humans-only", action="store_true", help="leave bot lines out")
    ap.add_argument("--min-version", help="only matches from this game version up")
    ap.add_argument("--out", default="balance-report.html")
    ap.add_argument("--json", help="also write the per-hero numbers as JSON here")
    a = ap.parse_args()

    if a.posthog:
        rows = rows_from_posthog(a.days)
        source = f"PostHog, last {a.days} days"
    else:
        paths = a.log or [default_log_path()]
        rows = rows_from_logs(paths)
        source = "match log " + ", ".join(paths)
        cutoff = dt.datetime.now(dt.timezone.utc) - dt.timedelta(days=a.days)
        def recent(r):
            try:
                return dt.datetime.fromisoformat(str(r.get("ended_at", "")).replace("Z", "+00:00")) >= cutoff
            except ValueError:
                return True
        rows = [r for r in rows if recent(r)]
    filters = []
    if a.mode:
        rows = [r for r in rows if r.get("mode") == a.mode]
        filters.append(f"mode {a.mode}")
    if a.map:
        rows = [r for r in rows if r.get("map") == a.map]
        filters.append(f"map {a.map}")
    if a.humans_only:
        rows = [r for r in rows if not r.get("bot")]
        filters.append("humans only")
    if a.min_version:
        rows = [r for r in rows if version_tuple(r.get("game_version", "0")) >= version_tuple(a.min_version)]
        filters.append(f"version {a.min_version}+")
    if not rows:
        sys.exit(f"No matches found ({source}). Play a match, run tools/telemetry/bot_sim.sh, or check the PostHog keys.")

    stats = summarise(rows, load_heroes())
    meta = f"Source: {source}" + (f". Filters: {', '.join(filters)}" if filters else "") + "."
    n_matches = len({r.get("match_id") for r in rows})
    with open(a.out, "w", encoding="utf-8") as f:
        f.write(html_report(stats, meta, n_matches, len(rows)))
    if a.json:
        with open(a.json, "w", encoding="utf-8") as f:
            json.dump({"meta": meta, "matches": n_matches, "heroes": stats}, f, indent=2)
    print(text_table(stats, meta))
    print(f"\nWrote {a.out}")


if __name__ == "__main__":
    main()
