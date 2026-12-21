#!/usr/bin/env bash
# Safe security test for YOUR OWN site only (same idea as Lab 7's attacks.sh).
# Sends harmless look-alike attack requests and prints the HTTP status of each,
# so you can see Cloudflare flip them from 200 to 403 / 429.
#
#   ./scripts/attacks.sh https://app.your-domain.com
#
# Expected: 200 = reached the app, 403 = blocked by WAF/bot rules,
#           429 = rate limited, 302 = sent to Cloudflare Access login.
set -uo pipefail

TARGET="${1:?usage: attacks.sh https://app.your-domain.com}"
TARGET="${TARGET%/}"
case "$TARGET" in http://*|https://*) ;; *) TARGET="https://$TARGET" ;; esac

code() { curl -s -o /dev/null -m 10 -w '%{http_code}' "$@"; }
row()  { printf '%-44s %s\n' "$1" "$2"; }

echo "Target: $TARGET"
printf '%-44s %s\n' "TEST" "STATUS"
printf '%-44s %s\n' "----" "------"
row "Baseline GET /"                         "$(code "$TARGET/")"
row "Baseline GET /api/health"               "$(code "$TARGET/api/health")"
row "SQL injection (query)"                  "$(code "$TARGET/api/search?q=1%27%20UNION%20SELECT%20password")"
row "SQL injection (' or 1=1)"               "$(code "$TARGET/api/search?q=%27%20or%201%3D1")"
row "XSS (query)"                            "$(code "$TARGET/api/search?q=%3Cscript%3Ealert(1)%3C%2Fscript%3E")"
row "Path traversal (query)"                 "$(code "$TARGET/api/search?q=..%2F..%2Fetc%2Fpasswd")"
row "Log4Shell header"                       "$(code -H 'X-Api-Version: ${jndi:ldap://127.0.0.1/a}' "$TARGET/")"
row "Scanner user agent (sqlmap)"            "$(code -A 'sqlmap/1.8' "$TARGET/")"
row "AI crawler (GPTBot)"                    "$(code -A 'GPTBot/1.0' "$TARGET/")"
row "AI crawler (ClaudeBot)"                 "$(code -A 'ClaudeBot/1.0' "$TARGET/")"
row "Ops page /admin (Access)"               "$(code "$TARGET/admin")"
row "Ops API /api/admin/stats (Access)"      "$(code "$TARGET/api/admin/stats")"

printf '%-44s ' "15x POST /api/login (rate limit)"
for _ in $(seq 1 15); do
  printf '%s ' "$(code -X POST -H 'Content-Type: application/json' -d '{"user":"x","pin":"0000"}' "$TARGET/api/login")"
done
echo
