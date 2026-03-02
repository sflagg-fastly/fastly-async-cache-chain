#!/usr/bin/env bash
set -euo pipefail

SERVICE_A_HOST="${SERVICE_A_HOST:-cache-service-a.edgecompute.app}"
SERVICE_B_HOST="${SERVICE_B_HOST:-cache-service-b.edgecompute.app}"

A="https://${SERVICE_A_HOST}"
B="https://${SERVICE_B_HOST}"

pass() { echo "PASS  $*"; }
fail() { echo "FAIL  $*"; exit 1; }

val() {
  curl -sS -D - "$1" -o /dev/null     | awk -v IGNORECASE=1 -v h="$2" 'BEGIN{FS=": "} tolower($1)==tolower(h){print $2; exit}'     | tr -d "\r"
}

is_200() {
  curl -sS -o /dev/null -w "%{http_code}" "$1" | grep -q '^200$'
}

is_hit() {
  local xc
  xc="$(val "$1" "x-cache")"
  echo "$xc" | grep -qi 'HIT'
}

has_hook() {
  curl -sS -D - "$1" -o /dev/null | egrep -qi '^x-demo-cache-hook:\s*applied'
}

has_debug_sc() {
  curl -sS -D - "$1" -o /dev/null | egrep -qi '^x-debug-surrogate-control:\s*max-age=30,'
}

echo ""
echo "Targets:"
echo "  Service A: $A"
echo "  Service B: $B"
echo ""

echo "== 0) Sanity =="
is_200 "${A}/" || fail "Service A / not 200"
is_200 "${B}/fetch/json" || fail "Service B /fetch/json not 200"
pass "Service A reachable"
pass "Service B reachable"

echo ""
echo "== 1) Service B caches =="
curl -sS "${B}/fetch/json" >/dev/null
is_hit "${B}/fetch/json" && pass "Service B /fetch/json HIT" || fail "Service B /fetch/json not HIT"
has_hook "${B}/fetch/json" && pass "Service B hook applied" || fail "Service B hook missing"
has_debug_sc "${B}/fetch/json" && pass "Surrogate policy visible (x-debug-surrogate-control)" || fail "Missing x-debug-surrogate-control"

echo ""
echo "== 2) Service A chains to Service B =="
curl -sS "${A}/cached/json" >/dev/null
is_hit "${A}/cached/json" && pass "Chained /cached/json shows HIT" || fail "Chained /cached/json not HIT"
has_hook "${A}/cached/json" && pass "Chained response includes hook headers" || fail "Chained response missing hook headers"
has_debug_sc "${A}/cached/json" && pass "Chained response includes x-debug-surrogate-control" || fail "Chained missing x-debug-surrogate-control"
[[ "$(val "${A}/cached/json" "x-demo-cache")" == "pass" ]] && pass "Service A PASS on /cached/*" || fail "Service A not PASS on /cached/*"

echo ""
echo "== 3) Override demo (cache=0) =="
curl -sS "${A}/cached/json?cache=0" >/dev/null
if is_hit "${A}/cached/json?cache=0"; then
  pass "Override already HIT"
else
  curl -sS "${A}/cached/json?cache=0" >/dev/null
  is_hit "${A}/cached/json?cache=0" && pass "Override becomes HIT" || fail "Override did not become HIT"
fi
has_hook "${A}/cached/json?cache=0" && pass "Override path hook applied" || fail "Override path hook missing"
has_debug_sc "${A}/cached/json?cache=0" && pass "Override includes x-debug-surrogate-control" || fail "Override missing x-debug-surrogate-control"

echo ""
echo "== 4) Parallel endpoint =="
p="$(curl -sS "${A}/parallel")"
echo "$p" | grep -q '"results"' || fail "/parallel missing results"
okc="$(echo "$p" | grep -o '"ok": true' | wc -l | tr -d ' ')"
[[ "$okc" -ge 3 ]] && pass "/parallel ok_count=$okc" || fail "/parallel ok_count=$okc (<3)"

echo ""
pass "All checks complete"
