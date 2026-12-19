#!/usr/bin/env python3
"""Standalone Python 3 stdlib-only verifier for Wave 10 on https://rpc.xone.sh/5051."""
import json
import sys
import urllib.request

RPC = "https://rpc.xone.sh/5051"
HDR = {"Content-Type": "application/json", "User-Agent": "xone-wave10-verifier/1.0"}
E = 10**18

DEPLOYER  = "0xCa69057aB974c775899F52D66682b386F2bBA7A3"
BOB       = "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a"
OWNER2    = "0x81c45aA86A15FAa5fFb6F09946cD4b1B13104Ac2"
OWNER3    = "0xe63C1528ff6ACF9fF08c9AA79c99C33f24883bd1"
RECIPIENT = "0x93364D720116B3bb9528276143C9858E5590fede"
VOTER1    = "0x8d2566bec6745B87126DA1f60B523fDf62F85BBE"
VOTER2    = "0x7B6bA512A55003c6D0FD8DBD787059fE3E0Fc090"

CONTRACTS = {
    "XDCNameRegistry":     ("0x635d36DB3Ee09FF58FAf21bE6195f57A76e21B9B", 4431, "0xd12e0a09fef6493432138265811ca793ee98263a8548b64076d025d2e8a9d79b"),
    "RWAIdentityRegistry": ("0xfA214472244041A168F3B2a94bA429959e71C0e3",  873, "0xad43824d4891b831d0f8b33e2f2ac3a1e5cca57e11e5fd69af7bec8d108586ad"),
    "ERC3643RWAToken":     ("0x642fC194FDe480d9b79C7a840D02c2487Bf5AA15", 2995, "0xe0e67494e5bc04eedde3cea6f05d1018cf39e481eb134db2f35ce078c20e2e94"),
    "StableTokenA_sUSDC":  ("0x814ef91A1d9E5dc638AeBA5ec9945D2523308a8f", 1804, "0x3124bdec640081d3f40dc0f54e1cff47e71109669d7c2e0a6ad61e746a3e0f0a"),
    "StableTokenB_sUSDT":  ("0x020b29AD53EADF606F177AEcD8F3321664aB44Ff", 1804, "0x147085101cdfd032e5cf8344a4490dfa45e007c0d9e9eca32f6d24ce8ba1bbee"),
    "StableSwap2Pool":     ("0x48537303eAef8559bFCCC3D1e4700270E661c929", 3582, "0x33b434ae82dd68e40dab22852648287d5113fedad49c39e975615e4f8e23f5cb"),
    "PQTimelockTarget":    ("0xCb09d33978FC947937dbec10D86625d1Ee475D8e",  538, "0xce110b684748e9977ed84c928fd2a62e64bf502863f3e99ece0a315f0dc5bc29"),
    "PQRelayedGovernor":   ("0x9De0BDe189604f3F304BCbD96d0c2DE1cb1a078B", 4379, "0x227cf6e3d17af1ce4b3147d38b0f6b03fd8d821073daf9a33d07a7d145f3feca"),
    "ERC2981RoyaltyNFT":   ("0x9882eaAFA98A7cBC22eba5d7bA445aE883779521", 2634, "0x91e7b8abb1ee603418286d0f1997f216370e0f4f3d14dc89984edf91dafe650c"),
    "RoyaltyMarketplace":  ("0xdcEc3209F28BEc83063b764A4CE09c019fd69C89", 2549, "0x8381a23564de4eda76586bcf9475c9eaf140128ee93d09b66c33d145970a7042"),
    "BatchDisperse":       ("0xdE08191777a79E0F15706190A2aB34E46CE5Dd2D", 1272, "0xc409dfebfe9781b3ff84aa6c90aca86235216ca03a1eebd2e449901ba9a9d3c1"),
}

