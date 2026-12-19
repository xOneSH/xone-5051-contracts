// Live TypeScript SDK workflow against https://rpc.xone.sh/5051 (Wave 11):
// ethers v6 deploy + write + event decode, viem v2 write + event decode,
// and a direct eth_call to the ML-DSA-65 verify precompile 0x0113.
//
// This script SENDS transactions. Set the signing key through an environment
// variable; never hardcode or commit it:
//   export XONE_5051_PRIVATE_KEY=0x...        (a funded 5051 devnet key)
//   npm install && npm run run:5051
//
// Optional environment variables:
//   XONE_5051_RPC          RPC URL (default https://rpc.xone.sh/5051)
//   TS_COUNTER_BYTECODE    creation bytecode (0x...) of TSCounterBox, compiled from
//                          contracts/wave11/Wave11.sol, e.g.
//                          solc 0.8.28 --optimize --optimize-runs 200 --via-ir --evm-version cancun --bin
//   TS_COUNTER_ADDRESS     an existing TSCounterBox to reuse instead of deploying
//   TS_SDK_OUT             where to write the JSON result (default ./ts_sdk_results.json)
//
// Without TS_COUNTER_BYTECODE or TS_COUNTER_ADDRESS the script skips the deploy and
// the write steps and only runs the read-only 0x0113 precompile check.

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { ethers } from "ethers";
import {
  createPublicClient,
  createWalletClient,
  defineChain,
  http,
  concatHex,
  type Address,
  type Hex,
} from "viem";
import { privateKeyToAccount } from "viem/accounts";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const RPC = process.env.XONE_5051_RPC ?? "https://rpc.xone.sh/5051";
const CHAIN_ID = 5051;
const MLDSA65_PRECOMPILE: Address = "0x0000000000000000000000000000000000000113";
const CREATE_EXTRA_GAS = 250_000n; // GAP-02: eth_estimateGas underestimates CREATE on 5051

const xone5051 = defineChain({
  id: CHAIN_ID,
  name: "xOne 5051 Stage 4 PQ Devnet",
  nativeCurrency: { name: "XDC", symbol: "XDC", decimals: 18 },
  rpcUrls: { default: { http: [RPC] } },
});

function loadPrivateKey(): Hex | undefined {
  const raw = process.env.XONE_5051_PRIVATE_KEY?.trim();
  if (!raw) return undefined;
  const hex = (raw.startsWith("0x") ? raw : "0x" + raw) as Hex;
  if (!/^0x[0-9a-fA-F]{64}$/.test(hex)) {
    throw new Error("XONE_5051_PRIVATE_KEY must be a 32-byte hex private key");
  }
  return hex;
}

