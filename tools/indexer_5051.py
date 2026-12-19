#!/usr/bin/env python3
"""Wave 9 live event indexer, receipt reconciler, and eth_getLogs range probe on https://rpc.xone.sh/5051 (stdlib only)."""
import json
import sys
import time
import urllib.request

RPC = "https://rpc.xone.sh/5051"
HDR = {"Content-Type": "application/json", "User-Agent": "xone-wave9-indexer/1.0"}
from pathlib import Path

# Paths resolve relative to this repository, never to a machine-specific location.
REPO_ROOT = Path(__file__).resolve().parent.parent
RESULTS_PATH = REPO_ROOT / "deployments" / "wave09.json"
OUTPUT_DIR = REPO_ROOT / "tools" / "output"  # git-ignored; created on first run
CHECKPOINT_PATH = OUTPUT_DIR / "indexer_checkpoint.json"
REPORT_PATH = OUTPUT_DIR / "indexer_report.json"

if len(sys.argv) > 1:
    RPC = sys.argv[1]


def rpc_raw(method, params=None, timeout=45):
    payload = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=payload, headers=HDR)
    t0 = time.time()
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            body = r.read()
        dt_ms = round((time.time() - t0) * 1000, 1)
        return json.loads(body.decode()), dt_ms, len(body)
    except Exception as e:
        dt_ms = round((time.time() - t0) * 1000, 1)
        return {"error": {"code": -1, "message": str(e)}}, dt_ms, 0


def rpc(method, params=None):
    j, _, _ = rpc_raw(method, params)
    if "error" in j:
        raise RuntimeError(f"RPC {method} error: {j['error']}")
    return j["result"]


