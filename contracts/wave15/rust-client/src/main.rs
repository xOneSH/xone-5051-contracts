//! Wave 15 live Rust client for https://rpc.xone.sh/5051 (chain ID 5051 / 0x13bb).
//! Pure-Rust HTTPS (rustls), JSON (serde_json), secp256k1 signing (k256), keccak256 (sha3).
//!
//! Inputs are read from this repository: ../../../deployments/wave15.json (recorded addresses and
//! pairing input) and mldsa_vectors.json (public ML-DSA-65 test vector) next to Cargo.toml.
//! The RPC host and path can be overridden with XONE_5051_RPC (default https://rpc.xone.sh/5051).
//! The signing key is read only from the XONE_5051_PRIVATE_KEY environment variable. Without it the
//! client runs read-only: it checks the recorded write transaction and its ProofVerified log instead
//! of sending a new transaction, and still calls 0x0113 directly.
use std::io::{Read, Write};
use std::net::TcpStream;
use std::sync::Arc;
use std::time::Duration;
use std::{fs, thread};

use k256::ecdsa::{signature::hazmat::PrehashSigner, RecoveryId, Signature, SigningKey};
use sha3::{Digest, Keccak256};

const DEFAULT_RPC: &str = "https://rpc.xone.sh/5051";
const UA: &str = "xone-5051-rust-client/1.0";

fn rpc_endpoint() -> (String, String) {
    let url = std::env::var("XONE_5051_RPC").unwrap_or_else(|_| DEFAULT_RPC.to_string());
    let rest = url.trim().trim_start_matches("https://").trim_end_matches('/');
    match rest.split_once('/') {
        Some((h, p)) => (h.to_string(), format!("/{}", p)),
        None => (rest.to_string(), "/".to_string()),
    }
}

fn data_dir() -> std::path::PathBuf {
    std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR"))
}

fn keccak(data: &[u8]) -> [u8; 32] {
    let mut h = Keccak256::new();
    h.update(data);
    h.finalize().into()
}
fn hex(b: &[u8]) -> String { b.iter().map(|x| format!("{:02x}", x)).collect() }
fn unhex(s: &str) -> Vec<u8> {
    let s = s.strip_prefix("0x").unwrap_or(s);
    (0..s.len()).step_by(2).map(|i| u8::from_str_radix(&s[i..i + 2], 16).unwrap()).collect()
}

// ---------------- HTTPS JSON-RPC ----------------
fn https_post(body: &str) -> Result<String, String> {
    let mut roots = rustls::RootCertStore::empty();
    roots.extend(webpki_roots::TLS_SERVER_ROOTS.iter().cloned());
    let config = rustls::ClientConfig::builder().with_root_certificates(roots).with_no_client_auth();
    let (host, path) = rpc_endpoint();
    let server_name = host.clone().try_into().map_err(|e| format!("{:?}", e))?;
    let mut conn = rustls::ClientConnection::new(Arc::new(config), server_name).map_err(|e| e.to_string())?;
    let mut sock = TcpStream::connect((host.as_str(), 443)).map_err(|e| e.to_string())?;
    sock.set_read_timeout(Some(Duration::from_secs(60))).ok();
    let mut tls = rustls::Stream::new(&mut conn, &mut sock);
    let req = format!(
        "POST {} HTTP/1.1\r\nHost: {}\r\nUser-Agent: {}\r\nContent-Type: application/json\r\nAccept: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
        path, host, UA, body.len(), body
    );
    tls.write_all(req.as_bytes()).map_err(|e| e.to_string())?;
    let mut raw = Vec::new();
    let mut buf = [0u8; 16384];
    loop {
        match tls.read(&mut buf) {
            Ok(0) => break,
            Ok(n) => raw.extend_from_slice(&buf[..n]),
            Err(e) if e.kind() == std::io::ErrorKind::UnexpectedEof => break,
            Err(e) => { if raw.is_empty() { return Err(e.to_string()); } else { break; } }
        }
    }
    let text = String::from_utf8_lossy(&raw).to_string();
    let split = text.find("\r\n\r\n").ok_or("bad http response")?;
    let (head, rest) = text.split_at(split);
    let rest = &rest[4..];
    if head.to_lowercase().contains("transfer-encoding: chunked") {
        let bytes = rest.as_bytes();
        let mut out = Vec::new();
        let mut i = 0;
        while i < bytes.len() {
            let j = match bytes[i..].windows(2).position(|w| w == b"\r\n") { Some(p) => i + p, None => break };
            let size = usize::from_str_radix(String::from_utf8_lossy(&bytes[i..j]).trim().split(';').next().unwrap(), 16).unwrap_or(0);
            if size == 0 { break; }
            out.extend_from_slice(&bytes[j + 2..j + 2 + size]);
            i = j + 2 + size + 2;
        }
        Ok(String::from_utf8_lossy(&out).to_string())
    } else {
        Ok(rest.to_string())
    }
}

