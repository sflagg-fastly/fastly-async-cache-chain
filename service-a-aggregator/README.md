# Service A (Aggregator) - debug build (edgecompute.app hostnames)

Hostname: `cache-service-a.edgecompute.app`

## What it does
- `GET /parallel` runs **parallel** origin calls using `send_async()` (PASS, no caching)
- `GET /cached/<path>?<query>` delegates to Service B (PASS, avoids double caching)

## Backends (Service A)
1. `origin_api`
   - address: `http-me.fastly.dev`
   - override host: `http-me.fastly.dev`
   - TLS/SNI hostname: `http-me.fastly.dev`
2. `service_b`
   - address: `cache-service-b.edgecompute.app`
   - override host: `cache-service-b.edgecompute.app`
   - TLS/SNI hostname: `cache-service-b.edgecompute.app`

## Debug headers
- `x-demo-route: parallel|delegate`
- `x-demo-cache: pass`
