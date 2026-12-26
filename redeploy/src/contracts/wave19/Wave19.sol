// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @dev PQ precompile verification. Input layout: publicKey || signature || message (32-byte digest).
///      0x0113 = VERIFY_MLDSA65 (FIPS 204, pk 1,952 B, sig 3,309 B)
///      0x0115 = VERIFY_SLHDSA_SHA2_128S (FIPS 205, pk 32 B, sig 7,856 B)
library PQVerify {
    address internal constant MLDSA65 = address(0x0113);
    address internal constant SLHDSA128S = address(0x0115);

    function verifyPQ(uint8 scheme, bytes calldata pk, bytes calldata sig, bytes32 digest)
        internal
        view
        returns (bool valid, uint256 precompileGas)
    {
        address pc;
        if (scheme == 1) {
            if (pk.length != 1952 || sig.length != 3309) return (false, 0);
            pc = MLDSA65;
        } else if (scheme == 2) {
            if (pk.length != 32 || sig.length != 7856) return (false, 0);
            pc = SLHDSA128S;
        } else {
            return (false, 0);
        }
        bytes memory payload = bytes.concat(pk, sig, digest);
        uint256 g0 = gasleft();
        (bool ok, bytes memory ret) = pc.staticcall(payload);
        precompileGas = g0 - gasleft();
        valid = ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

/// @title Wave19Token — minimal ERC-20 (18 decimals) for the wallet rotation test
contract Wave19Token {
    string public constant name = "Wave19 Token";
    string public constant symbol = "W19T";
    uint8 public constant decimals = 18;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    constructor(uint256 supply) {
        totalSupply = supply;
        balanceOf[address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90)] = supply;
        emit Transfer(address(0), address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90), supply);
    }

    function transfer(address to, uint256 value) external returns (bool) {
        require(balanceOf[msg.sender] >= value, "balance");
        balanceOf[msg.sender] -= value;
        balanceOf[to] += value;
        emit Transfer(msg.sender, to, value);
        return true;
    }

    function approve(address spender, uint256 value) external returns (bool) {
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) external returns (bool) {
        uint256 a = allowance[from][msg.sender];
        require(a >= value && balanceOf[from] >= value, "allowance/balance");
        if (a != type(uint256).max) allowance[from][msg.sender] = a - value;
        balanceOf[from] -= value;
        balanceOf[to] += value;
        emit Transfer(from, to, value);
        return true;
    }
}

