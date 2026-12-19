// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

interface IERC20 {
    function balanceOf(address a) external view returns (uint256);
    function transfer(address to, uint256 amount) external returns (bool);
    function approve(address spender, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

interface IERC721 {
    function ownerOf(uint256 tokenId) external view returns (address);
    function transferFrom(address from, address to, uint256 tokenId) external;
}

// ==================== 1. Safe-Compatible PQ Module ====================
interface IModularSafe {
    function execTransactionFromModule(address to, uint256 value, bytes calldata data) external returns (bool);
}

contract ModularSafe {
    address[] public owners;
    mapping(address => bool) public isOwner;
    uint256 public immutable threshold;
    mapping(address => bool) public isModuleEnabled;

    struct Tx {
        address to;
        uint256 value;
        bytes data;
        bool executed;
        uint256 confirmations;
    }
    Tx[] public transactions;
    mapping(uint256 => mapping(address => bool)) public confirmed;

    event Deposit(address indexed sender, uint256 value);
    event SubmitTransaction(uint256 indexed txId, address indexed to, uint256 value);
    event ConfirmTransaction(uint256 indexed txId, address indexed owner);
    event ExecuteTransaction(uint256 indexed txId, address indexed to, uint256 value);
    event EnabledModule(address indexed module);
    event ExecutionFromModuleSuccess(address indexed module, address indexed to, uint256 value);

    error NotOwner();
    error OnlySelf();
    error ModuleNotEnabled();
    error InvalidModule();
    error AlreadyConfirmed();
    error AlreadyExecuted();
    error ThresholdNotMet();
    error ExecutionFailed();

    constructor(address[] memory _owners, uint256 _threshold) {
        require(_owners.length > 0 && _threshold > 0 && _threshold <= _owners.length, "bad config");
        for (uint256 i = 0; i < _owners.length; i++) {
            address o = _owners[i];
            require(o != address(0) && !isOwner[o], "bad owner");
            isOwner[o] = true;
            owners.push(o);
        }
        threshold = _threshold;
    }

    receive() external payable {
        emit Deposit(msg.sender, msg.value);
    }

    function submitTransaction(address to, uint256 value, bytes calldata data) external returns (uint256 txId) {
        if (!isOwner[msg.sender]) revert NotOwner();
        txId = transactions.length;
        transactions.push(Tx({to: to, value: value, data: data, executed: false, confirmations: 1}));
        confirmed[txId][msg.sender] = true;
        emit SubmitTransaction(txId, to, value);
        emit ConfirmTransaction(txId, msg.sender);
    }

    function confirmTransaction(uint256 txId) external {
        if (!isOwner[msg.sender]) revert NotOwner();
        Tx storage t = transactions[txId];
        if (t.executed) revert AlreadyExecuted();
        if (confirmed[txId][msg.sender]) revert AlreadyConfirmed();
        confirmed[txId][msg.sender] = true;
        t.confirmations += 1;
        emit ConfirmTransaction(txId, msg.sender);
    }

    function executeTransaction(uint256 txId) external {
        if (!isOwner[msg.sender]) revert NotOwner();
        Tx storage t = transactions[txId];
        if (t.executed) revert AlreadyExecuted();
        if (t.confirmations < threshold) revert ThresholdNotMet();
        t.executed = true;
        (bool ok, ) = t.to.call{value: t.value}(t.data);
        if (!ok) revert ExecutionFailed();
        emit ExecuteTransaction(txId, t.to, t.value);
    }

    function enableModule(address module) external {
        if (msg.sender != address(this)) revert OnlySelf();
        if (module == address(0) || module == address(this) || isModuleEnabled[module]) revert InvalidModule();
        isModuleEnabled[module] = true;
        emit EnabledModule(module);
    }

    function execTransactionFromModule(address to, uint256 value, bytes calldata data) external returns (bool) {
        if (!isModuleEnabled[msg.sender]) revert ModuleNotEnabled();
        (bool ok, ) = to.call{value: value}(data);
        if (!ok) revert ExecutionFailed();
        emit ExecutionFromModuleSuccess(msg.sender, to, value);
        return true;
    }
}

contract PQSafeModule {
    address public constant MLDSA65 = address(0x0113);
    address public constant SLHDSA128S = address(0x0115);

    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant EXEC_TYPEHASH =
        keccak256("PQSafeExec(address safe,address to,uint256 value,bytes32 dataHash,uint256 nonce)");

    address public immutable safe;
    bytes32 public immutable DOMAIN_SEPARATOR;
    bytes public mlDsaPublicKey;   // 1,952 bytes
    bytes public slhDsaPublicKey;  // 32 bytes
    uint256 public nonce;

    event PQModuleExecuted(uint256 indexed nonce, uint8 indexed alg, address indexed to, uint256 value, bytes32 digest);

    error InvalidNonce(uint256 expected, uint256 got);
    error UnsupportedAlg(uint8 alg);
    error InvalidPQSignature();

    constructor(address _safe, bytes memory _mlPk, bytes memory _slhPk) {
        require(_safe != address(0), "zero safe");
        require(_mlPk.length == 1952, "ml pk len");
        require(_slhPk.length == 32, "slh pk len");
        safe = _safe;
        mlDsaPublicKey = _mlPk;
        slhDsaPublicKey = _slhPk;
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(DOMAIN_TYPEHASH, keccak256("PQSafeModule"), keccak256("1"), block.chainid, address(this))
        );
    }

    function getExecDigest(address to, uint256 value, bytes calldata data, uint256 _nonce) public view returns (bytes32) {
        bytes32 structHash = keccak256(abi.encode(EXEC_TYPEHASH, safe, to, value, keccak256(data), _nonce));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function execWithPQ(
        address to,
        uint256 value,
        bytes calldata data,
        uint256 _nonce,
        uint8 alg,
        bytes calldata signature
    ) external returns (bool) {
        if (_nonce != nonce) revert InvalidNonce(nonce, _nonce);
        bytes32 digest = getExecDigest(to, value, data, _nonce);

        address pc;
        bytes memory input;
        if (alg == 1) {
            if (signature.length != 3309) revert InvalidPQSignature();
            pc = MLDSA65;
            input = bytes.concat(mlDsaPublicKey, signature, digest);
        } else if (alg == 2) {
            if (signature.length != 7856) revert InvalidPQSignature();
            pc = SLHDSA128S;
            input = bytes.concat(slhDsaPublicKey, signature, digest);
        } else {
            revert UnsupportedAlg(alg);
        }

        (bool ok, bytes memory ret) = pc.staticcall(input);
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) revert InvalidPQSignature();

        nonce = _nonce + 1;
        bool execOk = IModularSafe(safe).execTransactionFromModule(to, value, data);
        emit PQModuleExecuted(_nonce, alg, to, value, digest);
        return execOk;
    }
}

// ==================== 2. Gasless PQ Meta-Tx Relayer ====================
contract PQMetaTxRelayer {
    address public constant MLDSA65 = address(0x0113);

    mapping(address => bytes) public mlDsaPublicKeys;
    mapping(address => uint256) public nonces;

    event PQUserRegistered(address indexed pqUser, bytes32 indexed keyHash);
    event MetaTxExecuted(
        address indexed pqUser,
        address indexed relayer,
        address indexed target,
        uint256 nonce,
        bytes32 digest
    );

    error KeyAlreadyRegistered();
    error UnknownPQUser();
    error ExpiredDeadline(uint256 deadline, uint256 nowTs);
    error InvalidNonce(uint256 expected, uint256 got);
    error InvalidPQSignature();
    error TargetCallFailed();

    function registerPQUser(bytes calldata mlPk) external returns (address pqUser) {
        require(mlPk.length == 1952, "ml pk len");
        bytes32 kh = keccak256(mlPk);
        pqUser = address(uint160(uint256(kh)));
        if (mlDsaPublicKeys[pqUser].length != 0) revert KeyAlreadyRegistered();
        mlDsaPublicKeys[pqUser] = mlPk;
        emit PQUserRegistered(pqUser, kh);
    }

    function getMetaTxDigest(
        address pqUser,
        address target,
        bytes calldata data,
        uint256 nonce,
        uint256 deadline,
        address relayer
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(block.chainid, address(this), pqUser, target, keccak256(data), nonce, deadline, relayer)
        );
    }

