// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

library PQVerify {
    address internal constant MLDSA65 = address(0x0113);
    address internal constant SLHDSA128S = address(0x0115);

    function verify(
        uint8 scheme,
        bytes32 expectedKeyHash,
        bytes calldata pk,
        bytes calldata sig,
        bytes32 digest
    ) internal view returns (bool valid, uint256 precompileGas) {
        if (keccak256(pk) != expectedKeyHash) return (false, 0);
        if (scheme == 0) {
            if (pk.length != 1952 || sig.length != 3309) return (false, 0);
            bytes memory payload = bytes.concat(pk, sig, digest);
            uint256 g0 = gasleft();
            (bool ok, bytes memory ret) = MLDSA65.staticcall(payload);
            uint256 g1 = gasleft();
            precompileGas = g0 > g1 ? g0 - g1 : 0;
            valid = ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
        } else if (scheme == 1) {
            if (pk.length != 32 || sig.length != 7856) return (false, 0);
            bytes memory payload = bytes.concat(pk, sig, digest);
            uint256 g0 = gasleft();
            (bool ok, bytes memory ret) = SLHDSA128S.staticcall(payload);
            uint256 g1 = gasleft();
            precompileGas = g0 > g1 ? g0 - g1 : 0;
            valid = ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
        } else {
            return (false, 0);
        }
    }
}

/// @title Track 1: Keyless Native-XDC Post-Quantum Vault (0x0113 ML-DSA-65 + 0x0115 SLH-DSA-SHA2-128s)
contract KeylessPQVault {
    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant WITHDRAW_TYPEHASH =
        keccak256("VaultWithdraw(address to,uint256 amount,uint256 nonce)");

    bytes32 public immutable DOMAIN_SEPARATOR;
    bytes32 public immutable mlDsaKeyHash;
    bytes32 public immutable slhDsaKeyHash;
    uint256 public nonce;

    event VaultFunded(address indexed sender, uint256 amount);
    event VaultWithdrawn(
        uint256 indexed withdrawNonce,
        uint8 indexed scheme,
        address indexed to,
        uint256 amount,
        uint256 precompileGas
    );

    error InvalidConfig();
    error InvalidPQSignature(uint8 scheme);
    error InsufficientBalance();
    error NativeTransferFailed();

    constructor(bytes32 _mlDsaKeyHash, bytes32 _slhDsaKeyHash) {
        if (_mlDsaKeyHash == bytes32(0) || _slhDsaKeyHash == bytes32(0)) revert InvalidConfig();
        mlDsaKeyHash = _mlDsaKeyHash;
        slhDsaKeyHash = _slhDsaKeyHash;
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(
                DOMAIN_TYPEHASH,
                keccak256("KeylessPQVault"),
                keccak256("1"),
                block.chainid,
                address(this)
            )
        );
    }

    receive() external payable {
        emit VaultFunded(msg.sender, msg.value);
    }

    function withdrawDigest(address to, uint256 amount, uint256 _nonce) public view returns (bytes32) {
        bytes32 structHash = keccak256(abi.encode(WITHDRAW_TYPEHASH, to, amount, _nonce));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function withdraw(
        uint8 scheme,
        address payable to,
        uint256 amount,
        bytes calldata pk,
        bytes calldata sig
    ) external {
        if (address(this).balance < amount) revert InsufficientBalance();
        bytes32 keyHash = scheme == 0 ? mlDsaKeyHash : slhDsaKeyHash;
        uint256 curNonce = nonce;
        bytes32 digest = withdrawDigest(to, amount, curNonce);
        (bool valid, uint256 precompileGas) = PQVerify.verify(scheme, keyHash, pk, sig, digest);
        if (!valid) revert InvalidPQSignature(scheme);
        nonce = curNonce + 1;
        (bool sent, ) = to.call{value: amount}("");
        if (!sent) revert NativeTransferFailed();
        emit VaultWithdrawn(curNonce, scheme, to, amount, precompileGas);
    }
}

/// @title Track 2a: Minimal ERC-20 minted by PQTokenLaunchpad
contract LaunchpadERC20 {
    string public name;
    string public symbol;
    uint8 public constant decimals = 18;
    address public immutable launchpad;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error OnlyLaunchpad();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor(string memory _name, string memory _symbol, address _launchpad) {
        name = _name;
        symbol = _symbol;
        launchpad = _launchpad;
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != launchpad) revert OnlyLaunchpad();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        if (balanceOf[msg.sender] < amount) revert InsufficientBalance();
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        emit Transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        if (balanceOf[from] < amount) revert InsufficientBalance();
        if (allowed != type(uint256).max) allowance[from][msg.sender] = allowed - amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
        return true;
    }
}