TXS = [
    # Track 1: ENS / .xdc
    ("T1 commit xone.xdc",           "0xd5e5ea3548280806b53e436da78063886547821aa3440143909bfe904548aaf6", 1),
    ("T1 premature register revert", "0xcd764583b54a5f9b285e785b269fc45b70957c853a9d89c3e8fa67c2252c72bf", 0),
    ("T1 register xone.xdc",         "0x260b0059f0c03ca2477ceece1a8681ce3591beb680a0b81b7d207d4fcc3452df", 1),
    ("T1 setText url",               "0x82f1b3c12ed13adb66f09bf677fb2e77b6a8b633c4b84833bdd642b0a812244e", 1),
    ("T1 setPrimaryName xone.xdc",   "0x217e42f8c26714ed2465bd78748033fe1e234bf30a336039005420b226b643fb", 1),
    ("T1 setSubnodeOwner pq.xone",   "0x1d28d171a9ce529b42abe68d29ae462b6a4c1a4e502d0fde3605024cd08c27dd", 1),
    ("T1 renew xone.xdc +180d",      "0x489f8c461c39bb5bb59da0034839931c71a32d5d3bcfb3c1ff33834fa50e6cad", 1),
    ("T1 commit duplicate xone",     "0x9811dfa11902132fd1630dc9f03d2bd8eaf216e80c2a04294c6d8d50369d37c3", 1),
    ("T1 duplicate register revert", "0x921bd7d2f61691e214d3ccad421ac810016e2158a029e54560624f4c45d006f2", 0),
    # Track 2: ERC-3643 RWA
    ("T2 KYC Alice (840)",           "0x54240e54ba7fc2f07015d09e4ffef5885d94bbf040fce93c238efe91414047bc", 1),
    ("T2 KYC Bob (356)",             "0xe68f2eac78b4af4e70f23014375ba90cec22243ba09fb53f61b1166fd744218a", 1),
    ("T2 mint 1000 xRWA",            "0x1b8bd04ab4160771327be7c703ac08f23d75280291fe720c0c201c5d01d2b754", 1),
    ("T2 Alice->Bob 250 xRWA",       "0x195ba93cfaa5b3f5cb2441c07b63a05349759c12df7df03e85fe852ef88bee60", 1),
    ("T2 unverified Charlie revert", "0x15d3ec4dd6dab7f2ad9175faa3e9dded6e929ef87a172a1c28a1e48a87896a2b", 0),
    ("T2 freeze Bob",                "0xf7b12ba28e70f62c3b052fa1a62e50d4681196f80b8c921ef9fafe736d6cc734", 1),
    ("T2 frozen Bob transfer revert","0x37879c9b09dbc07d43005fed1b0211db1b7e224084ce907f7f88ea87fda36abe", 0),
    ("T2 forcedTransfer 100",        "0x5cf4d4985eb1d086f1705efc57e2716e09f7fa9f596ed1b9e3f6b300926c257b", 1),
    ("T2 unfreeze Bob",              "0x6fe4f036c989cc0fc4dbbe2b22b4208cc62a489678037d0594ecba00aff11099", 1),
    ("T2 Bob->Alice 50 xRWA",        "0x98b782b62eb1aba573e4567c85e6f1533903ced8c02f2b1d1d8fcba32af87f32", 1),
    # Track 3: StableSwap A=100
    ("T3 addLiquidity [100k,100k]",  "0xabe9409f5f764de773064bc370b617246f06a2866c81d533140f52d67ae286c7", 1),
    ("T3 exchange 20k sUSDC->sUSDT", "0x6ea3f9cbf0ea391a066e4ce814ed78e69295851324e77e611f2287691b08b058", 1),
    ("T3 removeLiquidityImbalance",  "0x3f51959e4331025e87eeecccffed0e066a0676e5fde8e5be13b9360c86258ab9", 1),
    # Track 4: Gasless PQ DAO (0x0113 ML-DSA-65)
    ("T4 setGovernor",               "0x226c5462a1cff5167b67b7a6feeafc71dc5997a12b2897c8cd5623f91353f26d", 1),
    ("T4 register voter1",           "0xa90386556d3b3702686611357130fbdd6ed6c70a5ea13f0e087a0bf054a46f4d", 1),
    ("T4 register voter2",           "0xb88ec10c71bba2dc627b1a32bc9ff429c080bcc5f23e86bd9bd8e53c63cad9a9", 1),
    ("T4 propose #1",                "0x756e5221a18d99a185d481576a30932a7bfd66a00f1d4a7340bfd7320f56c200", 1),
    ("T4 relay voter1 ML-DSA-65",    "0x08e2c54255b64aa545cf1ff08dbad64195afeb4be389d57115cf1ea45f31c6cb", 1),
    ("T4 replay voter1 revert",      "0xef51343555808b2c2217005846278e26bbb9c7da823d8198b994bc0e629f3c4f", 0),
    ("T4 invalid ML-DSA-65 revert",  "0x616d6e4b4427277377b0755fe84ba724aed9e5fa5011c38ee7a0de290a412bca", 0),
    ("T4 relay voter2 ML-DSA-65",    "0xd8bf88bf94dbbc62dea43832661b25acc6a1339bca1b3ce0648fe8814a25f005", 1),
    ("T4 queue #1",                  "0x90e4ae6bc90965fab8c134665cd51c78473b3254ed5b220b89e23ca87e048e56", 1),
    ("T4 premature execute revert",  "0x111b3177899f878b052aa5a04417a99276079573ea0f4696d023503487c61b6b", 0),
    ("T4 execute #1",                "0x26b3aab34775bbba434e0f7964741b630934d573461e6bd6b93310ae05080d7e", 1),
    # Track 5: ERC-2981 Royalty Marketplace + BatchDisperse
    ("T5 mint NFT #1",               "0xe1ffc77e7d67e515f849af1f8d157971742b924ed484408e0af858583b63207d", 1),
    ("T5 list #1 1.0 XDC",           "0xe0fa2d2cca1c2ccdb8bca0aaedd37859feaf2cd1db08ecca5e1914b58735c321", 1),
    ("T5 buy #1 1.0 XDC",            "0x0a406d0264fa0d7784f9a658fc63bd8f34b7e030ae66f788ae000d663520e341", 1),
    ("T5 makeOffer 2.0 XDC",         "0xf1f153155ca484bb57d920b25e35ee871df9eeff3ee176e69918ba790a4f9923", 1),
    ("T5 acceptOffer 2.0 XDC",       "0xff0952facb2cffc3bcd607ccfa76ded56bc3ff2f69ab9eb36958bf1e0588cd86", 1),
    ("T5 disperseNative 4 recips",   "0xcbc76c7058f40dcc803c8580a9d10eb114e32cedde773e219949cde4382d74c5", 1),
    ("T5 disperseToken 4 recips",    "0x02546552a6514a260aca75e327199396c1d78e12e40a3e52623cff6ba77a658f", 1),
]

