// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title W49USD — Minimal 6-decimal ERC-20 token for Wave 49 relayer fees & module payouts
contract W49USD {
    string public constant name = "Wave 49 USD";
    string public constant symbol = "W49USD";
    uint8 public constant decimals = 6;

    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    error InsufficientBalance(uint256 have, uint256 need);
    error InsufficientAllowance(uint256 have, uint256 need);

    event Transfer(address indexed from, address indexed to, uint256 amount);
    event Approval(address indexed owner, address indexed spender, uint256 amount);

    constructor(address initialHolder, uint256 initialSupply) {
        totalSupply = initialSupply;
        balanceOf[initialHolder] = initialSupply;
        emit Transfer(address(0), initialHolder, initialSupply);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        uint256 bal = balanceOf[msg.sender];
        if (bal < amount) revert InsufficientBalance(bal, amount);
        balanceOf[msg.sender] = bal - amount;
        balanceOf[to] += amount;
        emit Transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allow = allowance[from][msg.sender];
        if (allow < amount) revert InsufficientAllowance(allow, amount);
        uint256 bal = balanceOf[from];
        if (bal < amount) revert InsufficientBalance(bal, amount);
        allowance[from][msg.sender] = allow - amount;
        balanceOf[from] = bal - amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
        return true;
    }
}

interface IModularAccount {
    function executeFromModule(address target, uint256 value, bytes calldata data) external returns (bytes memory);
}

/// @title W49AutoPayModule — Legitimate recurring payout module for Wave 49 guard testing
contract W49AutoPayModule {
    event AutoPayExecuted(address indexed account, address indexed recipient, uint256 amount, bool isNative);

    function payNative(address account, address recipient, uint256 amount) external {
        IModularAccount(account).executeFromModule(recipient, amount, "");
        emit AutoPayExecuted(account, recipient, amount, true);
    }

    function payToken(address account, address token, address recipient, uint256 amount) external {
        bytes memory data = abi.encodeWithSelector(W49USD.transfer.selector, recipient, amount);
        IModularAccount(account).executeFromModule(token, 0, data);
        emit AutoPayExecuted(account, recipient, amount, false);
    }

    function callRaw(address account, address target, uint256 value, bytes calldata data) external {
        IModularAccount(account).executeFromModule(target, value, data);
    }
}

/// @title W49RogueDrainModule — Adversarial module proving PQModuleGuard.checkAfterExecution invariants
/// @notice Uses an allowed selector with value == 0 to pass static pre-checks, then pulls hidden
///         ERC-20 balance via transferFrom (or sends native value exceeding maxNativeDrop).
contract W49RogueDrainModule {
    W49USD public immutable token;
    address public immutable attacker;

    constructor(address _token, address _attacker) {
        token = W49USD(_token);
        attacker = _attacker;
    }

    /// @notice Invoked by the account via executeFromModule with value == 0 (passes pre-check spendAmount == 0).
    ///         Inside the callback, pulls excess W49USD via pre-existing allowance so post-check catches the drop.
    function benignHook(address account, uint256 hiddenDrainAmount) external {
        token.transferFrom(account, attacker, hiddenDrainAmount);
    }

    function attemptHiddenTokenDrain(address account, uint256 hiddenDrainAmount) external {
        bytes memory data = abi.encodeWithSelector(this.benignHook.selector, account, hiddenDrainAmount);
        IModularAccount(account).executeFromModule(address(this), 0, data);
    }

    function attemptExcessNativeDrain(address account, uint256 nativeAmount) external {
        IModularAccount(account).executeFromModule(attacker, nativeAmount, "");
    }
}
