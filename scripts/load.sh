#!/usr/bin/env bash
# Sends a small, safe amount of normal traffic so the monitoring graphs and logs
# have something to show (Step 5). This is NOT a stress or DDoS test.
#
#   ./scripts/load.sh https://app.your-domain.com [requests=120]
set -uo pipefail

TARGET="${1:?usage: load.sh https://app.your-domain.com [requests]}"
TARGET="${TARGET%/}"
N="${2:-120}"
BODY='{"pickup":{"lng":31.2357,"lat":30.0444},"dropoff":{"lng":31.33,"lat":30.0561}}'

ok=0; other=0; total_ms=0
for i in $(seq 1 "$N"); do
  if [ $((i % 3)) -eq 0 ]; then
    out=$(curl -s -o /dev/null -m 10 -w '%{http_code} %{time_total}' "$TARGET/api/drivers/nearby?lng=31.2357&lat=30.0444")
  else
    out=$(curl -s -o /dev/null -m 10 -w '%{http_code} %{time_total}' -X POST \
      -H 'Content-Type: application/json' -d "$BODY" "$TARGET/api/rides/estimate")
  fi
  status="${out%% *}"
  ms=$(awk -v t="${out##* }" 'BEGIN { printf "%d", t * 1000 }')
  total_ms=$((total_ms + ms))
  if [ "$status" = "200" ]; then ok=$((ok + 1)); else other=$((other + 1)); fi
  sleep 0.25
done

echo "requests: $N   200s: $ok   other: $other   avg latency: $((total_ms / N)) ms"