    function executeMetaTx(
        address pqUser,
        address target,
        bytes calldata data,
        uint256 nonce,
        uint256 deadline,
        bytes calldata signature
    ) external returns (bytes memory result) {
        bytes memory pk = mlDsaPublicKeys[pqUser];
        if (pk.length != 1952) revert UnknownPQUser();
        if (block.timestamp > deadline) revert ExpiredDeadline(deadline, block.timestamp);
        uint256 expected = nonces[pqUser];
        if (nonce != expected) revert InvalidNonce(expected, nonce);
        if (signature.length != 3309) revert InvalidPQSignature();

        bytes32 digest = getMetaTxDigest(pqUser, target, data, nonce, deadline, msg.sender);
        (bool ok, bytes memory ret) = MLDSA65.staticcall(bytes.concat(pk, signature, digest));
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) revert InvalidPQSignature();

        nonces[pqUser] = expected + 1;

        (bool callOk, bytes memory callRet) = target.call(abi.encodePacked(data, pqUser));
        if (!callOk) revert TargetCallFailed();
        emit MetaTxExecuted(pqUser, msg.sender, target, nonce, digest);
        return callRet;
    }
}

contract RelayedCounter {
    address public immutable trustedRelayer;
    mapping(address => uint256) public counts;
    mapping(address => string) public lastNote;

    event CountIncremented(address indexed user, uint256 newCount, string note);

    constructor(address _trustedRelayer) {
        trustedRelayer = _trustedRelayer;
    }

    function _msgSender() internal view returns (address sender) {
        if (msg.sender == trustedRelayer && msg.data.length >= 20) {
            assembly {
                sender := shr(96, calldataload(sub(calldatasize(), 20)))
            }
        } else {
            sender = msg.sender;
        }
    }

    function increment(string calldata note) external returns (uint256 newCount) {
        address user = _msgSender();
        newCount = counts[user] + 1;
        counts[user] = newCount;
        lastNote[user] = note;
        emit CountIncremented(user, newCount, note);
    }
}

