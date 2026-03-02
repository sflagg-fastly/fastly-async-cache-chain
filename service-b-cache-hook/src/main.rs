use std::time::Duration;

use fastly::{Error, Request, Response};
use fastly::http::header::CACHE_CONTROL;

const ORIGIN: &str = "https://http-me.fastly.dev";
const TTL_SECS: u64 = 30;
const SWR_SECS: u64 = 120;

#[fastly::main]
fn main(req: Request) -> Result<Response, Error> {
    let path = req.get_url().path().to_string();
    let query = req.get_url().query().unwrap_or("").to_string();

    if req.get_method().as_str() == "GET" && path.starts_with("/fetch/") {
        return fetch_and_cache(&path, &query);
    }

    let mut r = Response::from_status(404).with_body("not found\n");
    r.set_header("x-demo-service", "service-b");
    Ok(r)
}

fn fetch_and_cache(path: &str, query: &str) -> Result<Response, Error> {
    let suffix = path.trim_start_matches("/fetch/");
    let mut origin_url = format!("{}/{}", ORIGIN, suffix);
    if !query.is_empty() {
        origin_url.push('?');
        origin_url.push_str(query);
    }

    let mut r = Request::get(origin_url);
    r.set_header("x-demo-origin", "http-me");

    r.set_after_send(|cand| {
        cand.set_ttl(Duration::from_secs(TTL_SECS));
        cand.set_stale_while_revalidate(Duration::from_secs(SWR_SECS));

        // Surrogate-Control is a surrogate-only header and is typically NOT forwarded to clients.
        // For demo visibility, we mirror it to x-debug-surrogate-control (which WILL be sent).
        cand.set_header("surrogate-control", format!("max-age={}, stale-while-revalidate={}", TTL_SECS, SWR_SECS));
        cand.set_header("x-debug-surrogate-control", format!("max-age={}, stale-while-revalidate={}", TTL_SECS, SWR_SECS));

        // Keep browsers from caching while still allowing edge caching.
        cand.set_header(CACHE_CONTROL, "public, max-age=0");

        cand.set_header("x-demo-service", "service-b");
        cand.set_header("x-demo-cache-hook", "applied");
        cand.set_header("x-demo-ttl", TTL_SECS.to_string());
        cand.set_header("x-demo-swr", SWR_SECS.to_string());
        Ok(())
    });

    let mut resp = r.send("origin_api")?;

    resp.set_header("x-demo-service", "service-b");
    resp.set_header("x-demo-route", "fetch");
    resp.set_header("x-demo-cache-hook", "applied");
    resp.set_header("x-demo-ttl", TTL_SECS.to_string());
    resp.set_header("x-demo-swr", SWR_SECS.to_string());
    Ok(resp)
}
