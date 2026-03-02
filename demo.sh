#!/usr/bin/env bash
set -euo pipefail

SERVICE_A_HOST="${SERVICE_A_HOST:-cache-service-a.edgecompute.app}"
A="https://${SERVICE_A_HOST}"

echo ""
echo "Using Service A: $A"
echo ""

echo "== 0) Sanity check =="
curl -sS -D - "${A}/" -o /dev/null | sed -n '1,20p'
echo ""

echo "== 1) Parallel (async + pass) =="
curl -sS "${A}/parallel" | head -80
echo ""

echo "== 2) Delegated cache proof with /json (stable body) =="
body1="$(curl -sS "${A}/cached/json" | tr -d '\r')"
body2="$(curl -sS "${A}/cached/json" | tr -d '\r')"
if [[ "$body1" == "$body2" ]]; then
  echo "OK: /cached/json body matched across two requests"
else
  echo "NOTE: /cached/json body differed (unexpected for stable endpoint)"
fi
echo ""

echo "== 3) Headers for /cached/json (note x-served-by can vary by POP) =="
curl -sS -D - "${A}/cached/json" -o /dev/null   | egrep -i '^(HTTP/|x-served-by|x-demo-|x-debug-surrogate-control|surrogate-control|cache-control|x-cache|x-cache-hits|age|content-type|content-length)' || true
echo ""

echo "== 4) Override demo: origin says cache=0, edge still caches =="
echo "First request (expect MISS):"
curl -sS -D - "${A}/cached/json?cache=0" -o /dev/null   | egrep -i '^(HTTP/|x-served-by|x-demo-|x-debug-surrogate-control|cache-control|x-cache|x-cache-hits|age|content-type|content-length)' || true
echo ""

echo "Second request (expect HIT):"
curl -sS -D - "${A}/cached/json?cache=0" -o /dev/null   | egrep -i '^(HTTP/|x-served-by|x-demo-|x-debug-surrogate-control|cache-control|x-cache|x-cache-hits|age|content-type|content-length)' || true
echo ""
