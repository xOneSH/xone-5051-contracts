#!/usr/bin/env python3
"""Zero-dependency Python 3 live verifier: XDPoS PQ epoch header state on https://rpc.xone.sh/5051.

Read-only. Makes at most 8 JSON-RPC calls (one batch plus targeted block reads), never scans a
block range, and finishes in a few seconds. Checks:

  * chain ID 5051 and the client version
  * head height and the latest 900-block epoch boundary (epoch_block, epoch_block - 1)
  * extraData: length, V2 version byte 2, RLP [round, quorumCert] with no trailing bytes
  * quorum certificate: proposed block = parent hash / parent number, signature count and sizes
  * header fields validators, validator (proposer seal) and penalties
  * 0x0101 PQ_VERIFY liveness with a valid and a tampered ML-DSA-44 (scheme 0x0008) signature
  * no epoch-proof field in the RPC header (headers carry no epoch proof)

Usage: python3 verifiers/verify_5051_epoch_prover.py [RPC_URL] [--json]
"""
import json
import sys
import time
import urllib.request

ARGS = [a for a in sys.argv[1:] if not a.startswith("--")]
JSON_ONLY = "--json" in sys.argv[1:]
RPC = ARGS[0] if ARGS else "https://rpc.xone.sh/5051"
UA = "xone-epoch-prover-verifier/1.0"
EPOCH_LEN = 900
PQ_VERIFY = "0x0000000000000000000000000000000000000101"
ECDSA_LEN = 65
MLDSA65_SIG_LEN = 3309
HYBRID_SEAL_LEN = ECDSA_LEN + MLDSA65_SIG_LEN  # 3,374: ecdsa (65) || ML-DSA-65 (3,309)

