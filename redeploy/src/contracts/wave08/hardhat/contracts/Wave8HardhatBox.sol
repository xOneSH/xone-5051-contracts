// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

contract Wave8HardhatBox {
    uint256 public value;
    string public tag;
    uint256 public writeCount;
    address public lastWriter;

    event ValueUpdated(address indexed writer, uint256 indexed seq, uint256 oldValue, uint256 newValue, string tag);

    constructor(uint256 initialValue, string memory initialTag) {
        value = initialValue;
        tag = initialTag;
        lastWriter = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        emit ValueUpdated(address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90), 0, 0, initialValue, initialTag);
    }

    function setValue(uint256 newValue, string calldata newTag) external {
        uint256 old = value;
        value = newValue;
        tag = newTag;
        writeCount += 1;
        lastWriter = msg.sender;
        emit ValueUpdated(msg.sender, writeCount, old, newValue, newTag);
    }
}