/// @title Track 2b: Crypto-Agile PQ Token Launchpad + Keyless Creator Fee Vault
contract PQTokenLaunchpad {
    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant CLAIM_TYPEHASH =
        keccak256("ClaimCreatorFees(uint256 tokenId,address to,uint256 amount,uint256 nonce)");

    bytes32 public immutable DOMAIN_SEPARATOR;
    uint256 public tokenCount;

    struct Launch {
        address token;
        uint8 creatorScheme; // 0 = ML-DSA-65 (0x0113), 1 = SLH-DSA-SHA2-128s (0x0115)
        bytes32 creatorKeyHash;
        uint16 feeBps;
        uint256 totalRaised;
        uint256 accruedFees;
        uint256 claimNonce;
    }

    mapping(uint256 => Launch) public launches;

    event TokenLaunched(
        uint256 indexed tokenId,
        address indexed token,
        uint8 creatorScheme,
        bytes32 creatorKeyHash,
        uint16 feeBps
    );
    event TokensPurchased(
        uint256 indexed tokenId,
        address indexed buyer,
        uint256 xdcIn,
        uint256 creatorFee,
        uint256 tokensOut
    );
    event CreatorFeesClaimed(
        uint256 indexed tokenId,
        uint8 indexed scheme,
        address indexed to,
        uint256 amount,
        uint256 claimNonce,
        uint256 precompileGas
    );

    error InvalidConfig();
    error UnknownToken();
    error ZeroAmount();
    error InsufficientFees();
    error InvalidPQSignature(uint8 scheme);
    error NativeTransferFailed();

    constructor() {
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(
                DOMAIN_TYPEHASH,
                keccak256("PQTokenLaunchpad"),
                keccak256("1"),
                block.chainid,
                address(this)
            )
        );
    }

    function launchToken(
        string calldata name,
        string calldata symbol,
        uint8 creatorScheme,
        bytes32 creatorKeyHash,
        uint16 feeBps
    ) external returns (uint256 tokenId, address tokenAddr) {
        if (creatorScheme > 1 || creatorKeyHash == bytes32(0) || feeBps == 0 || feeBps > 1000) {
            revert InvalidConfig();
        }
        tokenId = ++tokenCount;
        LaunchpadERC20 tok = new LaunchpadERC20(name, symbol, address(this));
        tokenAddr = address(tok);
        launches[tokenId] = Launch({
            token: tokenAddr,
            creatorScheme: creatorScheme,
            creatorKeyHash: creatorKeyHash,
            feeBps: feeBps,
            totalRaised: 0,
            accruedFees: 0,
            claimNonce: 0
        });
        emit TokenLaunched(tokenId, tokenAddr, creatorScheme, creatorKeyHash, feeBps);
    }

    function buy(uint256 tokenId) external payable returns (uint256 tokensOut) {
        Launch storage L = launches[tokenId];
        if (L.token == address(0)) revert UnknownToken();
        if (msg.value == 0) revert ZeroAmount();
        uint256 fee = (msg.value * L.feeBps) / 10_000;
        uint256 net = msg.value - fee;
        tokensOut = net * 1000;
        L.totalRaised += net;
        L.accruedFees += fee;
        LaunchpadERC20(L.token).mint(msg.sender, tokensOut);
        emit TokensPurchased(tokenId, msg.sender, msg.value, fee, tokensOut);
    }

    function claimDigest(uint256 tokenId, address to, uint256 amount, uint256 _nonce) public view returns (bytes32) {
        bytes32 structHash = keccak256(abi.encode(CLAIM_TYPEHASH, tokenId, to, amount, _nonce));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function claimCreatorFees(
        uint256 tokenId,
        address payable to,
        uint256 amount,
        bytes calldata pk,
        bytes calldata sig
    ) external {
        Launch storage L = launches[tokenId];
        if (L.token == address(0)) revert UnknownToken();
        if (amount == 0 || L.accruedFees < amount) revert InsufficientFees();
        uint256 curNonce = L.claimNonce;
        bytes32 digest = claimDigest(tokenId, to, amount, curNonce);
        (bool valid, uint256 precompileGas) = PQVerify.verify(L.creatorScheme, L.creatorKeyHash, pk, sig, digest);
        if (!valid) revert InvalidPQSignature(L.creatorScheme);
        L.accruedFees -= amount;
        L.claimNonce = curNonce + 1;
        (bool sent, ) = to.call{value: amount}("");
        if (!sent) revert NativeTransferFailed();
        emit CreatorFeesClaimed(tokenId, L.creatorScheme, to, amount, curNonce, precompileGas);
    }
}