fn rpc(method: &str, params: serde_json::Value) -> serde_json::Value {
    let body = serde_json::json!({"jsonrpc":"2.0","id":1,"method":method,"params":params}).to_string();
    let resp = https_post(&body).unwrap_or_else(|e| panic!("https error: {}", e));
    serde_json::from_str(&resp).unwrap_or_else(|e| panic!("bad json for {}: {} ({})", method, e, resp))
}
fn rpc_result(method: &str, params: serde_json::Value) -> serde_json::Value {
    let v = rpc(method, params);
    if !v["error"].is_null() { panic!("{} error: {}", method, v["error"]); }
    v["result"].clone()
}
fn hex_u64(v: &serde_json::Value) -> u64 { u64::from_str_radix(v.as_str().unwrap().trim_start_matches("0x"), 16).unwrap() }
fn hex_u128(s: &str) -> u128 { u128::from_str_radix(s.trim_start_matches("0x"), 16).unwrap() }

// ---------------- RLP ----------------
fn rlp_len(len: usize, offset: u8) -> Vec<u8> {
    if len < 56 { vec![offset + len as u8] } else {
        let b = len.to_be_bytes();
        let b = &b[b.iter().position(|&x| x != 0).unwrap()..];
        let mut o = vec![offset + 55 + b.len() as u8];
        o.extend_from_slice(b);
        o
    }
}
fn rlp_bytes(b: &[u8]) -> Vec<u8> {
    if b.len() == 1 && b[0] < 0x80 { return b.to_vec(); }
    let mut o = rlp_len(b.len(), 0x80);
    o.extend_from_slice(b);
    o
}
fn rlp_uint(v: u128) -> Vec<u8> {
    if v == 0 { return rlp_bytes(&[]); }
    let b = v.to_be_bytes();
    rlp_bytes(&b[b.iter().position(|&x| x != 0).unwrap()..])
}
fn rlp_list(items: &[Vec<u8>]) -> Vec<u8> {
    let payload: Vec<u8> = items.iter().flatten().cloned().collect();
    let mut o = rlp_len(payload.len(), 0xc0);
    o.extend_from_slice(&payload);
    o
}

fn selector(sig: &str) -> Vec<u8> { keccak(sig.as_bytes())[..4].to_vec() }