// ==================== 3. ERC-3156 Flash Loan ====================
interface IERC3156FlashBorrower {
    function onFlashLoan(
        address initiator,
        address token,
        uint256 amount,
        uint256 fee,
        bytes calldata data
    ) external returns (bytes32);
}

interface IERC3156FlashLender {
    function maxFlashLoan(address token) external view returns (uint256);
    function flashFee(address token, uint256 amount) external view returns (uint256);
    function flashLoan(
        IERC3156FlashBorrower receiver,
        address token,
        uint256 amount,
        bytes calldata data
    ) external returns (bool);
}

contract FlashLender is IERC3156FlashLender {
    bytes32 public constant CALLBACK_SUCCESS = keccak256("ERC3156FlashBorrower.onFlashLoan");
    address public immutable supportedToken;
    uint256 public immutable feeBps; // e.g. 9 = 0.09%

    event FlashLoan(address indexed receiver, address indexed token, uint256 amount, uint256 fee);

    error UnsupportedToken();
    error ExceedsMaxLoan();
    error CallbackFailed();
    error RepaymentFailed();

    constructor(address _token, uint256 _feeBps) {
        supportedToken = _token;
        feeBps = _feeBps;
    }

    function maxFlashLoan(address token) public view returns (uint256) {
        if (token != supportedToken) return 0;
        return IERC20(token).balanceOf(address(this));
    }

    function flashFee(address token, uint256 amount) public view returns (uint256) {
        if (token != supportedToken) revert UnsupportedToken();
        return (amount * feeBps) / 10000;
    }

    function flashLoan(
        IERC3156FlashBorrower receiver,
        address token,
        uint256 amount,
        bytes calldata data
    ) external returns (bool) {
        if (token != supportedToken) revert UnsupportedToken();
        uint256 balBefore = IERC20(token).balanceOf(address(this));
        if (amount > balBefore) revert ExceedsMaxLoan();
        uint256 fee = (amount * feeBps) / 10000;

        require(IERC20(token).transfer(address(receiver), amount), "transfer out failed");
        bytes32 ret = receiver.onFlashLoan(msg.sender, token, amount, fee, data);
        if (ret != CALLBACK_SUCCESS) revert CallbackFailed();

        bool ok = IERC20(token).transferFrom(address(receiver), address(this), amount + fee);
        if (!ok || IERC20(token).balanceOf(address(this)) < balBefore + fee) revert RepaymentFailed();

        emit FlashLoan(address(receiver), token, amount, fee);
        return true;
    }
}

contract FlashBorrower is IERC3156FlashBorrower {
    bytes32 public constant CALLBACK_SUCCESS = keccak256("ERC3156FlashBorrower.onFlashLoan");
    IERC3156FlashLender public immutable lender;
    uint256 public loansCompleted;

    event FlashLoanExecuted(address indexed token, uint256 amount, uint256 fee, bool shouldRepay);

    error UntrustedLender();
    error UntrustedInitiator();

    constructor(address _lender) {
        lender = IERC3156FlashLender(_lender);
    }

    function executeFlashLoan(address token, uint256 amount, bool shouldRepay) external returns (bool) {
        return lender.flashLoan(this, token, amount, abi.encode(shouldRepay));
    }

    function onFlashLoan(
        address initiator,
        address token,
        uint256 amount,
        uint256 fee,
        bytes calldata data
    ) external returns (bytes32) {
        if (msg.sender != address(lender)) revert UntrustedLender();
        if (initiator != address(this)) revert UntrustedInitiator();
        bool shouldRepay = abi.decode(data, (bool));
        if (shouldRepay) {
            IERC20(token).approve(address(lender), amount + fee);
            loansCompleted += 1;
        }
        emit FlashLoanExecuted(token, amount, fee, shouldRepay);
        return CALLBACK_SUCCESS;
    }
}

