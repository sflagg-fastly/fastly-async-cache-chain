use fastly::{Error, Request, Response};
use fastly::http::header::CONTENT_TYPE;
use serde_json::json;

const ORIGIN: &str = "https://http-me.fastly.dev";
const SERVICE_B_HOST: &str = "cache-service-b.edgecompute.app";

#[fastly::main]
fn main(req: Request) -> Result<Response, Error> {
    let path = req.get_url().path().to_string();

    match (req.get_method().as_str(), path.as_str()) {
        ("GET", "/") => {
            let mut r = Response::from_body(
                "ok\ntry:\n  /parallel\n  /cached/anything\n  /cached/json\n  /cached/json?cache=0\n"
            );
            r.set_header("x-demo-service", "service-a");
            Ok(r)
        }

        ("GET", "/parallel") => parallel_example(),

        _ if req.get_method().as_str() == "GET" && path.starts_with("/cached/") => {
            delegate_to_service_b(&path, req.get_url().query().unwrap_or(""))
        }

        _ => {
            let mut r = Response::from_status(404).with_body("not found\n");
            r.set_header("x-demo-service", "service-a");
            Ok(r)
        }
    }
}

fn parallel_example() -> Result<Response, Error> {
    // Demonstrates parallel origin fetches using send_async().
    // This is NOT related to the Fastly Fanout product (pub/sub + realtime streaming).
    let urls = [
        format!("{}/anything", ORIGIN),
        format!("{}/json", ORIGIN),
        format!("{}/now", ORIGIN),
    ];

    let mut pending = Vec::new();
    for u in urls {
        let mut r = Request::get(u);
        r.set_pass(true);
        r.set_header("x-demo-origin", "http-me");
        pending.push(r.send_async("origin_api")?);
    }

    let mut results = Vec::new();
    for p in pending {
        match p.wait() {
            Ok(resp) => {
                let status = resp.get_status().as_u16();
                let body = resp.into_body_str_lossy();
                results.push(json!({"ok": true, "status": status, "body": body}));
            }
            Err(e) => {
                results.push(json!({"ok": false, "error": e.to_string()}));
            }
        }
    }

    let mut resp = Response::from_body(
        serde_json::to_string_pretty(&json!({ "results": results }))?
    );
    resp.set_header(CONTENT_TYPE, "application/json; charset=utf-8");
    resp.set_header("x-demo-service", "service-a");
    resp.set_header("x-demo-route", "parallel");
    resp.set_header("x-demo-cache", "pass");
    Ok(resp)
}

fn delegate_to_service_b(path: &str, query: &str) -> Result<Response, Error> {
    let suffix = path.trim_start_matches("/cached");
    let mut new_path = format!("/fetch{}", suffix);

    if !query.is_empty() {
        new_path.push('?');
        new_path.push_str(query);
    }

    let mut r = Request::get(format!("https://{}{}", SERVICE_B_HOST, new_path));
    r.set_pass(true);
    r.set_header("x-demo-delegated-by", "service-a");

    let mut resp = r.send("service_b")?;

    // Stamp the outer service name, but preserve Service B's cache/debug headers.
    resp.set_header("x-demo-service", "service-a");
    resp.set_header("x-demo-route", "delegate");
    resp.set_header("x-demo-cache", "pass");
    Ok(resp)
}
