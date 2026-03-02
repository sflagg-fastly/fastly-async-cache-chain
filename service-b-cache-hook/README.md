# Service B (Cache Hook) - debug build (edgecompute.app hostname)

Hostname: `cache-service-b.edgecompute.app`

## What it does
- `GET /fetch/<path>?<query>`
  - Uses synchronous `send()`
  - Uses `set_after_send()` to set TTL/SWR and rewrite cache headers before insertion

## Backend (Service B)
1. `origin_api`
   - address: `http-me.fastly.dev`
   - override host: `http-me.fastly.dev`
   - TLS/SNI hostname: `http-me.fastly.dev`

## Debug headers
- `x-demo-cache-hook: applied`
- `x-demo-ttl: 30`
- `x-demo-swr: 120`
- `x-debug-surrogate-control: max-age=30, stale-while-revalidate=120`
