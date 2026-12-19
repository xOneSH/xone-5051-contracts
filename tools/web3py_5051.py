#!/usr/bin/env python3
"""Live web3.py v8 SDK workflow against https://rpc.xone.sh/5051 (Wave 12).

Reads tokenURI(1) of the Wave 12 PQBatchSVGNFT and decodes its Base64 JSON + SVG,
optionally sends a live mintBatch(sender, 2) write and decodes its events with
process_receipt(), and runs a direct read-only eth_call to the ML-DSA-65 verify
precompile 0x0113 (valid + tampered).

The write step SENDS a transaction and only runs when a signing key is provided
through the environment variable XONE_5051_PRIVATE_KEY. Never hardcode or commit it.

    pip install "web3>=8,<9"
    python3 tools/web3py_5051.py                                   # read-only
    XONE_5051_PRIVATE_KEY=0x... python3 tools/web3py_5051.py        # + live write

Optional environment variables:
    XONE_5051_RPC   RPC URL (default https://rpc.xone.sh/5051)
    WEB3PY_OUT      where to write the JSON result (default ./web3py_results.json)
"""
import base64
import json
import os
from pathlib import Path

import web3
from web3 import Web3
from eth_account import Account

HERE = Path(__file__).resolve().parent
RPC = os.environ.get("XONE_5051_RPC", "https://rpc.xone.sh/5051")
ABI_PATH = HERE / "PQBatchSVGNFT.abi.json"
VECTOR_PATH = HERE / "mldsa65_test_vector_wave12.json"
MANIFEST_PATH = HERE.parent / "deployments" / "wave12.json"
OUT_PATH = Path(os.environ.get("WEB3PY_OUT", "web3py_results.json"))
MLDSA_PRECOMPILE = Web3.to_checksum_address("0x0000000000000000000000000000000000000113")


def main():
    # NOTE: In web3.py v8, passing request_kwargs={"headers": ...} replaces default headers,
    # so "Content-Type": "application/json" MUST be included alongside "User-Agent".
    w3 = Web3(
        Web3.HTTPProvider(
            RPC,
            request_kwargs={
                "headers": {
                    "Content-Type": "application/json",
                    "User-Agent": "xone-wave12-web3py/1.0",
                }
            },
        )
    )
    assert w3.is_connected(), "web3.py failed to connect to 5051"
    chain_id = w3.eth.chain_id
    head = w3.eth.block_number
    assert chain_id == 5051, f"unexpected chain_id={chain_id}"

    manifest = json.load(open(MANIFEST_PATH))
    nft_abi = json.load(open(ABI_PATH))
    nft_addr = Web3.to_checksum_address(manifest["runRecord"]["contracts"]["PQBatchSVGNFT"]["address"])
    nft = w3.eth.contract(address=nft_addr, abi=nft_abi)

    # 1. Read tokenURI(1) and decode base64 JSON + SVG
    uri1 = nft.functions.tokenURI(1).call()
    assert uri1.startswith("data:application/json;base64,")
    meta1 = json.loads(base64.b64decode(uri1.split(",", 1)[1]).decode())
    svg1 = base64.b64decode(meta1["image"].split(",", 1)[1]).decode()
    assert svg1.startswith("<svg ") and svg1.endswith("</svg>")

    out = {
        "web3_version": web3.__version__,
        "rpc": RPC,
        "connected": True,
        "chain_id": chain_id,
        "head_block": head,
        "nft_address": nft_addr,
        "token_uri_1_name": meta1["name"],
        "token_uri_1_svg_len": len(svg1),
    }

    # 2. Optional live web3.py write transaction: mintBatch(sender, 2)
    pk = os.environ.get("XONE_5051_PRIVATE_KEY", "").strip()
    if pk:
        sender = Account.from_key(pk)
        nonce = w3.eth.get_transaction_count(sender.address, "pending")
        gp = max(w3.eth.gas_price, 627_000_000_000)
        supply_before = nft.functions.totalSupply().call()

        tx = nft.functions.mintBatch(sender.address, 2).build_transaction({
            "from": sender.address,
            "chainId": 5051,
            "nonce": nonce,
            "gasPrice": gp,
            "gas": 300_000,
        })
        signed = sender.sign_transaction(tx)
        tx_hash = w3.eth.send_raw_transaction(signed.raw_transaction)
        receipt = w3.eth.wait_for_transaction_receipt(tx_hash, timeout=90)
        assert receipt["status"] == 1, "web3.py mintBatch(2) reverted"

        # Decode emitted events via process_receipt()
        batch_events = nft.events.BatchMinted().process_receipt(receipt)
        consec_events = nft.events.ConsecutiveTransfer().process_receipt(receipt)
        assert len(batch_events) == 1 and len(consec_events) == 1
        ev_batch = dict(batch_events[0]["args"])
        ev_consec = dict(consec_events[0]["args"])
        assert ev_batch["quantity"] == 2 and ev_batch["startTokenId"] == supply_before
        assert ev_consec["fromTokenId"] == supply_before and ev_consec["toTokenId"] == supply_before + 1
        total_supply = nft.functions.totalSupply().call()
        assert total_supply == supply_before + 2

        out.update({
            "mint_batch_2_tx": "0x" + tx_hash.hex() if not tx_hash.hex().startswith("0x") else tx_hash.hex(),
            "mint_batch_2_block": receipt["blockNumber"],
            "mint_batch_2_gasUsed": receipt["gasUsed"],
            "decoded_BatchMinted": {k: (str(v) if not isinstance(v, int) else v) for k, v in ev_batch.items()},
            "decoded_ConsecutiveTransfer": {k: (str(v) if not isinstance(v, int) else v) for k, v in ev_consec.items()},
            "total_supply_after": total_supply,
        })
    else:
        out["write_step"] = "skipped: set XONE_5051_PRIVATE_KEY to send mintBatch(sender, 2)"
        out["total_supply"] = nft.functions.totalSupply().call()

    # 3. Direct 0x0113 ML-DSA-65 precompile eth_call (valid + tampered)
    vec = json.load(open(VECTOR_PATH))
    pk_b = bytes.fromhex(vec["pubkey_hex"][2:])
    sig = bytes.fromhex(vec["sig_hex"][2:])
    dig = bytes.fromhex(vec["digest_hex"][2:])
    bad_sig = bytes([sig[0] ^ 0xFF]) + sig[1:]

    ret_valid = w3.eth.call({"to": MLDSA_PRECOMPILE, "data": "0x" + (pk_b + sig + dig).hex()})
    ret_tampered = w3.eth.call({"to": MLDSA_PRECOMPILE, "data": "0x" + (pk_b + bad_sig + dig).hex()})
    assert int.from_bytes(ret_valid, "big") == 1, f"valid 0x0113 failed: {ret_valid.hex()}"
    assert int.from_bytes(ret_tampered, "big") == 0, f"tampered 0x0113 failed: {ret_tampered.hex()}"
    out["precompile_0x0113_valid"] = "0x" + ret_valid.hex()
    out["precompile_0x0113_tampered"] = "0x" + ret_tampered.hex()

    with open(OUT_PATH, "w") as f:
        json.dump(out, f, indent=2)
    print(json.dumps(out, indent=2))


if __name__ == "__main__":
    main()
