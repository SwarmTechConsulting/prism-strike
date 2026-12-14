#!/usr/bin/env bash
# Headless all-bot match on every map in every mode. Each run must PASS: the
# navmesh bakes, bots trade kills, and the bots actually play the objective
# (capture the zone, move the core, finish a round).
#
#   godot/tools/smoke_all.sh [seconds]      (GODOT=/path/to/godot to override)
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
SECONDS_PER_MATCH="${1:-90}"
MAPS="lumen_terrace halo_crescent neon_vault"
MODES="tdm control payload elim"
FAIL=""
for map in $MAPS; do
  for mode in $MODES; do
    out=$("$GODOT" --headless --path . --fixed-fps 60 -- --autotest --seconds="$SECONDS_PER_MATCH" --map="$map" --mode="$mode" 2>&1)
    rc=$?
    echo "$out" | grep -E "AUTOTEST (map|objective|result)|SCRIPT ERROR"
    if [ "$rc" -ne 0 ] || echo "$out" | grep -q "SCRIPT ERROR"; then
      FAIL="$FAIL $map/$mode"
    fi
  done
done
if [ -n "$FAIL" ]; then
  echo "SMOKE ALL FAIL:$FAIL"
  exit 1
fi
echo "SMOKE ALL PASS"