/// @title Track 3: PQ-Vouched ERC-721 + ERC-2981 QNFT Collection (0x0113 ML-DSA-65)
contract PQQNFTCollection {
    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant MINT_TYPEHASH =
        keccak256("QNFTMintVoucher(address to,uint256 tokenId,uint256 price,uint256 voucherNonce)");
    bytes32 public constant PROCEEDS_TYPEHASH =
        keccak256("QNFTWithdrawProceeds(address to,uint256 amount,uint256 nonce)");

    bytes32 public immutable DOMAIN_SEPARATOR;
    bytes32 public immutable creatorMlKeyHash;
    string public name;
    string public symbol;
    address public immutable royaltyReceiver;
    uint96 public immutable royaltyBps;

    uint256 public totalSupply;
    uint256 public proceeds;
    uint256 public withdrawNonce;

    mapping(uint256 => address) public ownerOf;
    mapping(address => uint256) public balanceOf;
    mapping(uint256 => address) public getApproved;
    mapping(uint256 => bool) public usedVoucher;

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);
    event Approval(address indexed owner, address indexed approved, uint256 indexed tokenId);
    event QNFTMinted(address indexed to, uint256 indexed tokenId, uint256 price, uint256 voucherNonce, uint256 precompileGas);
    event ProceedsWithdrawn(uint256 indexed nonce, address indexed to, uint256 amount, uint256 precompileGas);

    error InvalidConfig();
    error InvalidPayment();
    error VoucherAlreadyUsed();
    error AlreadyMinted();
    error InvalidPQSignature();
    error NotAuthorized();
    error InsufficientProceeds();
    error NativeTransferFailed();

    constructor(
        string memory _name,
        string memory _symbol,
        bytes32 _creatorMlKeyHash,
        address _royaltyReceiver,
        uint96 _royaltyBps
    ) {
        if (_creatorMlKeyHash == bytes32(0) || _royaltyReceiver == address(0) || _royaltyBps > 1000) {
            revert InvalidConfig();
        }
        name = _name;
        symbol = _symbol;
        creatorMlKeyHash = _creatorMlKeyHash;
        royaltyReceiver = _royaltyReceiver;
        royaltyBps = _royaltyBps;
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(
                DOMAIN_TYPEHASH,
                keccak256("PQQNFTCollection"),
                keccak256("1"),
                block.chainid,
                address(this)
            )
        );
    }

    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return interfaceId == 0x01ffc9a7 // ERC-165
            || interfaceId == 0x80ac58cd // ERC-721
            || interfaceId == 0x2a55205a; // ERC-2981
    }

    function royaltyInfo(uint256, uint256 salePrice) external view returns (address, uint256) {
        return (royaltyReceiver, (salePrice * royaltyBps) / 10_000);
    }

    function mintDigest(address to, uint256 tokenId, uint256 price, uint256 voucherNonce) public view returns (bytes32) {
        bytes32 structHash = keccak256(abi.encode(MINT_TYPEHASH, to, tokenId, price, voucherNonce));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function withdrawDigest(address to, uint256 amount, uint256 _nonce) public view returns (bytes32) {
        bytes32 structHash = keccak256(abi.encode(PROCEEDS_TYPEHASH, to, amount, _nonce));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function mintWithPQVoucher(
        address to,
        uint256 tokenId,
        uint256 price,
        uint256 voucherNonce,
        bytes calldata pk,
        bytes calldata sig
    ) external payable {
        if (msg.value != price) revert InvalidPayment();
        if (usedVoucher[voucherNonce]) revert VoucherAlreadyUsed();
        if (ownerOf[tokenId] != address(0)) revert AlreadyMinted();
        bytes32 digest = mintDigest(to, tokenId, price, voucherNonce);
        (bool valid, uint256 precompileGas) = PQVerify.verify(0, creatorMlKeyHash, pk, sig, digest);
        if (!valid) revert InvalidPQSignature();
        usedVoucher[voucherNonce] = true;
        ownerOf[tokenId] = to;
        balanceOf[to] += 1;
        totalSupply += 1;
        proceeds += msg.value;
        emit Transfer(address(0), to, tokenId);
        emit QNFTMinted(to, tokenId, price, voucherNonce, precompileGas);
    }

    function approve(address spender, uint256 tokenId) external {
        if (ownerOf[tokenId] != msg.sender) revert NotAuthorized();
        getApproved[tokenId] = spender;
        emit Approval(msg.sender, spender, tokenId);
    }

    function transferFrom(address from, address to, uint256 tokenId) external {
        if (ownerOf[tokenId] != from) revert NotAuthorized();
        if (msg.sender != from && getApproved[tokenId] != msg.sender) revert NotAuthorized();
        getApproved[tokenId] = address(0);
        ownerOf[tokenId] = to;
        balanceOf[from] -= 1;
        balanceOf[to] += 1;
        emit Transfer(from, to, tokenId);
    }

    function withdrawProceeds(
        address payable to,
        uint256 amount,
        bytes calldata pk,
        bytes calldata sig
    ) external {
        if (amount == 0 || proceeds < amount) revert InsufficientProceeds();
        uint256 curNonce = withdrawNonce;
        bytes32 digest = withdrawDigest(to, amount, curNonce);
        (bool valid, uint256 precompileGas) = PQVerify.verify(0, creatorMlKeyHash, pk, sig, digest);
        if (!valid) revert InvalidPQSignature();
        proceeds -= amount;
        withdrawNonce = curNonce + 1;
        (bool sent, ) = to.call{value: amount}("");
        if (!sent) revert NativeTransferFailed();
        emit ProceedsWithdrawn(curNonce, to, amount, precompileGas);
    }
}