fn main() {
    let mut out = serde_json::Map::new();
    let manifest: serde_json::Value = serde_json::from_str(&fs::read_to_string(data_dir().join("../../../deployments/wave15.json")).unwrap()).unwrap();
    let res: serde_json::Value = manifest["runRecord"].clone();
    let recorded_write = manifest["rustClientRun"]["rust_write_tx"].clone();
    let zk = res["contracts"]["ZKPrecompileSuite"]["address"].as_str().unwrap().to_lowercase();
    let st = res["contracts"]["PQIntentSettlement7683"]["address"].as_str().unwrap().to_lowercase();
    let pairing_ok = res["tracks"]["track3_zk_precompile_suite"]["ecPairing_0x08"]["valid_input"].as_str().unwrap().to_string();

    // 1. Node identity
    let cv = rpc_result("web3_clientVersion", serde_json::json!([]));
    let cid = rpc_result("eth_chainId", serde_json::json!([]));
    let bn = rpc_result("eth_blockNumber", serde_json::json!([]));
    println!("web3_clientVersion = {}", cv.as_str().unwrap());
    println!("eth_chainId        = {} ({})", cid.as_str().unwrap(), hex_u64(&cid));
    println!("eth_blockNumber    = {} ({})", bn.as_str().unwrap(), hex_u64(&bn));
    assert_eq!(cid.as_str().unwrap(), "0x13bb");
    out.insert("web3_clientVersion".into(), cv);
    out.insert("eth_chainId".into(), cid);
    out.insert("start_block".into(), bn);

    // 2. Contract state
    let call = |to: &str, data: &[u8]| -> String {
        rpc_result("eth_call", serde_json::json!([{"to": to, "data": format!("0x{}", hex(data))}, "latest"])).as_str().unwrap().to_string()
    };
    let vc_before = hex_u64(&serde_json::json!(call(&zk, &selector("verifiedCount()"))));
    let oc = hex_u64(&serde_json::json!(call(&st, &selector("orderCount()"))));
    println!("ZKPrecompileSuite.verifiedCount()      = {}", vc_before);
    println!("PQIntentSettlement7683.orderCount()    = {}", oc);
    out.insert("verifiedCount_before".into(), serde_json::json!(vc_before));
    out.insert("orderCount".into(), serde_json::json!(oc));

    // 3. Live signed write: verifyAndRecordProof(valid BN254 pairing)
    let key_hex = std::env::var("XONE_5051_PRIVATE_KEY").unwrap_or_default();
    let key_hex = key_hex.trim().trim_start_matches("0x").to_string();
    let read_only = key_hex.is_empty();
    let sk_bytes = if read_only { vec![1u8; 32] } else { unhex(&key_hex) };
    let sk = SigningKey::from_slice(&sk_bytes).unwrap();
    let sender = {
        let pk = sk.verifying_key().to_encoded_point(false);
        let h = keccak(&pk.as_bytes()[1..]);
        format!("0x{}", hex(&h[12..]))
    };
    if read_only {
        println!("sender             = {} (recorded)", recorded_write["event"]["submitter"].as_str().unwrap_or(""));
    } else {
        println!("sender             = {}", sender);
    }
    let mut data = selector("verifyAndRecordProof(bytes)");
    let payload = unhex(&pairing_ok);
    data.extend_from_slice(&{
        let mut w = vec![0u8; 32]; w[31] = 32; w
    });
    let mut lenw = [0u8; 32];
    lenw[24..].copy_from_slice(&(payload.len() as u64).to_be_bytes());
    data.extend_from_slice(&lenw);
    data.extend_from_slice(&payload);
    while data.len() % 32 != 0 { data.push(0); }

    let (txh, nonce, blk_no);
    if read_only {
        println!("mode               = read-only (XONE_5051_PRIVATE_KEY not set); checking the recorded Rust write transaction");
        txh = recorded_write["tx"].as_str().unwrap().to_string();
        nonce = recorded_write["nonce"].as_u64().unwrap_or(0);
        println!("rust write tx      = {}", txh);
        let receipt = rpc_result("eth_getTransactionReceipt", serde_json::json!([txh]));
        assert!(!receipt.is_null(), "recorded receipt missing");
        let status = hex_u64(&receipt["status"]);
        blk_no = hex_u64(&receipt["blockNumber"]);
        let gas_used = hex_u64(&receipt["gasUsed"]);
        println!("receipt            = status 0x{} block {} gasUsed {}", status, blk_no, gas_used);
        assert_eq!(status, 1);
        let vc_after = hex_u64(&serde_json::json!(call(&zk, &selector("verifiedCount()"))));
        println!("verifiedCount now  = {} (before recorded run {})", vc_after, vc_before);
        assert!(vc_after >= 2);
        let topic0 = format!("0x{}", hex(&keccak(b"ProofVerified(address,bytes32,uint256)")));
        let logs = rpc_result("eth_getLogs", serde_json::json!([{
            "fromBlock": format!("0x{:x}", blk_no), "toBlock": format!("0x{:x}", blk_no),
            "address": zk, "topics": [topic0]
        }]));
        let logs = logs.as_array().unwrap();
        let lg = logs.iter().find(|l| l["transactionHash"].as_str().unwrap().eq_ignore_ascii_case(&txh)).expect("ProofVerified log");
        let submitter = format!("0x{}", &lg["topics"][1].as_str().unwrap()[26..]);
        let proof_digest = lg["topics"][2].as_str().unwrap().to_string();
        let ev_count = hex_u128(lg["data"].as_str().unwrap());
        let expected_digest = format!("0x{}", hex(&keccak(&payload)));
        println!("ProofVerified log  = submitter {} proofDigest {} verifiedCount {}", submitter, proof_digest, ev_count);
        assert_eq!(proof_digest.to_lowercase(), expected_digest);
        out.insert("rust_write_tx".into(), serde_json::json!({
                "tx": txh, "block": blk_no, "status": status, "gasUsed": gas_used, "nonce": nonce, "mode": "read-only check of recorded transaction",
                "event": {"name": "ProofVerified(address,bytes32,uint256)", "topic0": topic0, "submitter": submitter, "proofDigest": proof_digest, "verifiedCount": ev_count},
                "expectedProofDigest": expected_digest
            }));
    } else {
        let nonce = hex_u64(&rpc_result("eth_getTransactionCount", serde_json::json!([sender, "pending"])));
        let blk = rpc_result("eth_getBlockByNumber", serde_json::json!(["latest", false]));
        let base_fee = hex_u128(blk["baseFeePerGas"].as_str().unwrap());
        let prio: u128 = 1_000_000_000;
        let max_fee: u128 = std::cmp::max(base_fee + prio + 50_000_000_000, 700_000_000_000);
        let gas_limit: u128 = 600_000;
        let chain_id: u128 = 5051;
        let to = unhex(&zk);
        let fields_unsigned = vec![
            rlp_uint(chain_id), rlp_uint(nonce as u128), rlp_uint(prio), rlp_uint(max_fee), rlp_uint(gas_limit),
            rlp_bytes(&to), rlp_uint(0), rlp_bytes(&data), rlp_list(&[]),
        ];
        let mut sighash_input = vec![0x02u8];
        sighash_input.extend_from_slice(&rlp_list(&fields_unsigned));
        let digest = keccak(&sighash_input);
        let (sig, recid): (Signature, RecoveryId) = sk.sign_prehash_recoverable(&digest).unwrap();
        let sig_bytes = sig.to_bytes();
        let r = &sig_bytes[..32];
        let s = &sig_bytes[32..];
        let trim = |b: &[u8]| -> Vec<u8> { let i = b.iter().position(|&x| x != 0).unwrap_or(b.len()); rlp_bytes(&b[i..]) };
        let mut fields_signed = fields_unsigned.clone();
        fields_signed.push(rlp_uint(recid.to_byte() as u128));
        fields_signed.push(trim(r));
        fields_signed.push(trim(s));
        let mut rawtx = vec![0x02u8];
        rawtx.extend_from_slice(&rlp_list(&fields_signed));
        let txh = rpc_result("eth_sendRawTransaction", serde_json::json!([format!("0x{}", hex(&rawtx))]));
        let txh = txh.as_str().unwrap().to_string();
        println!("rust write tx      = {}", txh);
        let mut receipt = serde_json::Value::Null;
        for _ in 0..120 {
            receipt = rpc_result("eth_getTransactionReceipt", serde_json::json!([txh]));
            if !receipt.is_null() { break; }
            thread::sleep(Duration::from_secs(1));
        }
        assert!(!receipt.is_null(), "receipt timeout");
        let status = hex_u64(&receipt["status"]);
        let blk_no = hex_u64(&receipt["blockNumber"]);
        let gas_used = hex_u64(&receipt["gasUsed"]);
        println!("receipt            = status 0x{} block {} gasUsed {}", status, blk_no, gas_used);
        assert_eq!(status, 1);
        let vc_after = hex_u64(&serde_json::json!(call(&zk, &selector("verifiedCount()"))));
        println!("verifiedCount after= {} (before {})", vc_after, vc_before);
        assert_eq!(vc_after, vc_before + 1);

        // decode ProofVerified via eth_getLogs
        let topic0 = format!("0x{}", hex(&keccak(b"ProofVerified(address,bytes32,uint256)")));
        let logs = rpc_result("eth_getLogs", serde_json::json!([{
            "fromBlock": format!("0x{:x}", blk_no), "toBlock": format!("0x{:x}", blk_no),
            "address": zk, "topics": [topic0]
        }]));
        let logs = logs.as_array().unwrap();
        let lg = logs.iter().find(|l| l["transactionHash"].as_str().unwrap().eq_ignore_ascii_case(&txh)).expect("ProofVerified log");
        let submitter = format!("0x{}", &lg["topics"][1].as_str().unwrap()[26..]);
        let proof_digest = lg["topics"][2].as_str().unwrap().to_string();
        let ev_count = hex_u128(lg["data"].as_str().unwrap());
        let expected_digest = format!("0x{}", hex(&keccak(&payload)));
        println!("ProofVerified log  = submitter {} proofDigest {} verifiedCount {}", submitter, proof_digest, ev_count);
        assert_eq!(proof_digest.to_lowercase(), expected_digest);
        assert_eq!(ev_count as u64, vc_after);
        out.insert("rust_write_tx".into(), serde_json::json!({
            "tx": txh, "block": blk_no, "status": status, "gasUsed": gas_used, "nonce": nonce,
            "verifiedCount_after": vc_after,
            "event": {"name": "ProofVerified(address,bytes32,uint256)", "topic0": topic0, "submitter": submitter, "proofDigest": proof_digest, "verifiedCount": ev_count},
            "expectedProofDigest": expected_digest
        }));
    }

    // 4. Direct 0x0113 ML-DSA-65 calls
    let vectors: serde_json::Value = serde_json::from_str(&fs::read_to_string(data_dir().join("mldsa_vectors.json")).unwrap()).unwrap();
    let pre = "0x0000000000000000000000000000000000000113";
    let valid = call(pre, &unhex(vectors["valid"].as_str().unwrap()));
    let tampered = call(pre, &unhex(vectors["tampered"].as_str().unwrap()));
    println!("0x0113 valid       = {}", valid);
    println!("0x0113 tampered    = {}", tampered);
    assert!(valid.ends_with('1') && tampered.ends_with('0'));
    out.insert("precompile_0x0113".into(), serde_json::json!({"valid": valid, "tampered": tampered}));
    out.insert("verified_date".into(), serde_json::json!("2026-12-19"));
    if let Ok(path) = std::env::var("XONE_5051_RUST_OUT") {
        fs::write(path, serde_json::to_string_pretty(&serde_json::Value::Object(out)).unwrap()).unwrap();
    }
    println!("RUST CLIENT OK");
}
