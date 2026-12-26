// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

contract FoundryCounter {
    uint256 public number;
    address public owner;

    event NumberUpdated(address indexed caller, uint256 newNumber);

    constructor(uint256 initial) {
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        number = initial;
        emit NumberUpdated(address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90), initial);
    }

    function setNumber(uint256 newNumber) external {
        number = newNumber;
        emit NumberUpdated(msg.sender, newNumber);
    }

    function increment() external {
        number += 1;
        emit NumberUpdated(msg.sender, number);
    }
}
