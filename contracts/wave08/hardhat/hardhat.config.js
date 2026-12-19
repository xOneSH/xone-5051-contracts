// Example Hardhat configuration for xOne 5051 (Stage 4 Pure PQ devnet)
// Verified December 19, 2026 against https://rpc.xone.sh/5051
module.exports = {
  solidity: {
    version: "0.8.28",
    settings: {
      evmVersion: "cancun", // Enables EIP-1153 (TSTORE/TLOAD) and EIP-5656 (MCOPY)
      viaIR: true,
      optimizer: { enabled: true, runs: 200 },
    },
  },
  networks: {
    xone5051: {
      url: "https://rpc.xone.sh/5051",
      chainId: 5051,
      // 5051 runs ~625 gwei baseFee and a 50 XDC --rpc.txfeecap.
      // While GAP-02 (eth_estimateGas CREATE underestimation) is pending rollout,
      // add +250,000 gas to estimated gasLimit on contract deployments.
      httpHeaders: {
        "User-Agent": "xone-hardhat-client/1.0",
      },
    },
  },
};
