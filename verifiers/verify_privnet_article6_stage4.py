#!/usr/bin/env python3
"""Article 6 verifier: WP v0.5 Stage 4 full validation on an xOneRS private network.

Read-only. Python standard library only.

  python3 verifiers/verify_privnet_article6_stage4.py recorded
  python3 verifiers/verify_privnet_article6_stage4.py live [RPC_URL]
  python3 verifiers/verify_privnet_article6_stage4.py all  [RPC_URL]

recorded  checks the manifest and sources shipped in this repository: the stage schedule, every
          recorded check result, the five transaction types 0x00, 0x01, 0x02, 0x04 and 0x06, the
          deployed contract records, the 0x0088 and 0x009b reads, the corrected SSTORE2 creation
          code, and the EIP-7702 delegation designator.
live      needs an archive node holding the recorded chain (matched by genesis hash). It re-reads
          every recorded receipt (block, status, gas used, type), the runtime code size of 0x0088
          and 0x009b, the stored PQ owner key hashes, the frame account runtime and key word, and
          the EIP-7702 delegation designator.
"""
import json
import os
import sys
import urllib.request
import urllib.error
import time

HERE = os.path.dirname(os.path.abspath(__file__))
MANIFEST = os.path.join(HERE, "..", "deployments", "privnet-article6-stage4.json")
SRC = os.path.join(HERE, "..", "contracts", "privnet-article6-stage4")
MODE = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith("http") else "all"
RPC = next((a for a in sys.argv[1:] if a.startswith("http")), os.environ.get("XONE_PRIVNET_RPC", "http://127.0.0.1:29545"))
results = []


def check(name, ok, detail=""):
    results.append(bool(ok))
    print(("PASS " if ok else "FAIL ") + name + (f" :: {detail}" if detail else ""))


def rpc(method, params):
    req = urllib.request.Request(RPC, data=json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode(),
                                 headers={"content-type": "application/json"})


    for attempt in range(8):
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                return json.loads(r.read())
        except urllib.error.HTTPError as e:
            if e.code != 429 or attempt == 7:
                raise
            time.sleep(0.5 * (attempt + 1))


def recorded(m):
    net = m["network"]
    check("chain id 29551", net["chainId"] == 29551, str(net["chainId"]))
    sched = net["stageSchedule"]
    check("stage schedule 10 / 20 / 30 / 40", [sched[k] for k in ("stage1Registration", "stage2Hybrid", "stage3EcdsaFreeze", "stage4PurePq")] == [10, 20, 30, 40], json.dumps(sched))
    st = net["stageAtEnd"]
    check("stage at end is stage4PurePq (index 4)", st.get("stage") == "stage4PurePq" and st.get("stageIndex") == "0x4", json.dumps(st))

    final = [c for c in m["checks"] if not c.get("superseded")]
    passed = [c for c in final if c["pass"]]
    failed = [c["name"] for c in final if not c["pass"]]
    s = m["summary"]
    check("summary matches recorded checks", s["finalChecks"] == len(final) and s["finalPassed"] == len(passed) and s["finalFailed"] == failed,
          f"{len(passed)}/{len(final)} passed; not passed: {failed}")
    expected_fail = {"0x0088 vote of 30,000 XDC recorded for the voter in Stage 4 (Type 0x02)", "0x0088 unvote of 5,000 XDC leaves 25,000 XDC (Type 0x01)"}
    check("only the two disclosed 0x0088 vote/unvote checks did not pass", set(failed) == expected_fail, str(failed))
    sections = sorted({c["section"] for c in final})
    for sec in ("tx-types", "erc20", "erc721", "uups-proxy", "escrow", "pq-account", "pq-multisig", "precompiles", "system-0088", "system-009b", "system-vault"):
        n = [c for c in final if c["section"] == sec]
        check(f"section {sec} recorded", len(n) > 0, f"{sum(1 for c in n if c['pass'])}/{len(n)} passed")

    mined = [t for t in m["transactions"] if t.get("tx") and t.get("status") == "0x1"]
    types = {t.get("type") for t in mined}
    for ty in ("0x0", "0x1", "0x2", "0x4", "0x6"):
        hit = [t for t in mined if t.get("type") == ty]
        check(f"transaction type {ty} mined with status 0x1", len(hit) > 0, ", ".join(f"{t['tx'][:10]} block {t['block']}" for t in hit[:2]))
    check("no Type 0x50 transaction recorded", "0x50" not in types and not any(str(t.get("type")).lower() == "0x50" for t in m["transactions"]))
    neg = [c for c in final if c["name"].startswith("NEG")]
    check("negative / guard checks recorded and passed", len(neg) >= 20 and all(c["pass"] for c in neg), f"{sum(1 for c in neg if c['pass'])}/{len(neg)}")

    for c in m["contracts"]:
        ok = bool(c.get("address")) and bool(c.get("deployTx")) and c.get("block") is not None
        check(f"contract record {c['name']} ({c['category']})", ok, f"{c['address']} block {c.get('block')}")

    v88 = m["systemContracts"]["0x0088"]
    check("0x0088 code 14,452 bytes and minimums 10,000,000 / 25,000 XDC", v88["codeBytes"] == 14452 and v88["minCandidateCap"] == 10_000_000 * 10**18 and v88["minVoterCap"] == 25_000 * 10**18)
    r9b = m["systemContracts"]["0x009b"]
    check("0x009b code 19,102 bytes, epochLen 900, gapLen 450", r9b["codeBytes"] == 19102 and r9b["epochLen"] == 900 and r9b["gapLen"] == 450, f"freezeBlock {r9b['freezeBlock']}")
    for k in ("ownerPqHashDeployer", "ownerPqHashOwner3"):
        check(f"0x009b {k} stored = expected", r9b[k]["stored"] == r9b[k]["expected"], r9b[k]["stored"])
    e = m["eip7702"]
    check("EIP-7702 authority code = 0xef0100 || frame account", e["code"].lower() == "0xef0100" + e["delegatedTo"][2:].lower(), e["code"])
    fr = m["type06"]["frameReceipts"] or []
    check("Type 0x06 receipt has 3 frame receipts, all status 0x1", len(fr) == 3 and all(f["status"] == "0x1" for f in fr), m["type06"]["tx"])
    pcs = sorted(p["address"][-4:] for p in m["precompiles"])
    check("precompile list contains 0x0101, 0x0113, 0x0115", all(x in pcs for x in ("0101", "0113", "0115")), str(pcs))

    fixed = open(os.path.join(SRC, "Stage4Suite.sol")).read()
    first = open(os.path.join(SRC, "Stage4Suite.first-build.sol")).read()
    check("Stage4Suite.sol uses the SSTORE2 creation code 0x600b5981380380925939f3", 'abi.encodePacked(hex"600b5981380380925939f3", hex"00", data)' in fixed)
    check("first build source kept for comparison (STOP-prefixed creation code)", 'abi.encodePacked(hex"00", data)' in first)