passed = 0
failed = 0


def rpc(method, params=None):
    payload = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=payload, headers=HDR)
    with urllib.request.urlopen(req, timeout=30) as r:
        j = json.loads(r.read().decode())
    if "error" in j:
        raise RuntimeError(f"RPC {method} error: {j['error']}")
    return j["result"]


def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"  [PASS] {name}" + (f" ({detail})" if detail else ""))
    else:
        failed += 1
        print(f"  [FAIL] {name}" + (f" ({detail})" if detail else ""))


def enc_u256(v: int) -> str:
    return f"{v:064x}"


def enc_addr(a: str) -> str:
    return a.lower().replace("0x", "").rjust(64, "0")


def enc_b32(h: str) -> str:
    return h.lower().replace("0x", "").rjust(64, "0")


def enc_b4(h: str) -> str:
    return h.lower().replace("0x", "").ljust(64, "0")


def enc_str(s: str) -> str:
    b = s.encode("utf-8")
    pad = ((len(b) + 31) // 32) * 32
    return enc_u256(len(b)) + b.hex().ljust(pad * 2, "0")


def eth_call(to: str, data_hex: str) -> bytes:
    res = rpc("eth_call", [{"to": to, "data": data_hex}, "latest"])
    return bytes.fromhex(res[2:])


def dec_u256(b: bytes, word: int = 0) -> int:
    return int.from_bytes(b[word * 32 : (word + 1) * 32], "big")


def dec_addr(b: bytes, word: int = 0) -> str:
    return "0x" + b[word * 32 + 12 : (word + 1) * 32].hex()


def dec_str(b: bytes) -> str:
    off = dec_u256(b, 0)
    ln = int.from_bytes(b[off : off + 32], "big")
    return b[off + 32 : off + 32 + ln].decode("utf-8")


def stableswap_get_d(x0: int, x1: int, A: int = 100) -> int:
    s = x0 + x1
    if s == 0:
        return 0
    d = s
    ann = A * 4
    for _ in range(255):
        dp = d
        dp = (dp * d) // (x0 * 2)
        dp = (dp * d) // (x1 * 2)
        dprev = d
        d = ((ann * s + dp * 2) * d) // ((ann - 1) * d + 3 * dp)
        if abs(d - dprev) <= 1:
            return d
    raise RuntimeError("D did not converge")


def stableswap_get_y(x_new: int, x0: int, x1: int, A: int = 100) -> int:
    d = stableswap_get_d(x0, x1, A)
    ann = A * 4
    c = (d * d) // (x_new * 2)
    c = (c * d) // (ann * 2)
    b = x_new + d // ann
    y = d
    for _ in range(255):
        yprev = y
        y = (y * y + c) // (2 * y + b - d)
        if abs(y - yprev) <= 1:
            return y
    raise RuntimeError("Y did not converge")


def main():
    print("=== Wave 10 Standalone Verifier (https://rpc.xone.sh/5051) ===")
    cid = int(rpc("eth_chainId"), 16)
    check("chainId == 5051", cid == 5051, f"got {cid}")

    # 1. All 11 contracts bytecode + deploy receipt
    print("\n--- Contract Bytecode & Deploy Receipts ---")
    for name, (addr, rt_len, tx) in CONTRACTS.items():
        code = rpc("eth_getCode", [addr, "latest"])
        actual_len = (len(code) - 2) // 2
        rc = rpc("eth_getTransactionReceipt", [tx])
        ok = (
            actual_len == rt_len
            and rc is not None
            and int(rc["status"], 16) == 1
            and rc.get("contractAddress", "").lower() == addr.lower()
        )
        check(f"deploy {name}", ok, f"{actual_len} B @ {addr[:10]}.. blk {int(rc['blockNumber'], 16)}")

    # 2. All 40 key interaction receipts
    print("\n--- Live Transaction Receipts (40 key txs) ---")
    for label, tx, exp_st in TXS:
        rc = rpc("eth_getTransactionReceipt", [tx])
        st = int(rc["status"], 16) if rc else -1
        check(f"rx {label}", rc is not None and st == exp_st, f"status={st} gas={int(rc['gasUsed'],16) if rc else 0}")

    # 3. Track 1 On-Chain State (XDCNameRegistry)
    print("\n--- Track 1 State: XDCNameRegistry ---")
    ens = CONTRACTS["XDCNameRegistry"][0]
    xone_node = "0x7108706c8b82967be02746ed1f675894cb2d9e356b76b7658c82cf32406ce649"
    pq_node   = "0x9a2d3034af1abcbdff3b5820a37027574057bbfa214173fdafa9dbc217f33621"
    r_xone = dec_addr(eth_call(ens, "0x5c23bdf5" + enc_b32(xone_node)))
    r_pq   = dec_addr(eth_call(ens, "0x5c23bdf5" + enc_b32(pq_node)))
    o_pq   = dec_addr(eth_call(ens, "0x7dd56411" + enc_b32(pq_node)))
    rev    = dec_str(eth_call(ens, "0x9af8b7aa" + enc_addr(DEPLOYER)))
    txt    = dec_str(eth_call(ens, "0x59d1d43c" + enc_b32(xone_node) + enc_u256(64) + enc_str("url")))
    exp    = dec_u256(eth_call(ens, "0x40711fb0" + enc_b32(xone_node)))
    check("resolve(xone.xdc) == deployer", r_xone.lower() == DEPLOYER.lower(), r_xone)
    check("resolve(pq.xone.xdc) == bob", r_pq.lower() == BOB.lower(), r_pq)
    check("ownerOf(pq.xone.xdc) == bob", o_pq.lower() == BOB.lower(), o_pq)
    check("reverseResolve(deployer) == 'xone.xdc'", rev == "xone.xdc", rev)
    check("text(xone.xdc, 'url') == 'https://xone.sh'", txt == "https://xone.sh", txt)
    check("expiryOf(xone.xdc) renewed +180d", exp == 1844777475, str(exp))

    # 4. Track 2 On-Chain State (ERC-3643 RWA)
    print("\n--- Track 2 State: ERC-3643 RWA ---")
    idr = CONTRACTS["RWAIdentityRegistry"][0]
    rwa = CONTRACTS["ERC3643RWAToken"][0]
    check("isVerified(Alice) == True", dec_u256(eth_call(idr, "0xb9209e33" + enc_addr(DEPLOYER))) == 1)
    check("isVerified(Bob) == True", dec_u256(eth_call(idr, "0xb9209e33" + enc_addr(BOB))) == 1)
    check("isVerified(Charlie) == False", dec_u256(eth_call(idr, "0xb9209e33" + enc_addr(OWNER2))) == 0)
    check("investorCountry(Alice) == 840", dec_u256(eth_call(idr, "0x7e42683b" + enc_addr(DEPLOYER))) == 840)
    check("investorCountry(Bob) == 356", dec_u256(eth_call(idr, "0x7e42683b" + enc_addr(BOB))) == 356)
    check("frozen(Bob) == False", dec_u256(eth_call(rwa, "0xd0516650" + enc_addr(BOB))) == 0)
    check("RWA balanceOf(Alice) == 900e18", dec_u256(eth_call(rwa, "0x70a08231" + enc_addr(DEPLOYER))) == 900 * E)
    check("RWA balanceOf(Bob) == 100e18", dec_u256(eth_call(rwa, "0x70a08231" + enc_addr(BOB))) == 100 * E)
    check("RWA balanceOf(Charlie) == 0", dec_u256(eth_call(rwa, "0x70a08231" + enc_addr(OWNER2))) == 0)
    check("RWA totalSupply == 1000e18", dec_u256(eth_call(rwa, "0x18160ddd")) == 1000 * E)

    # 5. Track 3 On-Chain State & Newton-Raphson Math (StableSwap A=100)
    print("\n--- Track 3 State & Math: StableSwap2Pool ---")
    spool = CONTRACTS["StableSwap2Pool"][0]
    susdc = CONTRACTS["StableTokenA_sUSDC"][0]
    check("StableSwap A == 100", dec_u256(eth_call(spool, "0xf446c1d0")) == 100)
    check("StableSwap FEE_BPS == 4", dec_u256(eth_call(spool, "0xbf333f2c")) == 4)
    b0 = dec_u256(eth_call(spool, "0x4903b0d1" + enc_u256(0)))
    b1 = dec_u256(eth_call(spool, "0x4903b0d1" + enc_u256(1)))
    inv_d = dec_u256(eth_call(spool, "0x47cd4fbe"))
    lp_ts = dec_u256(eth_call(spool, "0x18160ddd"))
    y_calc = stableswap_get_y(120_000 * E, 100_000 * E, 100_000 * E, 100)
    raw_dy = 100_000 * E - y_calc - 1
    fee_calc = (raw_dy * 4) // 10_000
    dy_calc = raw_dy - fee_calc
    check("Newton-Raphson 20k swap == 19,971.309668 sUSDT", dy_calc == 19971309667840364419685, f"{dy_calc/E:.6f} vs x*y=k 16666.666667")
    check("Final balances match exact post-imbalance state", b0 == 104999398952914556426115 and b1 == 75028090456660298346658)
    check("invariantD() == getD(bal0, bal1)", inv_d == stableswap_get_d(b0, b1, 100) == 180014726157720203941114, f"D={inv_d/E:.4f}")
    check("LP totalSupply matches post-burn", lp_ts == 180007524748559936874848)

    # 6. Track 4 On-Chain State (Gasless PQ DAO 0x0113 ML-DSA-65)
    print("\n--- Track 4 State: Gasless PQ DAO ---")
    tgt = CONTRACTS["PQTimelockTarget"][0]
    gov = CONTRACTS["PQRelayedGovernor"][0]
    check("target.governor() == PQRelayedGovernor", dec_addr(eth_call(tgt, "0x0c340a24")).lower() == gov.lower())
    check("target.treasuryFee() == 25", dec_u256(eth_call(tgt, "0xcc32d176")) == 25)
    check("governor.quorum() == 80", dec_u256(eth_call(gov, "0x1703a018")) == 80)
    check("governor.proposalCount() == 1", dec_u256(eth_call(gov, "0xda35c664")) == 1)
    check("hasVoted(1, voter1) == True", dec_u256(eth_call(gov, "0x43859632" + enc_u256(1) + enc_addr(VOTER1))) == 1)
    check("hasVoted(1, voter2) == True", dec_u256(eth_call(gov, "0x43859632" + enc_u256(1) + enc_addr(VOTER2))) == 1)
    p1 = eth_call(gov, "0x013cf08b" + enc_u256(1))
    check("proposal #1 forVotes==100, queued & executed", dec_u256(p1, 3) == 100 and dec_u256(p1, 4) == 0 and dec_u256(p1, 6) == 1 and dec_u256(p1, 7) == 1)
    v1_bal = int(rpc("eth_getBalance", [VOTER1, "latest"]), 16)
    v2_bal = int(rpc("eth_getBalance", [VOTER2, "latest"]), 16)
    check("voter1 & voter2 remain 0 XDC (100% gasless)", v1_bal == 0 and v2_bal == 0, f"v1={v1_bal} v2={v2_bal}")

    # 7. Track 5 On-Chain State (ERC-2981 Royalty Marketplace + BatchDisperse)
    print("\n--- Track 5 State: ERC-2981 + BatchDisperse ---")
    nft = CONTRACTS["ERC2981RoyaltyNFT"][0]
    check("supportsInterface(ERC-2981 0x2a55205a)", dec_u256(eth_call(nft, "0x01ffc9a7" + enc_b4("0x2a55205a"))) == 1)
    check("supportsInterface(ERC-721 0x80ac58cd)", dec_u256(eth_call(nft, "0x01ffc9a7" + enc_b4("0x80ac58cd"))) == 1)
    ri1 = eth_call(nft, "0x2a55205a" + enc_u256(1) + enc_u256(1 * E))
    ri2 = eth_call(nft, "0x2a55205a" + enc_u256(1) + enc_u256(2 * E))
    check("royaltyInfo(1, 1 XDC) == (owner3, 0.05 XDC)", dec_addr(ri1, 0).lower() == OWNER3.lower() and dec_u256(ri1, 1) == 5 * 10**16)
    check("royaltyInfo(1, 2 XDC) == (owner3, 0.10 XDC)", dec_addr(ri2, 0).lower() == OWNER3.lower() and dec_u256(ri2, 1) == 10 * 10**16)
    check("NFT #1 final ownerOf == deployer", dec_addr(eth_call(nft, "0x6352211e" + enc_u256(1))).lower() == DEPLOYER.lower())
    check("BatchDisperse sUSDC bob == 100e18", dec_u256(eth_call(susdc, "0x70a08231" + enc_addr(BOB))) == 100 * E)
    check("BatchDisperse sUSDC owner2 == 200e18", dec_u256(eth_call(susdc, "0x70a08231" + enc_addr(OWNER2))) == 200 * E)
    check("BatchDisperse sUSDC owner3 == 300e18", dec_u256(eth_call(susdc, "0x70a08231" + enc_addr(OWNER3))) == 300 * E)
    check("BatchDisperse sUSDC recipient == 400e18", dec_u256(eth_call(susdc, "0x70a08231" + enc_addr(RECIPIENT))) == 400 * E)

    print(f"\n=== SUMMARY: {passed}/{passed + failed} PASS ({failed} FAIL) ===")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
