#!/usr/bin/env bash
# Plays N full all-bot matches headless (faster than real time) and appends
# their results to a match log, for a first look at hero balance before real
# players' data comes in. Bots pick heroes at random, one per role per team.
#
#   godot/tools/telemetry/bot_sim.sh 40     # 40 matches
#   python3 godot/tools/telemetry/balance_report.py --log /tmp/prismstrike-sim.jsonl
#
# Env: GODOT (path to the Godot 4.7 binary, default "godot"), LOG (default
# /tmp/prismstrike-sim.jsonl), SECONDS_PER_MATCH (default 300, the full clock).
set -euo pipefail
N=${1:-20}
GODOT=${GODOT:-godot}
LOG=${LOG:-/tmp/prismstrike-sim.jsonl}
SECS=${SECONDS_PER_MATCH:-300}
DIR="$(cd "$(dirname "$0")/../.." && pwd)"
ok=0
for i in $(seq 1 "$N"); do
  # PRISMSTRIKE_TELEMETRY=0: simulated matches never go to PostHog
  if PRISMSTRIKE_TELEMETRY=0 "$GODOT" --headless --path "$DIR" --fixed-fps 60 -- --autotest --seconds="$SECS" \
      --match-log="$LOG" >/dev/null 2>&1; then
    ok=$((ok + 1))
  fi
  printf '\rmatch %d/%d' "$i" "$N"
done
echo
echo "$ok of $N matches finished; results in $LOG"