# Wycheproof valid FIPS 204 ML-DSA-44 test vector (scheme 0x0008): public key, 32-byte message, signature.
MLDSA44_PK = "db9ac67708f2ba0fac1f92bd802f9be89ecab966feef59872a1a9ac90b1111170a561290ae86b13968f2506023c014ba09fa449a26e4e9d35595e73986506cc8790e4d07a94d6c736f7ae78cc5e3e3cf025ce06a09252bef97fe92e94cbd107b1844d1a7c690d88bff9e9336f8f58e0bd5ee384de9c7ffbb149a6fcd87c77288601d8843e28e0c7a60149d02ebc57b183c39888d98b61cd8ad48135ddb8a1666743bb689f44c1a92d52017b6a8fa493eeb839dffb086a9a6c399b194a52f0e4164c96ff8a2a54337de24350a866b5fe4195257778e72511221778f1eae5fa93ed3532f696b9b0767aded85f62ea311027c7f5fc4182dcd2864b1c26bd6dcf72ebdedf70471327be0ea1c2ae53e46489c6dbefa512a78fdd7be0ad3ada16a7f7b1ece49817b44868a2cc234bfdba556c32cc92ec2c5e8a5d206f2e4ee372d41681e67d1b7e7b0061870c57f600fafca85f98aed8ce4ba76bba961f9ed56e563220d3ced853b6b28e7527da0e0912bc932a23c8bab811429bbb4d49b2770bcda44abb932b11c0a5866409fce39fed2b459c86c8f6e1ab0aefc5879503f4b21a49b4b2de6760c9b6aaf041144a656a26af39f4578e1d482ddc1360ef751d9784b860ec373d415360fe99f32e126a2ac1243430e8bed1bc90b19b3d219c2712edcf81c44b4331f6421088e662b695e1fd8fa5091f616ab60af70f159b63368f1ac60d77b279ed47ef7f24ec2044bb6c2bc76d933ecd568f7e663392afc1d335abac6c03670adf87747dde90052f5cd45f7d30f43a4dc3c500ceb658fce235c171240baca1b5a14733d774b9416c540f53eb83481afc98344b12a4309e6222b08d978430467497010314c6f6b8caf65361c216106395275a67d7500dbc120f7918c6f8db7aa63fa965b4a22c70dc88f727d768ce2bfc7597fd470184e1c59a6b2e1204cc8c3d052c594d5771e0ccc8cfb191f47038b1c0672f07caf4747562d3d76a9816fb1def1391cf0f05fcdbf2a0eb6c21ac24b26e74ee403133e80a79313ddb02c1fa386c6dd1d420195343e3a104aff6d60887f7304fa9e3bb59bb55f820dd85b1445c54e9a38dc1c7f3b88eb36a9f48d13455e51c934825ff3cd8bedb2b5422344120399eef83a360b83440ebdd8ea6e01c95159e3735bb4408500caa785ca4049891c7331c4ea31ad9060ece768fd339e6904f88e27bad3b28845687be2cc9314f300fda56fe3ff2508e54c59123b068f86fe00213d5af8da1b1735423ed688f097c306dbc121b81f532fcaf872d9f80596642295d6e4bead478644081618ab903b39e9b5e7cc0b5f2742d8337b18d4ad4788db7443e946cafc1762a5da84070e8c2fd86d6c633f0b44ee234ba11b9e1440c94a08d0437015279690405353059020fd2f58f15dab18754177244adfb81ceab79c7840bf3884a3d364afc8c453a425fd8c5378eaa7445f8c6256bfbd03a66c53e8cf27e2c52f14ef3294afe79cda408f5dff933ca0211a78a4e3be3d9a932558ed71ed19bbb57f87937fa3d4a78128491ff096a261045bdd186325c42caa8c7564195a4d2499a1c17d21a52d1aacd221d9c8a1866963a20390f2fd43dcf56b308a1c01c38091fd3e04c12b695de497d48bcc268d50cb0bed793b8e6937e8d533afd568521f1c9377a3804d38e785674d7ce868d289938e33dda6edc76d25b15fcb38852b7803cfe62f08d9fbd070957c4e6f134973964c9dc009985c8501e7d8f72e7ec285d5289fdd07f64d62acaa9737b039efa7a9d1d175577c6bcf9dddcf692877af38e75263bebe2453155be61f0723c274388a532abe29dd7023e327085f4c9dda41839b7b3357ab9d"
MLDSA44_MSG = "0500000000000000000000000000000000000000000000000000000000000000"
MLDSA44_SIG = "c03f98018f2c8586afb3dd98beaa4bf79cc3cbd682a3cdea520ffaed261d6512ce1fe63dbf510a624241008fd2d42f3ce9eabd9a0ba9103322cf590f2098dfe579d444c3c57b6ec2c338b11f223fea1a4f27ad46873e1e5ce3225da83102c2b4828913722120d9cb8e3dc2248c462f81c5808d85788ceace06cb20329aeea5ba538e3f52a0326d34c954e4f1a49ec51a6e29c5a5aeb58d605fbc6198a89c3dfda80f1db671770856c30e9567086a803df0564582f7fb660ceca1e2ceca3568a19fec83224112972c63cd8229622199248d9c10a5ecdd310cf6a665130203cc16c68e4858cbc58540a38d47576eb7011264196483635989e45e326f795a3b2f247f2bc2a53e11af7d85f37d022174f2d96f586ed9c164ec566886d20a4f470aa01bc54c5a510aab588384c0feaceb6cce762648d41c58ff4694002b176fa4df01fe9c82c5e73ce883e4cbb56a09e0022918117a76b38e11a16bd1c9cf9b4e2ea72bb904d3803f8d84bb2851c64122574acc71e6a70922d89aa8d6a7b0af352d0f4bdba9d43ab2c39940298653db8bafa4df4da364af966d1b1689d0deb07d91144e1510aec7aa659922bfdbb6ba8561e9aa3bdc9994c5ac24df4e4fe1b94ba27f53380a98ce510c829613eff589e24496384254513e8a2f1cb600a4ea18425a99dbb41c92059cc986e16869d35f3f4e81b912beb646b54451ebb92d55b51dbbb43fafb461830ad351720cd0edde8f3a46e62f42446811703f52100affd3e7076125c82f610f03d684a305e08743d58ea089752bd1a7c5ee47ce1dfdc1198afefea9038d9111bc4e2cbad7bd4eff7ab5e4446ebf42d6eab3c3c1577a5f7c7165108d29327f86de9140ef06228e6a5650dbe17617cc5ab92a7bfddbdd058ac880b5a3f8fe75d1504f40cc119dc61249dcf076a2b2226e40812e11445c057150e8d59c78fde8a552f867193d5e6411c81a9a0b6e2107890a6360693c30d3ea86210a3e93b043f291b96e6b7038eb99e59fc1bdb2d181ee658990c9566ca79ce59fed6fd9238eb1e0e3ec445e47b755cce9b985828d856c9251c53723f4320d87f7a4c5f22e5a447dffc722ece7e8a69cc7895402185ba731c2c23c34abd4e209f819ca336581c64c6c2f8b77246cfc136f4baaa5addba1ed71d38bf9d7294472c1d7278e39a3adae326af6728cdde6a69bfea3bf85656e5dbecf078baa2e260748b95fb5108e387caa78d0505516229ba4f985aa5d814431a8fa2bed07a1fd2e86fb1e402e88282e8c50c3790aa643fb7fcde84f9af52ce788df29f20a67d6dfe5d369a18d35b01fe778d19ea16fc81f076edae6fe1d98cd502514cf4a999590a55c390567577c6f62f86bce4125f6f3e4224e9802f946999c13d324b3c70e1f73156710dddff3e506f7803e57a55a6b8f3e0a2d079433b09eddba9a8ef55883fea7dda3b0cf827a7fa5f5c741725ca089c7d12554f30ad3ef4f771b8ebe260f8da6afa6a806260d65800c49c6ccf2fc62cb1241989b46640e93d0b9498046007b71265c0fbe256a2e62639535b728c301ffda71482c8e65b6ba6b1f6fa14e94ec5064dd549f1b7abdfdf7de588002380231cb7a705639cd5ebf55bf63f6e6df921e813462e5afb58b8febb6b44a716d536d56b6205add832f0b4c7034daa8df7c6d10fae4cee9a845e9d36acd030f441eb0bb87ac5a0ddc7be34ddfbc35fb643075e0a88ef6651397ecff9e2927526ae3035a8499557c0aa9331276b5fe66bba26f346c7fc6097508a91d2ed0b276fa3b0c520a6770e6e55c4edc9adf10be9b4d96b16f10da4b77ae21918d0f7b8e14cc59d7bb5a98281f6c86b29c7f17bc69edb7e280fb4bb37925e05aa7323c529f73ce6ff906d2f517959166cd603e50c1df8dc2782d023abe3206609c0ea8ea58637eca37ce1101ebfe8b564811f8f24870a4d5023c9073c2890d6deeb92b72d83d10a458841c22534ace13c5e5663e13d225ec5b4190d1efda85295977d360455a089a75df14b9d1f73a896ce2d35718c1ac5d6b85eb828338ec2679ec1f3217be2e95af2146a10268744683d457eec1a89b5b9893b9728d921c8aa6d78f02e2b2584fe8233144891d3cd25a7598f0ab588f31410a6b4934057e9110b73e187302becf0a7999a27469924d8a2be10191bd3f09beae3167b5681d01f7303c26f75c20e5c004120c4e068c850e6e9ee41e8e0d136113dd8b9be1befa6e090b7f7e18a2bdeabddc55394ea68af903322d556d7367b5f97a02fdf1fec2cd9b86cafabcb54f7568cf1cd5d5b89794828e12f7bf8e217a868958d50029dfa67869d6c5043b9c0b212caa9157d21a8c1669b6a2a7a5900befcd321600f2e1c4512f4106ae8bfd0b0fec3772ed13d8f52e53e60ceddd64ee01b391a3c0cd701066ae28791a49d5e22de763bc26f92f8fdd06ad9d3c83b330fe59a94747fe95d5a86bf8b0a545ff364531ae5594748172437fd6e2856f355499cb3f0b175dd7487f555ae6b80aba2e635e5bd5395e1b036c889e55afe3aed32557561e4cf2c2d708f43109685ada8d4ec8aae6155736badd3702bdf0bed5998915a2652017b76c21001cd1a34e854a07017503f623541297496caef977b27c44f8603726a8244ad18808d046d5e7b9883772d4b7519fc2a85764ed299b85ca464c84a38b0bb8ba8ec702077b705d77187afadaebb93e3866a2be8cd08424169b480c9696107d2ebffb7cb021ea6ac5623eb88a4cc0dbc4642589966c7faf1e7643e1b125808dd4103222b8f00c9be13622206b64f196f1023350b6db26f6c58c62c98ba2d2dc971852402f3a1281f07d1d46d035b12e23bca383427885dfe02cf2e75cddc24279b452d0f423b6852bc5979df09d4a3b70ffdacd3171680e1b6137225343392d6281d61c12718bc790f4354e52cf73d7debbe84adfb4ada9a07b6bcdcc37fa04d3d263231baff446b49590a5daab6cdc1da5d2b7759d8917ca085c6dee5e58b4d62aaa915aad21d74825c5b76e2cdbb7f5373463eea8ab14b4df15f43de7f47e50f7735dfd6e655690307ce51065f15fd8fb8b843f2df930be170dd113151582a44e1b78145aa31fce96f544e8ed844a086cf5aa3e2d6949d8b51a9b2833122e3f8e1e21a272a303d2f7e7bf76b541cd4b8e285c2a943bd2f00d709608954c8ecfbef1fa9ef9ef2913a3b2070bef93447ebdb9e35a6d82b510e626074179ccc287e1f8846d2c83ff935d0c264e26c3863c00ff38958dafff7f370c4c3b7b14068550bfb076a8b00bb1ccc07f096b570f08ba130b0726e70c1d1e2f555f65696f8aa0b7c2e2e8ebf906141a2b4c515b68798f9bbdddeaeffd0e0f192c4d5054575f828c959acddbee061b3244596c819bfe000000000000000000000000000000000000000000001121313a"

