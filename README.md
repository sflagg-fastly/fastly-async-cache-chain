# Fastly Compute: two-service intermediary pattern (Rust) with debug headers + demo scripts (edgecompute.app)

This project demonstrates a practical workaround for a Rust limitation:
using `set_after_send()` on a request that is sent via `send_async()` can trigger `HttpCacheApiUnsupported`.

## The core idea

You want both:
1. **Parallelism**: fire multiple backend requests concurrently (`send_async()`).
2. **Cache header control at insertion time**: rewrite/force cache behavior before insertion (`set_after_send()`).

In Rust today, those two do not compose cleanly in a single request path.

### The workaround (service chaining)
- **Service A (Aggregator)**: uses `send_async()` for parallel origin fetches (PASS, no caching), and delegates cacheable work.
- **Service B (Cache Hook)**: uses synchronous `send()` with `set_after_send()` to set TTL/SWR and rewrite cache headers.

## Hostnames
- Service A: `cache-service-a.edgecompute.app`
- Service B: `cache-service-b.edgecompute.app`

Origin used for testing: https://http-me.fastly.dev

## Endpoints

Service A:
- `GET /parallel`  
  Parallel origin fetch using `send_async()` (PASS). Not related to the Fastly Fanout product (pub/sub).
- `GET /cached/<path>?<query>`  
  Delegates to Service B (PASS), preserving Service B's cache/debug headers.

Service B:
- `GET /fetch/<path>?<query>`  
  Origin fetch + `set_after_send()` cache hook.

## Demo: origin says cache=0 but edge still caches

Use `cache=0` (not `no-cache`) for a clean, repeatable MISS → HIT demo.

## Notes on headers

### Why you do not see `Surrogate-Control`
`Surrogate-Control` is generally treated as a surrogate-only header and is typically not forwarded to clients.
For demo visibility, Service B mirrors the value to:
- `x-debug-surrogate-control`

### Why `Age` and `x-cache-hits` jump around
`Age` and `x-cache-hits` are **per POP / cache node**. If requests land on different POPs, you will see different values.
Add `x-served-by` to your header greps to observe POP changes directly.

## Backends to configure

Service B:
- `origin_api` -> `http-me.fastly.dev`  
  override host + SNI: `http-me.fastly.dev`

Service A:
- `origin_api` -> `http-me.fastly.dev`  
  override host + SNI: `http-me.fastly.dev`
- `service_b`  -> `cache-service-b.edgecompute.app`  
  override host + SNI: `cache-service-b.edgecompute.app`

## Deploy

Deploy Service B first, then Service A:

```bash
cd service-b-cache-hook
fastly compute build
fastly compute deploy
# Add domain: cache-service-b.edgecompute.app

cd ../service-a-aggregator
fastly compute build
fastly compute deploy
# Add domain: cache-service-a.edgecompute.app
```

## Run demos

Verbose demo:
```bash
./demo.sh
```

Condensed demo (PASS/FAIL):
```bash
./demo-condensed.sh
```

POP behavior (shows why Age jumps):
```bash
for i in {1..5}; do
  curl -sS -D - https://cache-service-b.edgecompute.app/fetch/json -o /dev/null \
    | egrep -i '^(x-served-by|age|x-cache|x-cache-hits)'
  sleep 1
done
```
