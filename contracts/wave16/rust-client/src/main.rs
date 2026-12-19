// Zero-dependency Rust JSON-RPC client for the xOne 5051 devnet.
// HTTPS transport: system `curl` invoked through std::process::Command.
use std::process::Command;

const RPC: &str = "https://rpc.xone.sh/5051";
const UA: &str = "xOne-5051-RustClient/1.0";

fn rpc(method: &str, params: &str) -> String {
    let body = format!("{{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"{}\",\"params\":{}}}", method, params);
    let out = Command::new("curl")
        .args(["-sS", "--max-time", "30", RPC, "-H", "Content-Type: application/json", "-H", &format!("User-Agent: {}", UA), "-d", &body])
        .output()
        .expect("failed to spawn curl");
    if !out.status.success() {
        panic!("curl failed for {}: {}", method, String::from_utf8_lossy(&out.stderr));
    }
    String::from_utf8_lossy(&out.stdout).trim().to_string()
}

fn result_str(resp: &str) -> Option<String> {
    // Minimal extraction of a top-level string "result":"..." (sufficient for hex quantities / code).
    let key = "\"result\":";
    let mut i = resp.find(key)? + key.len();
    while resp.as_bytes().get(i) == Some(&b' ') { i += 1; }
    if resp.as_bytes().get(i) != Some(&b'"') { return None; }
    i += 1;
    let j = resp[i..].find('"')? + i;
    Some(resp[i..j].to_string())
}

fn hex_u128(h: &str) -> u128 {
    u128::from_str_radix(h.trim_start_matches("0x"), 16).unwrap_or(0)
}

fn eth_call(to: &str, data: &str) -> String {
    rpc("eth_call", &format!("[{{\"to\":\"{}\",\"data\":\"{}\"}},\"latest\"]", to, data))
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    // Contract addresses (Wave 16 / Wave 14 live deployments on 5051) can be overridden by args.
    let hybrid = args.get(1).cloned().unwrap_or_default();
    let settler = args.get(2).cloned().unwrap_or_default();
    let vouch_probe = args.get(3).cloned().unwrap_or_default();
    let erc8547 = args.get(4).cloned().unwrap_or_default();
    let migrated = args.get(5).cloned().unwrap_or_default();
    let order1 = args.get(6).cloned().unwrap_or_default();
    let order2 = args.get(7).cloned().unwrap_or_default();

    let mut failures = 0;
    let chain = rpc("eth_chainId", "[]");
    println!("eth_chainId              -> {}", chain);
    if result_str(&chain).as_deref() != Some("0x13bb") { eprintln!("chain mismatch {:?}", result_str(&chain)); failures += 1; }

    let bn = rpc("eth_blockNumber", "[]");
    println!("eth_blockNumber          -> {} (block {})", bn, result_str(&bn).map(|s| hex_u128(&s)).unwrap_or(0));

    let stage = rpc("eth_getPqMigrationStage", "[]");
    println!("eth_getPqMigrationStage  -> {}", stage);
    if !stage.contains("\"stage\":\"stage4PurePq\"") { eprintln!("stage mismatch"); failures += 1; }

    let pcs = rpc("eth_getPqPrecompiles", "[]");
    println!("eth_getPqPrecompiles     -> {}", pcs);
    if !(pcs.contains("0113") && pcs.contains("0115")) { eprintln!("pcs mismatch"); failures += 1; }

    if !hybrid.is_empty() {
        let n = eth_call(&hybrid, "0xaffed0e0");
        let d = eth_call(&hybrid, &selector_dropped());
        let c = eth_call(&hybrid, &selector_signer());
        let b = rpc("eth_getBalance", &format!("[\"{}\",\"latest\"]", hybrid));
        println!("hybrid.nonce()           -> {} ({})", n, result_str(&n).map(|s| hex_u128(&s)).unwrap_or(0));
        println!("hybrid.classicalDropped()-> {} ({})", d, result_str(&d).map(|s| hex_u128(&s)).unwrap_or(0) == 1);
        println!("hybrid.classicalSigner()-> {}", c);
        println!("hybrid balance wei       -> {}", result_str(&b).map(|s| hex_u128(&s)).unwrap_or(0));
    }
    if !settler.is_empty() {
        let oc = eth_call(&settler, &selector_ordercount());
        println!("settler.orderCount()     -> {}", result_str(&oc).map(|s| hex_u128(&s)).unwrap_or(0));
        for (lbl, oid) in [("order1", &order1), ("order2", &order2)] {
            if oid.is_empty() { continue; }
            let g = eth_call(&settler, &format!("{}{}", selector_getorder(), oid.trim_start_matches("0x")));
            let r = result_str(&g).unwrap_or_default();
            let words: Vec<&str> = r.trim_start_matches("0x").as_bytes().chunks(64).map(|c| std::str::from_utf8(c).unwrap()).collect();
            if words.len() == 5 {
                println!("settler.getOrder({})    -> opener=0x{} recipient=0x{} amountWei={} deadline={} status={}",
                    lbl, &words[0][24..], &words[1][24..], hex_u128(words[2]), hex_u128(words[3]), hex_u128(words[4]));
            } else {
                println!("settler.getOrder({})    -> {}", lbl, g);
            }
        }
        let b = rpc("eth_getBalance", &format!("[\"{}\",\"latest\"]", settler));
        println!("settler balance wei      -> {}", result_str(&b).map(|s| hex_u128(&s)).unwrap_or(0));
    }
    if !vouch_probe.is_empty() {
        let v = eth_call(&vouch_probe, "0x");
        println!("VouchProbe eth_call(0xa5)-> {}", v);
    }
    if !erc8547.is_empty() {
        let r = eth_call(&erc8547, "0xb49286dd0000000000000000000000000000000000000000000000000000000001352963");
        println!("erc8547.dailyRoot(20261219) -> {}", r);
    }
    if !migrated.is_empty() {
        let c = rpc("eth_getCode", &format!("[\"{}\",\"latest\"]", migrated));
        println!("migrated eth_getCode     -> {}", c);
    }
    println!("RUST_CLIENT_RESULT: {}", if failures == 0 { "OK" } else { "MISMATCH" });
    std::process::exit(if failures == 0 { 0 } else { 1 });
}

// Selectors computed offline with keccak256 (first 4 bytes):
fn selector_dropped() -> String { "0xe767fb83".to_string() }
fn selector_signer() -> String { "0x1528ae6d".to_string() }
fn selector_ordercount() -> String { "0x2453ffa8".to_string() }
fn selector_getorder() -> String { "0x5778472a".to_string() }