CALLS = 0
passed = 0
failed = 0
results = []


def post(payload):
    global CALLS
    CALLS += 1
    req = urllib.request.Request(
        RPC,
        data=json.dumps(payload).encode(),
        headers={"Content-Type": "application/json", "User-Agent": UA},
    )
    with urllib.request.urlopen(req, timeout=15) as resp:
        return json.loads(resp.read().decode())


def batch(calls):
    out = post([{"jsonrpc": "2.0", "id": i, "method": m, "params": p} for i, (m, p) in enumerate(calls)])
    by_id = {r["id"]: r for r in out}
    res = []
    for i in range(len(calls)):
        r = by_id[i]
        if "error" in r:
            raise RuntimeError("RPC error on %s: %s" % (calls[i][0], r["error"]))
        res.append(r["result"])
    return res


def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
    else:
        failed += 1
    results.append({"check": name, "pass": bool(cond), "detail": detail})
    if not JSON_ONLY:
        print("  [%s] %s%s" % ("PASS" if cond else "FAIL", name, (" (" + detail + ")") if detail else ""))


def rlp_decode(b, i=0):
    p = b[i]
    if p < 0x80:
        return b[i : i + 1], i + 1
    if p <= 0xB7:
        n = p - 0x80
        return bytes(b[i + 1 : i + 1 + n]), i + 1 + n
    if p <= 0xBF:
        l = p - 0xB7
        n = int.from_bytes(b[i + 1 : i + 1 + l], "big")
        return bytes(b[i + 1 + l : i + 1 + l + n]), i + 1 + l + n
    if p <= 0xF7:
        n = p - 0xC0
        start, end = i + 1, i + 1 + n
    else:
        l = p - 0xF7
        n = int.from_bytes(b[i + 1 : i + 1 + l], "big")
        start, end = i + 1 + l, i + 1 + l + n
    out, j = [], start
    while j < end:
        x, j = rlp_decode(b, j)
        out.append(x)
    if j != end:
        raise ValueError("RLP list overrun")
    return out, end