/// @title PQProgrammableWallet — in-place authority rotation ECDSA -> ML-DSA-65 -> SLH-DSA-SHA2-128s
/// @notice The wallet is the account: address, native XDC balance, ERC-20 balance and the remaining
///         spending allowances live in this contract's storage. Rotation only swaps the authority
///         (scheme + key); it never touches balances or allowances. Every spend and every rotation
///         must be authorized by the CURRENT authority (relayed by anyone).
///         scheme: 0 = ECDSA (ecrecover), 1 = ML-DSA-65 (0x0113), 2 = SLH-DSA-SHA2-128s (0x0115).
contract PQProgrammableWallet {
    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant SPEND_TYPEHASH =
        keccak256("Spend(uint8 asset,address to,uint256 amount,uint256 nonce,uint32 epoch)");
    bytes32 public constant ROTATE_TYPEHASH =
        keccak256("Rotate(uint8 newScheme,bytes32 newKeyHash,uint256 nonce,uint32 epoch)");

    uint8 public constant ASSET_NATIVE = 0;
    uint8 public constant ASSET_TOKEN = 1;

    bytes32 public immutable DOMAIN_SEPARATOR;
    Wave19Token public immutable token;

    uint8 public scheme;
    address public ecdsaSigner;
    bytes32 public pqKeyHash; // keccak256(pk) of the active PQ key (EIP-8037 storage hygiene)
    uint32 public epoch;      // incremented on every rotation
    uint256 public nonce;     // incremented on every authorized spend or rotation
    uint256 public nativeAllowanceRemaining;
    uint256 public tokenAllowanceRemaining;

    event Spent(uint256 indexed nonce, uint8 indexed scheme, uint8 asset, address indexed to, uint256 amount,
        uint256 nativeAllowanceRemaining, uint256 tokenAllowanceRemaining, uint256 precompileGas);
    event AuthorityRotated(uint32 indexed epoch, uint8 oldScheme, uint8 newScheme, bytes32 oldAuthority,
        bytes32 newKeyHash, uint256 nativeAllowanceRemaining, uint256 tokenAllowanceRemaining,
        uint256 oldKeyPrecompileGas, uint256 newKeyPrecompileGas);

    error NotCurrentAuthority();
    error BadNewAuthority();
    error AllowanceExceeded(uint256 requested, uint256 remaining);
    error InsufficientBalance();
    error TransferFailed();

    constructor(address _ecdsaSigner, address _token, uint256 _nativeAllowance, uint256 _tokenAllowance) {
        ecdsaSigner = _ecdsaSigner;
        token = Wave19Token(_token);
        nativeAllowanceRemaining = _nativeAllowance;
        tokenAllowanceRemaining = _tokenAllowance;
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(DOMAIN_TYPEHASH, keccak256("PQProgrammableWallet"), keccak256("1"), block.chainid, address(this))
        );
    }

    receive() external payable {}

    function currentAuthority() public view returns (bytes32) {
        return scheme == 0 ? bytes32(uint256(uint160(ecdsaSigner))) : pqKeyHash;
    }

    function spendDigest(uint8 asset, address to, uint256 amount, uint256 _nonce, uint32 _epoch)
        public view returns (bytes32)
    {
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR,
            keccak256(abi.encode(SPEND_TYPEHASH, asset, to, amount, _nonce, _epoch))));
    }

    function rotateDigest(uint8 newScheme, bytes32 newKeyHash, uint256 _nonce, uint32 _epoch)
        public view returns (bytes32)
    {
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR,
            keccak256(abi.encode(ROTATE_TYPEHASH, newScheme, newKeyHash, _nonce, _epoch))));
    }

    /// @dev Verifies `auth` (65-byte ECDSA sig for scheme 0; `pk` for PQ schemes) against digest under `s`.
    function _check(uint8 s, bytes32 keyHash, bytes calldata pk, bytes calldata auth, bytes32 digest)
        internal view returns (bool ok, uint256 pg)
    {
        if (s == 0) {
            if (auth.length != 65) return (false, 0);
            bytes32 r = bytes32(auth[0:32]);
            bytes32 sv = bytes32(auth[32:64]);
            uint8 v = uint8(auth[64]);
            if (v < 27) v += 27;
            address rec = ecrecover(digest, v, r, sv);
            return (rec != address(0) && rec == address(uint160(uint256(keyHash))), 0);
        }
        if (keccak256(pk) != keyHash) return (false, 0);
        return PQVerify.verifyPQ(s, pk, auth, digest);
    }

    function spendNative(address payable to, uint256 amount, bytes calldata pk, bytes calldata auth) external {
        _spend(ASSET_NATIVE, to, amount, pk, auth);
    }

    function spendToken(address to, uint256 amount, bytes calldata pk, bytes calldata auth) external {
        _spend(ASSET_TOKEN, to, amount, pk, auth);
    }

    function _spend(uint8 asset, address to, uint256 amount, bytes calldata pk, bytes calldata auth) internal {
        uint256 n = nonce;
        bytes32 digest = spendDigest(asset, to, amount, n, epoch);
        (bool ok, uint256 pg) = _check(scheme, currentAuthority(), pk, auth, digest);
        if (!ok) revert NotCurrentAuthority();
        if (asset == ASSET_NATIVE) {
            if (amount > nativeAllowanceRemaining) revert AllowanceExceeded(amount, nativeAllowanceRemaining);
            if (amount > address(this).balance) revert InsufficientBalance();
            nativeAllowanceRemaining -= amount;
            (bool sent, ) = to.call{value: amount}("");
            if (!sent) revert TransferFailed();
        } else {
            if (amount > tokenAllowanceRemaining) revert AllowanceExceeded(amount, tokenAllowanceRemaining);
            if (amount > token.balanceOf(address(this))) revert InsufficientBalance();
            tokenAllowanceRemaining -= amount;
            if (!token.transfer(to, amount)) revert TransferFailed();
        }
        nonce = n + 1;
        emit Spent(n, scheme, asset, to, amount, nativeAllowanceRemaining, tokenAllowanceRemaining, pg);
    }

    /// @notice In-place rotation. `authOld` = current authority's signature; `authNew` = new PQ key's
    ///         proof-of-possession signature. Both sign rotateDigest(newScheme, keccak256(newPk), nonce, epoch).
    ///         Balances and remaining allowances are NOT modified.
    function rotate(
        uint8 newScheme,
        bytes calldata newPk,
        bytes calldata oldPk,
        bytes calldata authOld,
        bytes calldata authNew
    ) external {
        if (newScheme != 1 && newScheme != 2) revert BadNewAuthority();
        if (newScheme == 1 ? newPk.length != 1952 : newPk.length != 32) revert BadNewAuthority();
        bytes32 newKeyHash = keccak256(newPk);
        uint256 n = nonce;
        bytes32 digest = rotateDigest(newScheme, newKeyHash, n, epoch);
        uint8 oldScheme = scheme;
        bytes32 oldAuth = currentAuthority();
        (bool okOld, uint256 pgOld) = _check(oldScheme, oldAuth, oldPk, authOld, digest);
        if (!okOld) revert NotCurrentAuthority();
        (bool okNew, uint256 pgNew) = PQVerify.verifyPQ(newScheme, newPk, authNew, digest);
        if (!okNew) revert BadNewAuthority();
        scheme = newScheme;
        pqKeyHash = newKeyHash;
        epoch += 1;
        nonce = n + 1;
        emit AuthorityRotated(epoch, oldScheme, newScheme, oldAuth, newKeyHash,
            nativeAllowanceRemaining, tokenAllowanceRemaining, pgOld, pgNew);
    }
}

