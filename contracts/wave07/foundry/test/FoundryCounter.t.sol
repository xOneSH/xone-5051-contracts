// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "../src/FoundryCounter.sol";

interface IDiamondCheck {
    function getCount() external view returns (uint256);
    function version() external view returns (uint256);
    function mulAdd(uint256 a, uint256 b, uint256 c) external pure returns (uint256);
}

interface IXPQPCheck {
    function symbol() external view returns (string memory);
    function pqNonces(address owner) external view returns (uint256);
}

contract FoundryCounterTest {
    FoundryCounter public counter;

    function setUp() public {
        counter = new FoundryCounter(42);
    }

    function testIncrement() public {
        counter.increment();
        require(counter.number() == 43, "expected 43");
    }

    function testSetNumber() public {
        counter.setNumber(5051);
        require(counter.number() == 5051, "expected 5051");
    }

    function testForkReadsWave7Contracts() public view {
        if (block.chainid != 5051) return;
        IDiamondCheck dia = IDiamondCheck(0xAbccd878778cF877da77BB1c6e505Cc4223E9c84);
        require(dia.getCount() == 12, "diamond count mismatch");
        require(dia.version() == 2, "diamond version mismatch");
        require(dia.mulAdd(7, 6, 42) == 84, "diamond mulAdd mismatch");

        IXPQPCheck tok = IXPQPCheck(0x180B2C803483e0BF832d17C17a10347ec559D41D);
        require(keccak256(bytes(tok.symbol())) == keccak256(bytes("XPQP")), "symbol mismatch");
        require(tok.pqNonces(0xCa69057aB974c775899F52D66682b386F2bBA7A3) >= 1, "pqNonce mismatch");
    }
}