def u(x):
    return int.from_bytes(x, "big") if x else 0


def u256(n):
    return n.to_bytes(32, "big")


def abi_bytes(b):
    pad = (32 - (len(b) % 32)) % 32
    return u256(len(b)) + b + b"\x00" * pad


def encode_0101(scheme_id, pk, msg, sig):
    padded = lambda n: 32 + ((n + 31) // 32) * 32
    off_pk = 128
    off_msg = off_pk + padded(len(pk))
    off_sig = off_msg + padded(len(msg))
    return u256(scheme_id) + u256(off_pk) + u256(off_msg) + u256(off_sig) + abi_bytes(pk) + abi_bytes(msg) + abi_bytes(sig)


def describe(label, b):
    """Decode one header and run the structural checks. Returns a summary dict."""
    n = int(b["number"], 16)
    extra = bytes.fromhex(b["extraData"][2:])
    seal = bytes.fromhex(b.get("validator", "0x")[2:])
    validators = bytes.fromhex(b.get("validators", "0x")[2:])
    penalties = bytes.fromhex(b.get("penalties", "0x")[2:])
    s = {
        "label": label,
        "number": n,
        "hash": b["hash"],
        "parentHash": b["parentHash"],
        "timestamp": int(b["timestamp"], 16),
        "miner": b["miner"],
        "txCount": len(b.get("transactions", [])),
        "extraDataBytes": len(extra),
        "extraVersionByte": extra[0] if extra else None,
        "validatorSealBytes": len(seal),
        "validatorsFieldBytes": len(validators),
        "penaltiesFieldBytes": len(penalties),
        "headerKeys": sorted(b.keys()),
    }
    check("%s: extraData is non-empty" % label, len(extra) > 0, "%d B" % len(extra))
    check("%s: extraData version byte is 2 (XDPoS V2)" % label, s["extraVersionByte"] == 2, "0x%02x" % (extra[0] if extra else 0))
    ok = False
    try:
        top, end = rlp_decode(extra, 1)
        ok = isinstance(top, list) and len(top) == 2 and end == len(extra)
        rnd = u(top[0])
        qc = top[1]
        pbi, sigs, gap = qc
        qc_hash = "0x" + pbi[0].hex()
        qc_round, qc_number = u(pbi[1]), u(pbi[2])
        s.update(
            {
                "round": rnd,
                "qcProposedHash": qc_hash,
                "qcProposedRound": qc_round,
                "qcProposedNumber": qc_number,
                "qcSignatures": len(sigs),
                "qcSignatureBytes": [len(x) for x in sigs],
                "qcGapNumber": u(gap),
                "extraTrailingBytes": len(extra) - end,
            }
        )
    except Exception as ex:  # noqa: BLE001
        s["decodeError"] = str(ex)
    check("%s: extraData decodes as RLP [round, quorumCert] with no trailing bytes" % label, ok)
    if ok:
        check(
            "%s: QC certifies the parent (hash and number %d)" % (label, n - 1),
            s["qcProposedHash"] == b["parentHash"].lower() and s["qcProposedNumber"] == n - 1,
            "qc block %d" % s["qcProposedNumber"],
        )
        check(
            "%s: QC carries %d signatures, each %d B (65 B ECDSA + 3,309 B ML-DSA-65)" % (label, s["qcSignatures"], HYBRID_SEAL_LEN),
            s["qcSignatures"] >= 1 and all(x == HYBRID_SEAL_LEN for x in s["qcSignatureBytes"]),
            "sizes %s" % s["qcSignatureBytes"],
        )
    check(
        "%s: validator (proposer seal) field is %d B" % (label, HYBRID_SEAL_LEN),
        len(seal) == HYBRID_SEAL_LEN,
        "%d B" % len(seal),
    )
    check("%s: penalties field is empty" % label, len(penalties) == 0, "%d B" % len(penalties))
    proof_keys = [k for k in b.keys() if "proof" in k.lower() or "epoch" in k.lower()]
    s["epochProofHeaderKeys"] = proof_keys
    check("%s: RPC header exposes no epoch-proof field" % label, not proof_keys, ",".join(proof_keys) or "none")
    return s


def main():
    t0 = time.time()
    if not JSON_ONLY:
        print("xOne 5051 epoch prover header verifier (read-only) against %s" % RPC)
    cv, cid, head_hex = batch([("web3_clientVersion", []), ("eth_chainId", []), ("eth_blockNumber", [])])
    head = int(head_hex, 16)
    epoch_block = head - (head % EPOCH_LEN)
    check("chain ID is 5051", int(cid, 16) == 5051, "%s (%d)" % (cid, int(cid, 16)))
    check("client identifies as xone", cv.startswith("xone/"), cv)
    check("head is at or past the pqVerifyExtendedBlock fork block 52,400", head >= 52400, "head %d" % head)

    blocks = batch(
        [
            ("eth_getBlockByNumber", ["latest", False]),
            ("eth_getBlockByNumber", [hex(epoch_block), False]),
            ("eth_getBlockByNumber", [hex(epoch_block - 1), False]),
        ]
    )
    head_b, ep_b, epm1_b = blocks
    if not JSON_ONLY:
        print("\nHeader checks")
    summaries = [
        describe("head", head_b),
        describe("epoch boundary %d" % epoch_block, ep_b),
        describe("epoch boundary - 1 (%d)" % (epoch_block - 1), epm1_b),
    ]
    check("latest block number equals eth_blockNumber", int(head_b["number"], 16) == head, str(head))
    check("epoch boundary is a multiple of 900", epoch_block % EPOCH_LEN == 0 and int(ep_b["number"], 16) == epoch_block, str(epoch_block))
    check(
        "epoch boundary parent hash equals hash of epoch boundary - 1",
        ep_b["parentHash"].lower() == epm1_b["hash"].lower(),
    )
    same_shape = len({s["extraDataBytes"] for s in summaries}) == 1 and len({s["extraVersionByte"] for s in summaries}) == 1
    check(
        "epoch boundary header has the same extraData length and version as its parent (no epoch proof added to the header)",
        same_shape,
        "extraData %s B" % [s["extraDataBytes"] for s in summaries],
    )

    pk, msg, sig = bytes.fromhex(MLDSA44_PK), bytes.fromhex(MLDSA44_MSG), bytes.fromhex(MLDSA44_SIG)
    bad = bytearray(msg)
    bad[0] ^= 0x01
    good_in = "0x" + encode_0101(0x0008, pk, msg, sig).hex()
    bad_in = "0x" + encode_0101(0x0008, pk, bytes(bad), sig).hex()
    unk_in = "0x" + encode_0101(0x9999, b"\x11" * 32, msg, b"\x22" * 64).hex()
    if not JSON_ONLY:
        print("\n0x0101 PQ_VERIFY liveness")
    outs = batch(
        [
            ("eth_call", [{"to": PQ_VERIFY, "data": good_in}, "latest"]),
            ("eth_call", [{"to": PQ_VERIFY, "data": bad_in}, "latest"]),
            ("eth_call", [{"to": PQ_VERIFY, "data": unk_in}, "latest"]),
        ]
    )
    vals = [int(o, 16) if o and o != "0x" else None for o in outs]
    check("0x0101 ML-DSA-44 (0x0008) valid signature returns 1", vals[0] == 1, "returned %s" % vals[0])
    check("0x0101 ML-DSA-44 (0x0008) tampered message returns 0", vals[1] == 0, "returned %s" % vals[1])
    check("0x0101 unknown scheme 0x9999 returns 0 without revert", vals[2] == 0, "returned %s" % vals[2])

    elapsed = round(time.time() - t0, 2)
    report = {
        "rpc": RPC,
        "clientVersion": cv,
        "chainId": int(cid, 16),
        "head": head,
        "epochLength": EPOCH_LEN,
        "latestEpochBoundary": epoch_block,
        "epochIndex": epoch_block // EPOCH_LEN,
        "blocksIntoEpoch": head - epoch_block,
        "headers": summaries,
        "pqVerify0101": {"validMLDSA44": vals[0], "tamperedMLDSA44": vals[1], "unknownScheme": vals[2]},
        "epochProofObserved": any(s["epochProofHeaderKeys"] for s in summaries),
        "rpcCalls": CALLS,
        "elapsedSeconds": elapsed,
        "passed": passed,
        "failed": failed,
    }
    if JSON_ONLY:
        print(json.dumps(report, indent=2))
    else:
        print("\nLive epoch header summary")
        cols = ["label", "number", "extraDataBytes", "extraVersionByte", "round", "qcProposedNumber", "qcSignatures", "validatorSealBytes", "penaltiesFieldBytes"]
        rows = [[str(s.get(c, "")) for c in cols] for s in summaries]
        widths = [max(len(c), *(len(r[i]) for r in rows)) for i, c in enumerate(cols)]
        print("  " + " | ".join(c.ljust(widths[i]) for i, c in enumerate(cols)))
        print("  " + "-+-".join("-" * w for w in widths))
        for r in rows:
            print("  " + " | ".join(r[i].ljust(widths[i]) for i in range(len(cols))))
        print(
            "\nhead %d | latest epoch boundary %d (epoch %d, %d blocks in) | client %s"
            % (head, epoch_block, epoch_block // EPOCH_LEN, head - epoch_block, cv)
        )
        print("epoch proof in headers: %s" % ("observed" if report["epochProofObserved"] else "none observed"))
        print("RPC calls: %d | elapsed: %.2f s" % (CALLS, elapsed))
        print("\nResult: %d/%d checks passed" % (passed, passed + failed))
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
