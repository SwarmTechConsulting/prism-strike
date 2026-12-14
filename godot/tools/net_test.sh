#!/usr/bin/env bash
# Headless online test on localhost, in real time:
#   - a host and a client play a full match, each driven by the autopilot,
#     with bots in the other four slots;
#   - a second client drops in mid-match (taking over a bot) and drops out
#     again (a bot takes the slot back).
# Passes when every process reports PASS, the host saw the drop-in and the
# drop-out, and host and client agree on the final score.
#
#   godot/tools/net_test.sh [seconds]      (GODOT=/path/to/godot to override)
#   HOST_ARGS="--map=neon_vault --mode=payload" godot/tools/net_test.sh   (the host picks; clients follow the lobby)
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
MATCH_SECONDS="${1:-60}"
PORT="${PORT:-$((20000 + RANDOM % 20000))}"
OUT="$(mktemp -d)"

"$GODOT" --headless --path . -- --autotest --seconds="$MATCH_SECONDS" --host="$PORT" --wait-players=1 --name=Host ${HOST_ARGS:-} >"$OUT/host.log" 2>&1 &
HOST_PID=$!
sleep 2
"$GODOT" --headless --path . -- --autotest --seconds="$MATCH_SECONDS" --join="127.0.0.1:$PORT" --name=Client >"$OUT/client.log" 2>&1 &
CLIENT_PID=$!
sleep 8
"$GODOT" --headless --path . -- --autotest --join="127.0.0.1:$PORT" --name=Latecomer --leave-after=8 >"$OUT/late.log" 2>&1 &
LATE_PID=$!

wait "$HOST_PID"; HOST_RC=$?
wait "$CLIENT_PID"; CLIENT_RC=$?
wait "$LATE_PID"; LATE_RC=$?

for side in host client late; do
  echo "--- $side"
  grep -E "AUTOTEST|NET |ERROR|SCRIPT ERROR" "$OUT/$side.log"
done

HOST_SCORE=$(grep -oE "score_blue=[0-9]+ score_red=[0-9]+" "$OUT/host.log" | head -1)
CLIENT_SCORE=$(grep -oE "score_blue=[0-9]+ score_red=[0-9]+" "$OUT/client.log" | head -1)
FAIL=""
[ "$HOST_RC" -eq 0 ] || FAIL="$FAIL host-exit=$HOST_RC"
[ "$CLIENT_RC" -eq 0 ] || FAIL="$FAIL client-exit=$CLIENT_RC"
[ "$LATE_RC" -eq 0 ] || FAIL="$FAIL late-exit=$LATE_RC"
grep -q "late_joins=1 drops=1" "$OUT/host.log" || FAIL="$FAIL no-drop-in-out"
{ [ -n "$HOST_SCORE" ] && [ "$HOST_SCORE" = "$CLIENT_SCORE" ]; } || FAIL="$FAIL score-mismatch('$HOST_SCORE' vs '$CLIENT_SCORE')"
if grep -qE "SCRIPT ERROR|^ERROR" "$OUT"/*.log; then FAIL="$FAIL engine-errors"; fi

if [ -z "$FAIL" ]; then
  echo "NET TEST PASS ($HOST_SCORE)"
  rm -rf "$OUT"
  exit 0
fi
echo "NET TEST FAIL:$FAIL. Logs in $OUT"
exit 1