// ==================== 4. Merkle Airdrop Distributor ====================
contract MerkleDistributor {
    address public immutable token;
    bytes32 public immutable merkleRoot;
    mapping(uint256 => bool) public isClaimed;

    event Claimed(uint256 indexed index, address indexed account, uint256 amount);

    error AlreadyClaimed();
    error InvalidProof();

    constructor(address _token, bytes32 _merkleRoot) {
        token = _token;
        merkleRoot = _merkleRoot;
    }

    function claim(uint256 index, address account, uint256 amount, bytes32[] calldata proof) external {
        if (isClaimed[index]) revert AlreadyClaimed();
        bytes32 node = keccak256(abi.encodePacked(index, account, amount));
        for (uint256 i = 0; i < proof.length; i++) {
            bytes32 p = proof[i];
            if (node <= p) {
                node = keccak256(abi.encodePacked(node, p));
            } else {
                node = keccak256(abi.encodePacked(p, node));
            }
        }
        if (node != merkleRoot) revert InvalidProof();
        isClaimed[index] = true;
        require(IERC20(token).transfer(account, amount), "transfer failed");
        emit Claimed(index, account, amount);
    }
}

// ==================== 5. NFT Dutch Auction ====================
contract NFTDutchAuction {
    struct Auction {
        address seller;
        address nft;
        uint256 tokenId;
        uint256 startPrice;
        uint256 endPrice;
        uint256 startTime;
        uint256 duration;
        bool settled;
    }

    uint256 public nextAuctionId;
    mapping(uint256 => Auction) public auctions;

    event AuctionListed(
        uint256 indexed auctionId,
        address indexed seller,
        address indexed nft,
        uint256 tokenId,
        uint256 startPrice,
        uint256 endPrice,
        uint256 duration
    );
    event AuctionSettled(
        uint256 indexed auctionId,
        address indexed buyer,
        uint256 pricePaid,
        uint256 refunded
    );

    error InvalidParams();
    error AlreadySettled();
    error InsufficientPayment(uint256 required, uint256 sent);
    error TransferFailed();

    function list(
        address nft,
        uint256 tokenId,
        uint256 startPrice,
        uint256 endPrice,
        uint256 duration
    ) external returns (uint256 auctionId) {
        if (startPrice < endPrice || duration == 0) revert InvalidParams();
        IERC721(nft).transferFrom(msg.sender, address(this), tokenId);
        auctionId = nextAuctionId++;
        auctions[auctionId] = Auction({
            seller: msg.sender,
            nft: nft,
            tokenId: tokenId,
            startPrice: startPrice,
            endPrice: endPrice,
            startTime: block.timestamp,
            duration: duration,
            settled: false
        });
        emit AuctionListed(auctionId, msg.sender, nft, tokenId, startPrice, endPrice, duration);
    }

    function currentPrice(uint256 auctionId) public view returns (uint256) {
        Auction memory a = auctions[auctionId];
        require(a.seller != address(0), "no auction");
        uint256 elapsed = block.timestamp > a.startTime ? block.timestamp - a.startTime : 0;
        if (elapsed >= a.duration) return a.endPrice;
        uint256 discount = ((a.startPrice - a.endPrice) * elapsed) / a.duration;
        return a.startPrice - discount;
    }

    function buy(uint256 auctionId) external payable {
        Auction storage a = auctions[auctionId];
        require(a.seller != address(0), "no auction");
        if (a.settled) revert AlreadySettled();
        uint256 price = currentPrice(auctionId);
        if (msg.value < price) revert InsufficientPayment(price, msg.value);

        a.settled = true;
        IERC721(a.nft).transferFrom(address(this), msg.sender, a.tokenId);

        (bool okSeller, ) = a.seller.call{value: price}("");
        if (!okSeller) revert TransferFailed();

        uint256 refund = msg.value - price;
        if (refund > 0) {
            (bool okBuyer, ) = msg.sender.call{value: refund}("");
            if (!okBuyer) revert TransferFailed();
        }

        emit AuctionSettled(auctionId, msg.sender, price, refund);
    }
}