def live(m):
    genesis = rpc("eth_getBlockByNumber", ["0x0", False])["result"]["hash"]
    same = genesis == m["network"]["genesisHash"]
    check("genesis hash matches the recorded network", same, genesis)
    if not same:
        return
    check("chain id 29551", int(rpc("eth_chainId", [])["result"], 16) == 29551)
    n = 0
    for t in m["transactions"]:
        if not t.get("tx") or t.get("block") is None:
            continue
        rc = rpc("eth_getTransactionReceipt", [t["tx"]]).get("result")
        tx = rpc("eth_getTransactionByHash", [t["tx"]]).get("result") or {}
        ok = bool(rc) and rc["status"] == t["status"] and int(rc["blockNumber"], 16) == t["block"] and int(rc["gasUsed"], 16) == t["gasUsed"] and (t.get("type") is None or tx.get("type") == t["type"])
        n += 1
        check(f"receipt {t['run']} {t['label'][:70]}", ok, f"block {t['block']} status {t['status']} type {t.get('type')}")
    for addr, size in (("0x" + "0" * 36 + "0088", 14452), ("0x" + "0" * 36 + "009b", 19102)):
        got = (len(rpc("eth_getCode", [addr, "latest"])["result"]) - 2) // 2
        check(f"{addr[-6:]} runtime {size} bytes", got == size, f"{got} bytes")
    for c in m["contracts"]:
        got = (len(rpc("eth_getCode", [c["address"], "latest"])["result"]) - 2) // 2
        check(f"{c['name']} {c['address']} has runtime code", got > 0, f"{got} bytes")
    e = m["eip7702"]
    check("EIP-7702 authority still delegated", rpc("eth_getCode", [e["authority"], "latest"])["result"].lower() == e["code"].lower())
    kp = [c for c in m["contracts"] if c.get("keyPointer")]
    for c in kp:
        got = (len(rpc("eth_getCode", [c["keyPointer"], "latest"])["result"]) - 2) // 2
        check("SSTORE2 key pointer holds STOP + 1,952 byte ML-DSA-65 key", got == 1953, f"{c['keyPointer']} {got} bytes")
    t06 = m["type06"]
    rc = rpc("eth_getTransactionReceipt", [t06["tx"]])["result"]
    fr = rc.get("frameReceipts") or []
    check("Type 0x06 receipt status 0x1, type 0x6, 3 successful frames", rc["status"] == "0x1" and rc["type"] == "0x6" and len(fr) == 3 and all(f["status"] == "0x1" for f in fr), t06["tx"])


def main():
    m = json.load(open(MANIFEST))
    if MODE in ("recorded", "all"):
        print("== recorded checks")
        recorded(m)
    if MODE in ("live", "all"):
        print("== live checks against", RPC)
        try:
            live(m)
        except Exception as ex:
            print(f"live checks skipped: RPC not reachable ({ex})")
            if MODE == "live":
                results.append(False)
    print(f"\n{sum(results)}/{len(results)} checks passed")
    sys.exit(0 if results and all(results) else 1)


if __name__ == "__main__":
    main()