/// @title PQ3of5Multisig — single-transaction 3-of-5 ML-DSA-65 (0x0113) multisig with optional
///        4-byte (uint32) on-chain public-key registry.
contract PQ3of5Multisig {
    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant EXEC_TYPEHASH = keccak256("Execute(address to,uint256 value,uint256 nonce)");

    bytes32 public immutable DOMAIN_SEPARATOR;
    uint256 public constant THRESHOLD = 3;
    bytes32[5] public signerKeyHash;
    mapping(uint32 => bytes) internal registered;
    mapping(uint32 => bool) public isRegistered;
    uint256 public nonce;

    event PubkeyRegistered(uint32 indexed id, bytes32 keyHash, uint256 length);
    event Executed(uint256 indexed nonce, address indexed to, uint256 value, bool indexed indexed_, uint256 calldataLen,
        uint256 precompileGasTotal);

    error BadSignerId();
    error DuplicateOrUnorderedSigner();
    error UnderThreshold();
    error KeyHashMismatch();
    error NotRegistered();
    error AlreadyRegistered();
    error InvalidPQSignature(uint8 signerId);
    error TransferFailed();

    constructor(bytes32[5] memory hashes) {
        for (uint256 i = 0; i < 5; i++) signerKeyHash[i] = hashes[i];
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(DOMAIN_TYPEHASH, keccak256("PQ3of5Multisig"), keccak256("1"), block.chainid, address(this))
        );
    }

    receive() external payable {}

    function execDigest(address to, uint256 value, uint256 _nonce) public view returns (bytes32) {
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR,
            keccak256(abi.encode(EXEC_TYPEHASH, to, value, _nonce))));
    }

    function registeredPubkey(uint32 id) external view returns (bytes memory) {
        return registered[id];
    }

    function registeredPubkeyLength(uint32 id) external view returns (uint256) {
        return registered[id].length;
    }

    function _verify(bytes memory pk, bytes calldata sig, bytes32 digest) internal view returns (bool ok, uint256 pg) {
        if (pk.length != 1952 || sig.length != 3309) return (false, 0);
        bytes memory payload = bytes.concat(pk, sig, digest);
        uint256 g0 = gasleft();
        (bool success, bytes memory ret) = address(0x0113).staticcall(payload);
        pg = g0 - gasleft();
        ok = success && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function _checkIds(uint256[] memory ids) internal pure {
        if (ids.length < THRESHOLD) revert UnderThreshold();
        for (uint256 i = 0; i < ids.length; i++) {
            if (ids[i] >= 5) revert BadSignerId();
            if (i > 0 && ids[i] <= ids[i - 1]) revert DuplicateOrUnorderedSigner();
        }
    }

    function _payout(address payable to, uint256 value, bool indexed_, uint256 pgTotal) internal {
        if (value > address(this).balance) revert TransferFailed();
        uint256 n = nonce;
        nonce = n + 1;
        (bool sent, ) = to.call{value: value}("");
        if (!sent) revert TransferFailed();
        emit Executed(n, to, value, indexed_, msg.data.length, pgTotal);
    }

    /// @notice 3-of-5 with inline public keys: 3 x 1,952 B pk + 3 x 3,309 B sig in calldata.
    function executeInline(
        address payable to,
        uint256 value,
        uint8[] calldata signerIds,
        bytes[] calldata pubkeys,
        bytes[] calldata sigs
    ) external {
        if (signerIds.length != pubkeys.length || signerIds.length != sigs.length) revert UnderThreshold();
        uint256[] memory ids = new uint256[](signerIds.length);
        for (uint256 i = 0; i < signerIds.length; i++) ids[i] = signerIds[i];
        _checkIds(ids);
        bytes32 digest = execDigest(to, value, nonce);
        uint256 pgTotal;
        for (uint256 i = 0; i < ids.length; i++) {
            if (keccak256(pubkeys[i]) != signerKeyHash[ids[i]]) revert KeyHashMismatch();
            (bool ok, uint256 pg) = _verify(pubkeys[i], sigs[i], digest);
            pgTotal += pg;
            if (!ok) revert InvalidPQSignature(uint8(ids[i]));
        }
        _payout(to, value, false, pgTotal);
    }

    /// @notice Store a 1,952 B ML-DSA-65 public key once under its 4-byte signer id.
    function registerPubkey(uint32 id, bytes calldata pubkey) external {
        if (id >= 5) revert BadSignerId();
        if (isRegistered[id]) revert AlreadyRegistered();
        if (pubkey.length != 1952 || keccak256(pubkey) != signerKeyHash[id]) revert KeyHashMismatch();
        registered[id] = pubkey;
        isRegistered[id] = true;
        emit PubkeyRegistered(id, signerKeyHash[id], pubkey.length);
    }

    /// @notice 3-of-5 with registered public keys: 3 x uint32 ids + 3 x 3,309 B sig in calldata.
    function executeIndexed(
        address payable to,
        uint256 value,
        uint32[] calldata regIds,
        bytes[] calldata sigs
    ) external {
        if (regIds.length != sigs.length) revert UnderThreshold();
        uint256[] memory ids = new uint256[](regIds.length);
        for (uint256 i = 0; i < regIds.length; i++) ids[i] = regIds[i];
        _checkIds(ids);
        bytes32 digest = execDigest(to, value, nonce);
        uint256 pgTotal;
        for (uint256 i = 0; i < ids.length; i++) {
            uint32 id = uint32(ids[i]);
            if (!isRegistered[id]) revert NotRegistered();
            (bool ok, uint256 pg) = _verify(registered[id], sigs[i], digest);
            pgTotal += pg;
            if (!ok) revert InvalidPQSignature(uint8(id));
        }
        _payout(to, value, true, pgTotal);
    }
}