async function main(): Promise<void> {
  const abi = JSON.parse(fs.readFileSync(path.join(HERE, "TSCounterBox.abi.json"), "utf8")) as any[];
  const vector = JSON.parse(fs.readFileSync(path.join(HERE, "mldsa65_test_vector.json"), "utf8")) as {
    pubkey_hex: Hex;
    sig_hex: Hex;
    digest_hex: Hex;
  };
  const outFile = process.env.TS_SDK_OUT ?? path.join(process.cwd(), "ts_sdk_results.json");

  const provider = new ethers.JsonRpcProvider(RPC, CHAIN_ID, { staticNetwork: true });
  const publicClient = createPublicClient({ chain: xone5051, transport: http(RPC) });
  const chainId = await publicClient.getChainId();
  if (chainId !== CHAIN_ID) throw new Error(`Unexpected chain id ${chainId}, expected ${CHAIN_ID}`);

  const out: Record<string, unknown> = {
    rpc: RPC,
    chain_id: CHAIN_ID,
    nodeVersion: process.version,
    ethersVersion: ethers.version,
  };

  const pkHex = loadPrivateKey();
  const bytecodeEnv = process.env.TS_COUNTER_BYTECODE?.trim();
  const existing = process.env.TS_COUNTER_ADDRESS?.trim();

  if (!pkHex) {
    console.log("[SKIP] XONE_5051_PRIVATE_KEY not set: skipping deploy and write steps (read-only precompile check still runs)");
  } else if (!bytecodeEnv && !existing) {
    console.log("[SKIP] Set TS_COUNTER_BYTECODE (or TS_COUNTER_ADDRESS) to run the ethers v6 / viem v2 write steps");
  } else {
    // --- 1. ethers v6 provider + wallet ---
    const wallet = new ethers.Wallet(pkHex, provider);
    const feeData = await provider.getFeeData();
    const gasPrice = feeData.gasPrice && feeData.gasPrice > 627_000_000_000n ? feeData.gasPrice : 627_000_000_000n;

    let contractAddr: Address;
    let deployBlock: number;
    if (existing) {
      contractAddr = ethers.getAddress(existing) as Address;
      deployBlock = 0;
      console.log(`[OK] reusing TSCounterBox at ${contractAddr}`);
    } else {
      const bytecode = (bytecodeEnv!.startsWith("0x") ? bytecodeEnv! : "0x" + bytecodeEnv!) as Hex;
      const factory = new ethers.ContractFactory(abi, bytecode, wallet);
      const deployTxReq = await factory.getDeployTransaction(100n);
      const estDeployGas = await provider.estimateGas({ from: wallet.address, data: deployTxReq.data });
      const deployTx = await wallet.sendTransaction({
        data: deployTxReq.data,
        gasLimit: estDeployGas + CREATE_EXTRA_GAS,
        gasPrice,
      });
      const deployRc = await deployTx.wait();
      if (!deployRc || deployRc.status !== 1 || !deployRc.contractAddress) {
        throw new Error("TSCounterBox deploy failed");
      }
      contractAddr = ethers.getAddress(deployRc.contractAddress) as Address;
      deployBlock = deployRc.blockNumber;
      const onChainCode = await provider.getCode(contractAddr);
      const runtimeBytes = (onChainCode.length - 2) / 2;
      const estMinusUsedDeploy = estDeployGas - deployRc.gasUsed;
      console.log(`[OK] ethers v6 deploy TSCounterBox addr=${contractAddr} blk=${deployBlock} used=${deployRc.gasUsed} est=${estDeployGas} (est-used=${estMinusUsedDeploy}) runtime=${runtimeBytes}B`);
      out.deploy = {
        name: "TSCounterBox",
        address: contractAddr,
        tx: deployRc.hash,
        block: deployBlock,
        runtimeBytes,
        estGas: Number(estDeployGas),
        gasUsed: Number(deployRc.gasUsed),
        estMinusUsed: Number(estMinusUsedDeploy),
      };
    }

    // --- 2. ethers v6 write + read + event decode ---
    const counterEthers = new ethers.Contract(contractAddr, abi, wallet);
    const before: bigint = await counterEthers.count();
    const estInc1 = await counterEthers.increment.estimateGas(7n, "ethers-v6-wave11");
    const txInc1 = await counterEthers.increment(7n, "ethers-v6-wave11", {
      gasLimit: estInc1 + 80_000n,
      gasPrice,
    });
    const rcInc1 = await txInc1.wait();
    if (!rcInc1 || rcInc1.status !== 1) throw new Error("ethers increment failed");

    const countAfterEthers: bigint = await counterEthers.count();
    if (countAfterEthers !== before + 7n) throw new Error(`Expected ${before + 7n}, got ${countAfterEthers}`);
    const ethersEvents = await counterEthers.queryFilter(counterEthers.filters.Incremented(), rcInc1.blockNumber, rcInc1.blockNumber);
    const ev1 = ethersEvents.find((e) => (e as ethers.EventLog).transactionHash === rcInc1.hash) as ethers.EventLog | undefined;
    if (!ev1) throw new Error("ethers Incremented event not found for tx");
    console.log(`[OK] ethers v6 increment(+7) blk=${rcInc1.blockNumber} tx=${rcInc1.hash.slice(0, 12)}.. used=${rcInc1.gasUsed} count=${countAfterEthers} tag=${ev1.args[3]}`);
    out.ethersWrite = {
      tx: rcInc1.hash,
      block: rcInc1.blockNumber,
      estGas: Number(estInc1),
      gasUsed: Number(rcInc1.gasUsed),
      countAfter: countAfterEthers.toString(),
      decodedTag: String(ev1.args[3]),
      eventsFound: ethersEvents.length,
    };

    // --- 3. viem v2 write + read + event decode ---
    const account = privateKeyToAccount(pkHex);
    const walletClient = createWalletClient({ account, chain: xone5051, transport: http(RPC) });
    const estInc2 = await publicClient.estimateContractGas({
      address: contractAddr,
      abi,
      functionName: "increment",
      args: [11n, "viem-v2-wave11"],
      account,
    });
    const txHashViem = await walletClient.writeContract({
      address: contractAddr,
      abi,
      functionName: "increment",
      args: [11n, "viem-v2-wave11"],
      gas: estInc2 + 80_000n,
      gasPrice,
    });
    const rcViem = await publicClient.waitForTransactionReceipt({ hash: txHashViem });
    if (rcViem.status !== "success") throw new Error("viem increment failed");

    const countAfterViem = (await publicClient.readContract({
      address: contractAddr,
      abi,
      functionName: "count",
    })) as bigint;
    const lastTagViem = (await publicClient.readContract({
      address: contractAddr,
      abi,
      functionName: "lastTag",
    })) as string;
    if (countAfterViem !== countAfterEthers + 11n || lastTagViem !== "viem-v2-wave11") {
      throw new Error(`viem read mismatch: count=${countAfterViem} tag=${lastTagViem}`);
    }
    const viemEvents = await publicClient.getContractEvents({
      address: contractAddr,
      abi,
      eventName: "Incremented",
      fromBlock: BigInt(Math.min(rcInc1.blockNumber, Number(rcViem.blockNumber))),
      toBlock: rcViem.blockNumber,
    });
    console.log(`[OK] viem v2 increment(+11) blk=${rcViem.blockNumber} tx=${txHashViem.slice(0, 12)}.. used=${rcViem.gasUsed} count=${countAfterViem} events=${viemEvents.length}`);
    out.viemWrite = {
      tx: txHashViem,
      block: Number(rcViem.blockNumber),
      estGas: Number(estInc2),
      gasUsed: Number(rcViem.gasUsed),
      countAfter: countAfterViem.toString(),
      lastTag: lastTagViem,
      eventsFound: viemEvents.length,
    };
  }

  // --- 4. Direct TypeScript eth_call to precompile 0x0113 (ML-DSA-65) via viem + ethers ---
  const validPayload = concatHex([vector.pubkey_hex, vector.sig_hex, vector.digest_hex]);
  const firstByte = parseInt(vector.sig_hex.slice(2, 4), 16) ^ 0xff;
  const tamperedSig = ("0x" + firstByte.toString(16).padStart(2, "0") + vector.sig_hex.slice(4)) as Hex;
  const tamperedPayload = concatHex([vector.pubkey_hex, tamperedSig, vector.digest_hex]);

  const viemValid = await publicClient.call({ to: MLDSA65_PRECOMPILE, data: validPayload });
  const viemInvalid = await publicClient.call({ to: MLDSA65_PRECOMPILE, data: tamperedPayload });
  const ethersValid = await provider.call({ to: MLDSA65_PRECOMPILE, data: validPayload });
  const ethersInvalid = await provider.call({ to: MLDSA65_PRECOMPILE, data: tamperedPayload });

  if (BigInt(viemValid.data ?? "0x0") !== 1n || BigInt(ethersValid) !== 1n) {
    throw new Error(`0x0113 valid check failed: viem=${viemValid.data} ethers=${ethersValid}`);
  }
  if (BigInt(viemInvalid.data ?? "0x1") !== 0n || BigInt(ethersInvalid) !== 0n) {
    throw new Error(`0x0113 invalid check failed: viem=${viemInvalid.data} ethers=${ethersInvalid}`);
  }
  console.log("[OK] TypeScript 0x0113 ML-DSA-65 eth_call: viem(valid=1, tampered=0) & ethers(valid=1, tampered=0)");
  out.precompile0113 = {
    payloadBytes: (validPayload.length - 2) / 2,
    viemValid: viemValid.data,
    viemInvalid: viemInvalid.data,
    ethersValid,
    ethersInvalid,
  };

  fs.writeFileSync(outFile, JSON.stringify(out, null, 2));
  console.log("=== Wave 11 TypeScript SDK Workflow Complete ===");
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
