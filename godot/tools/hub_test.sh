#!/usr/bin/env bash
# Headless web hub test against a local stand-in (tools/hub_mock.py):
#   1. solo: a linked player finishes a bot match and uploads the report;
#   2. online: a linked host and a linked client play; the host uploads one
#      report that carries both players' hub ids.
#
#   godot/tools/hub_test.sh [seconds]      (GODOT=/path/to/godot to override)
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
SECONDS_SOLO="${1:-40}"
HUB_PORT="$((20000 + RANDOM % 20000))"
NET_PORT="$((HUB_PORT + 1))"
OUT="$(mktemp -d)"
HUB="--hub-url=http://127.0.0.1:$HUB_PORT"

python3 tools/hub_mock.py "$HUB_PORT" "$OUT" &
MOCK_PID=$!
trap 'kill $MOCK_PID 2>/dev/null' EXIT
sleep 1

"$GODOT" --headless --path . --fixed-fps 60 -- --autotest --seconds="$SECONDS_SOLO" --hero=nova --hub-link "$HUB" >"$OUT/solo.log" 2>&1
SOLO_RC=$?

"$GODOT" --headless --path . -- --autotest --seconds=30 --host="$NET_PORT" --wait-players=1 --name=Host --hub-link "$HUB" >"$OUT/host.log" 2>&1 &
HOST_PID=$!
sleep 2
"$GODOT" --headless --path . -- --autotest --seconds=30 --join="127.0.0.1:$NET_PORT" --name=Client --hub-link "$HUB" >"$OUT/client.log" 2>&1 &
CLIENT_PID=$!
wait "$HOST_PID"; HOST_RC=$?
wait "$CLIENT_PID"; CLIENT_RC=$?

for side in solo host client; do
  echo "--- $side"
  grep -E "AUTOTEST (HUB|result)|SCRIPT ERROR|^ERROR" "$OUT/$side.log"
done

FAIL=""
[ "$SOLO_RC" -eq 0 ] || FAIL="$FAIL solo-exit=$SOLO_RC"
[ "$HOST_RC" -eq 0 ] || FAIL="$FAIL host-exit=$HOST_RC"
[ "$CLIENT_RC" -eq 0 ] || FAIL="$FAIL client-exit=$CLIENT_RC"
REPORTS=$(wc -l <"$OUT/reports.jsonl" 2>/dev/null || echo 0)
[ "$REPORTS" -eq 2 ] || FAIL="$FAIL reports=$REPORTS(want 2: the client must not report)"
python3 - "$OUT/reports.jsonl" <<'PY' || FAIL="$FAIL report-content"
import json, sys
rows = [json.loads(l) for l in open(sys.argv[1])]
solo, online = rows[0]["report"], rows[1]["report"]
assert solo["schema"] == "prismstrike.match/1" and not solo["online"], solo
assert [p["hub_id"] for p in solo["players"] if not p["bot"]] == [rows[0]["reporter"]], solo["players"]
ids = sorted(p["hub_id"] for p in online["players"] if not p["bot"])
assert online["online"] and len(ids) == 2 and all(ids), ids
assert all(p["hub_id"] == "" for p in online["players"] if p["bot"])
print("reports ok: solo by %s, online with %s" % (rows[0]["reporter"], ids))
PY
if grep -qE "SCRIPT ERROR|^ERROR" "$OUT"/*.log; then FAIL="$FAIL engine-errors"; fi

if [ -z "$FAIL" ]; then
  echo "HUB TEST PASS"
  rm -rf "$OUT"
  exit 0
fi
echo "HUB TEST FAIL:$FAIL. Logs in $OUT"
exit 1
