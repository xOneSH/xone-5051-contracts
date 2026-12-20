#!/usr/bin/env python3
"""Article 2 verifier: legacy 0x0088 and post-quantum 0x009b validator flows on an xOneRS private network.

Read-only; Python standard library plus the cast command-line tool (for calldata encoding).

  python3 verifiers/verify_privnet_article2_validators.py live   [RPC_URL]   # default RPC http://127.0.0.1:32403
  python3 verifiers/verify_privnet_article2_validators.py replay [RPC_URL]   # re-send the recorded PQ calls with eth_call
  python3 verifiers/verify_privnet_article2_validators.py all    [RPC_URL]

live   checks chain id, the 0x0088 / 0x009b predeploys, the 0x0088 stake minimums and withdraw
       delays, the 0x009b slot-0 config, and every recorded receipt that belongs to the network
       behind the RPC (matched by genesis hash).
replay needs an archive node of the PQ rehearsal network. For each recorded 0x009b call it runs
       eth_call at the block before inclusion and expects success for status 0x1 calls; it then
       runs the same call with the last signature byte flipped and expects a revert.
"""
import json
import os
import subprocess
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
MANIFEST = os.path.join(HERE, "..", "deployments", "privnet-article2-validators.json")
CAST = os.environ.get("CAST", os.path.expanduser("~/.foundry/bin/cast"))
V88 = "0x0000000000000000000000000000000000000088"
R9B = "0x000000000000000000000000000000000000009b"
MODE = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith("http") else "all"
RPC = next((a for a in sys.argv[1:] if a.startswith("http")), os.environ.get("XONE_PRIVNET_RPC", "http://127.0.0.1:32403"))
results = []


def check(name, ok, detail=""):
    results.append(bool(ok))
    print(("PASS " if ok else "FAIL ") + name + (f" :: {detail}" if detail else ""))


def rpc(method, params):
    req = urllib.request.Request(RPC, data=json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode(),
                                 headers={"content-type": "application/json"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read())


def call(to, sig):
    data = subprocess.run([CAST, "calldata", sig], capture_output=True, text=True, check=True).stdout.strip()
    return rpc("eth_call", [{"to": to, "data": data}, "latest"]).get("result")


def live(m):
    genesis = rpc("eth_getBlockByNumber", ["0x0", False])["result"]["hash"]
    which = {v["genesisHash"]: k for k, v in m["networks"].items()}.get(genesis)
    print(f"network: {which or 'unknown'} genesis {genesis}")
    check("chain id 5151", int(rpc("eth_chainId", [])["result"], 16) == 5151)
    for addr, key in [(V88, "0x0088"), (R9B, "0x009b")]:
        n = (len(rpc("eth_getCode", [addr, "latest"])["result"]) - 2) // 2
        check(f"{key} code size", n == m["predeploys"][key]["codeBytes"], f"{n} bytes")
    check("0x0088 minCandidateCap 10,000,000 XDC", int(call(V88, "minCandidateCap()"), 16) == 10_000_000 * 10**18)
    check("0x0088 minVoterCap 25,000 XDC", int(call(V88, "minVoterCap()"), 16) == 25_000 * 10**18)
    check("0x0088 candidateWithdrawDelay 1,296,000 blocks", int(call(V88, "candidateWithdrawDelay()"), 16) == 1_296_000)
    check("0x0088 voterWithdrawDelay 432,000 blocks", int(call(V88, "voterWithdrawDelay()"), 16) == 432_000)
    w = int(rpc("eth_getStorageAt", [R9B, "0x0", "latest"])["result"], 16)
    mask = (1 << 64) - 1
    check("0x009b slot 0 epochLen 900 / gapLen 450", (w & mask) == 900 and ((w >> 64) & mask) == 450, f"freezeBlock {(w >> 128) & mask}")
    for tx in m["transactions"]:
        if tx.get("network") != which:
            print(f"RECORDED {tx['step']} ({tx.get('network')}): {tx['txHash']} block {tx['block']} status {tx['status']}")
            continue
        rc = rpc("eth_getTransactionReceipt", [tx["txHash"]]).get("result")
        if not rc:
            check(f"receipt {tx['step']}", False, "not found")
            continue
        t = rpc("eth_getTransactionByHash", [tx["txHash"]]).get("result") or {}
        ok = rc["status"] == tx["status"] and int(rc["blockNumber"], 16) == tx["block"] and int(rc["gasUsed"], 16) == tx["gasUsed"]
        if tx.get("txType"):
            ok = ok and t.get("type") == tx["txType"]
        check(f"receipt {tx['step']}", ok, f"block {int(rc['blockNumber'], 16)} gas {int(rc['gasUsed'], 16)} status {rc['status']} type {t.get('type')}")


def replay(m):
    genesis = rpc("eth_getBlockByNumber", ["0x0", False])["result"]["hash"]
    if genesis != m["networks"]["pq-rehearsal"]["genesisHash"]:
        print("replay skipped: RPC is not the PQ rehearsal network")
        return
    for c in m["pqReplayCalls"]:
        at = hex(c["block"] - 1)
        base = {"from": c["from"], "to": R9B, "data": c["input"]}
        r1 = rpc("eth_call", [base, at])
        if c["status"] == "0x1":
            check(f"replay {c['step']} succeeds at block {c['block'] - 1}", "result" in r1, r1.get("error", {}).get("message", ""))
            bad = dict(base)
            # The last calldata bytes can be ABI padding, so flip a byte 40 bytes before the end,
            # inside the trailing signature, instead of the final byte.
            i = len(c["input"]) - 2 * 40
            flipped = "00" if c["input"][i:i + 2] != "00" else "01"
            bad["data"] = c["input"][:i] + flipped + c["input"][i + 2:]
            r2 = rpc("eth_call", [bad, at])
            check(f"replay {c['step']} with tampered signature byte reverts", "error" in r2, r2.get("error", {}).get("message", ""))
        else:
            check(f"replay {c['step']} reverts at block {c['block'] - 1}", "error" in r1, r1.get("error", {}).get("message", ""))


def main():
    m = json.load(open(MANIFEST))
    if MODE in ("live", "all"):
        live(m)
    if MODE in ("replay", "all"):
        replay(m)
    fails = results.count(False)
    print(f"\n{len(results) - fails}/{len(results)} PASS ({fails} FAIL)")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
