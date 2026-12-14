#!/usr/bin/env python3
"""Bot balance simulation for PrismStrike: plays all-bot matches headless across
every map and mode, several at once, and appends the results to a match log
that balance_report.py reads.

  python3 godot/tools/telemetry/balance_sim.py --per-combo 20 --log /tmp/sim.jsonl
  python3 godot/tools/telemetry/balance_sim.py --per-combo 10 --maps neon_vault --modes tdm,control
  # fix heroes for a matchup test; open roles stay random:
  python3 godot/tools/telemetry/balance_sim.py --per-combo 10 -- --blue=prism --red=cinder
  python3 godot/tools/telemetry/balance_report.py --log /tmp/sim.jsonl --out balance.html

Env: GODOT (path to the Godot 4.7 binary, default "godot"). Stdlib only.
Simulated matches never go to PostHog (PRISMSTRIKE_TELEMETRY=0).
"""

import argparse
import concurrent.futures as cf
import itertools
import os
import subprocess
import sys
import tempfile

GODOT_DIR = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
MAPS = ["lumen_terrace", "halo_crescent", "neon_vault"]
MODES = ["tdm", "control", "payload", "elim"]


def play(godot, map_id, mode_id, log, seconds, extra):
    cmd = [godot, "--headless", "--path", GODOT_DIR, "--fixed-fps", "60", "--", "--autotest",
           f"--seconds={seconds}", f"--map={map_id}", f"--mode={mode_id}", f"--match-log={log}"] + extra
    env = dict(os.environ, PRISMSTRIKE_TELEMETRY="0")
    r = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=env, timeout=seconds * 2 + 120)
    return r.returncode == 0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--per-combo", type=int, default=10, help="matches per map and mode (default 10)")
    ap.add_argument("--maps", default=",".join(MAPS))
    ap.add_argument("--modes", default=",".join(MODES))
    ap.add_argument("--log", default="/tmp/prismstrike-sim.jsonl")
    ap.add_argument("--seconds", type=int, default=420, help="autotest cap; matches normally end on their own clock or score")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 2)
    ap.add_argument("extra", nargs="*", help="extra game args after --, e.g. --blue=prism --red=cinder")
    a = ap.parse_args()
    godot = os.environ.get("GODOT", "godot")
    runs = [c for c in itertools.product(a.maps.split(","), a.modes.split(",")) for _ in range(a.per_combo)]
    ok = 0
    # one log per match, merged at the end: the game rotates a big log, and parallel appends could interleave
    with tempfile.TemporaryDirectory() as tmp, cf.ThreadPoolExecutor(a.jobs) as pool:
        futs = [pool.submit(play, godot, m, mo, os.path.join(tmp, f"{n}.jsonl"), a.seconds, a.extra)
                for n, (m, mo) in enumerate(runs)]
        for i, f in enumerate(cf.as_completed(futs), 1):
            try:
                ok += bool(f.result())
            except subprocess.TimeoutExpired:
                pass
            print(f"\rmatch {i}/{len(runs)}", end="", file=sys.stderr, flush=True)
        with open(a.log, "a", encoding="utf-8") as out:
            for n in range(len(runs)):
                part = os.path.join(tmp, f"{n}.jsonl")
                if os.path.exists(part):
                    with open(part, encoding="utf-8") as f:
                        out.write(f.read())
    print(f"\n{ok} of {len(runs)} matches finished; results in {a.log}", file=sys.stderr)


if __name__ == "__main__":
    main()