def main():
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    res = json.load(open(RESULTS_PATH))
    contracts = res["contracts"]
    addrs = sorted({v["address"].lower() for v in contracts.values()})
    from_blk = min(v["block"] for v in contracts.values())
    to_blk = res["end_block"]

    # 1. Chunked catch-up sync with JSON checkpointing
    chunk_size = 50
    next_from = from_blk
    indexed_logs = []
    chunks = []
    while next_from <= to_blk:
        end = min(next_from + chunk_size - 1, to_blk)
        j, dt_ms, nbytes = rpc_raw("eth_getLogs", [{
            "fromBlock": hex(next_from),
            "toBlock": hex(end),
            "address": addrs,
        }])
        if "error" in j:
            raise RuntimeError(f"Chunk {next_from}-{end} failed: {j['error']}")
        logs = j["result"]
        indexed_logs.extend(logs)
        chunks.append({"from": next_from, "to": end, "logs": len(logs), "ms": dt_ms, "bytes": nbytes})
        checkpoint = {
            "rpc": RPC,
            "chain_id": 5051,
            "last_synced_block": end,
            "total_logs_indexed": len(indexed_logs),
            "updated_at_epoch": int(time.time()),
        }
        with open(CHECKPOINT_PATH, "w") as f:
            json.dump(checkpoint, f, indent=2)
        next_from = end + 1

    # 2. Reconcile 100% of Wave 9 logs against every Wave 9 transaction receipt
    all_txs = []
    for v in contracts.values():
        all_txs.append(v["tx"])
    for track in res["tracks"].values():
        for k, v in track.items():
            if isinstance(v, dict) and "tx" in v:
                all_txs.append(v["tx"])

    receipt_log_keys = set()
    receipt_logs_total = 0
    for txh in all_txs:
        rc = rpc("eth_getTransactionReceipt", [txh])
        for lg in rc.get("logs", []):
            if lg["address"].lower() in addrs:
                key = (lg["transactionHash"].lower(), int(lg["logIndex"], 16), lg["address"].lower(), lg["topics"][0] if lg["topics"] else "")
                receipt_log_keys.add(key)
                receipt_logs_total += 1

    indexed_log_keys = {
        (lg["transactionHash"].lower(), int(lg["logIndex"], 16), lg["address"].lower(), lg["topics"][0] if lg["topics"] else "")
        for lg in indexed_logs
    }

    missing_in_index = sorted(receipt_log_keys - indexed_log_keys)
    extra_in_index = sorted(indexed_log_keys - receipt_log_keys)
    reconciled = (len(missing_in_index) == 0 and len(extra_in_index) == 0 and len(indexed_log_keys) == receipt_logs_total)

    # Count per contract
    per_contract = {}
    addr_to_name = {v["address"].lower(): alias for alias, v in contracts.items()}
    for lg in indexed_logs:
        nm = addr_to_name.get(lg["address"].lower(), lg["address"])
        per_contract[nm] = per_contract.get(nm, 0) + 1

    # 3. Wide block-range eth_getLogs probes on https://rpc.xone.sh/5051
    latest = int(rpc("eth_blockNumber"), 16)
    probes = []
    for span in [1000, 5000, 10000, 20000]:
        fb = max(0, latest - span + 1)
        # 3a. Address-filtered (Wave 9 contracts)
        jf, ms_f, bytes_f = rpc_raw("eth_getLogs", [{"fromBlock": hex(fb), "toBlock": hex(latest), "address": addrs}])
        # 3b. Unfiltered (all contracts on chain)
        ju, ms_u, bytes_u = rpc_raw("eth_getLogs", [{"fromBlock": hex(fb), "toBlock": hex(latest)}])
        probes.append({
            "span_blocks": span,
            "fromBlock": fb,
            "toBlock": latest,
            "filtered": {
                "ok": "result" in jf,
                "logs": len(jf["result"]) if "result" in jf else None,
                "error": jf.get("error"),
                "ms": ms_f,
                "bytes": bytes_f,
            },
            "unfiltered": {
                "ok": "result" in ju,
                "logs": len(ju["result"]) if "result" in ju else None,
                "error": ju.get("error"),
                "ms": ms_u,
                "bytes": bytes_u,
            },
        })

    # Also probe 0 -> latest (full chain)
    j0f, ms_0f, bytes_0f = rpc_raw("eth_getLogs", [{"fromBlock": "0x0", "toBlock": hex(latest), "address": addrs}])
    j0u, ms_0u, bytes_0u = rpc_raw("eth_getLogs", [{"fromBlock": "0x0", "toBlock": hex(latest)}])
    probes.append({
        "span_blocks": latest + 1,
        "fromBlock": 0,
        "toBlock": latest,
        "filtered": {
            "ok": "result" in j0f,
            "logs": len(j0f["result"]) if "result" in j0f else None,
            "error": j0f.get("error"),
            "ms": ms_0f,
            "bytes": bytes_0f,
        },
        "unfiltered": {
            "ok": "result" in j0u,
            "logs": len(j0u["result"]) if "result" in j0u else None,
            "error": j0u.get("error"),
            "ms": ms_0u,
            "bytes": bytes_0u,
        },
    })

    report = {
        "verified_date": "2026-12-19",
        "rpc": RPC,
        "wave9_range": {"fromBlock": from_blk, "toBlock": to_blk, "chunk_size": chunk_size},
        "chunks": chunks,
        "txs_checked": len(all_txs),
        "receipt_logs_total": receipt_logs_total,
        "indexed_logs_total": len(indexed_logs),
        "reconciled_100pct": reconciled,
        "missing_in_index": len(missing_in_index),
        "extra_in_index": len(extra_in_index),
        "per_contract_log_counts": per_contract,
        "range_probes": probes,
    }
    with open(REPORT_PATH, "w") as f:
        json.dump(report, f, indent=2)

    print(f"Wave 9 Sync: blocks {from_blk}..{to_blk} ({len(chunks)} chunks) | txs={len(all_txs)} | receipt_logs={receipt_logs_total} | indexed_logs={len(indexed_logs)} | reconciled={reconciled}")
    print("Per-contract logs:", json.dumps(per_contract))
    print("\n--- eth_getLogs Wide Range Probes ---")
    for p in probes:
        f = p["filtered"]
        u = p["unfiltered"]
        print(f"span={p['span_blocks']:6d} ({p['fromBlock']}..{p['toBlock']}): "
              f"filtered={'OK(' + str(f['logs']) + ' logs, ' + str(f['ms']) + 'ms)' if f['ok'] else 'ERR(' + str(f['error']) + ')'} | "
              f"unfiltered={'OK(' + str(u['logs']) + ' logs, ' + str(u['ms']) + 'ms, ' + str(u['bytes']) + 'B)' if u['ok'] else 'ERR(' + str(u['error']) + ')'}")
    if not reconciled:
        sys.exit(1)


if __name__ == "__main__":
    main()
