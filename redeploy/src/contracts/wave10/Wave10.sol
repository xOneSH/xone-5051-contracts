// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// ============================================================================
// Shared Minimal ERC-20 (used by StableSwap sUSDC/sUSDT & BatchDisperse)
// ============================================================================
interface IERC20 {
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function approve(address spender, uint256 amount) external returns (bool);
}

contract Wave10ERC20 {
    string public name;
    string public symbol;
    uint8 public constant decimals = 18;
    uint256 public totalSupply;
    address public immutable owner;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error OnlyOwner();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor(string memory _name, string memory _symbol) {
        name = _name;
        symbol = _symbol;
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != owner) revert OnlyOwner();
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
        unchecked {
            balanceOf[msg.sender] -= amount;
            balanceOf[to] += amount;
        }
        emit Transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        if (balanceOf[from] < amount) revert InsufficientBalance();
        unchecked {
            if (allowed != type(uint256).max) allowance[from][msg.sender] = allowed - amount;
            balanceOf[from] -= amount;
            balanceOf[to] += amount;
        }
        emit Transfer(from, to, amount);
        return true;
    }
}

// ============================================================================
// TRACK 1: ENS / .xdc Name Registry + Reverse Resolver + Subdomain Lease/Renewal
// ============================================================================
contract XDCNameRegistry {
    bytes32 public constant XDC_ROOT_NODE =
        keccak256(abi.encodePacked(bytes32(0), keccak256("xdc")));

    uint256 public immutable minCommitAge;
    uint256 public immutable maxCommitAge;

    struct NameRecord {
        address owner;
        address resolverAddr;
        uint256 expiry;
    }

    mapping(bytes32 => uint256) public commitments;
    mapping(bytes32 => NameRecord) public records;
    mapping(bytes32 => mapping(string => string)) public textRecords;
    mapping(address => string) public reverseNames;

    event NameCommitted(bytes32 indexed commitment, address indexed committer, uint256 timestamp);
    event NameRegistered(bytes32 indexed node, string name, address indexed owner, uint256 expiry);
    event NameRenewed(bytes32 indexed node, string name, uint256 newExpiry);
    event AddrChanged(bytes32 indexed node, address indexed newAddr);
    event TextChanged(bytes32 indexed node, string key, string value);
    event PrimaryNameSet(address indexed addr, string fullName);
    event SubnodeCreated(bytes32 indexed parentNode, bytes32 indexed subnode, string label, address indexed subOwner, uint256 expiry);

    error EmptyName();
    error InvalidDuration();
    error CommitmentNotFound();
    error CommitTooNew(uint256 commitTime, uint256 readyAt, uint256 nowTs);
    error CommitExpired();
    error NameAlreadyActive(uint256 expiry);
    error NotNodeOwner();
    error NameExpired();
    error ReverseMismatch();

    constructor(uint256 _minCommitAge, uint256 _maxCommitAge) {
        minCommitAge = _minCommitAge;
        maxCommitAge = _maxCommitAge;
    }

    function makeCommitment(string calldata name, address owner, bytes32 secret) public pure returns (bytes32) {
        return keccak256(abi.encode(name, owner, secret));
    }

    function computeNode(string calldata name) public pure returns (bytes32) {
        return keccak256(abi.encodePacked(XDC_ROOT_NODE, keccak256(bytes(name))));
    }

    function computeSubnode(bytes32 parentNode, string calldata label) public pure returns (bytes32) {
        return keccak256(abi.encodePacked(parentNode, keccak256(bytes(label))));
    }

    function commit(bytes32 commitment) external {
        commitments[commitment] = block.timestamp;
        emit NameCommitted(commitment, msg.sender, block.timestamp);
    }

    function register(string calldata name, address owner, bytes32 secret, uint256 duration) external returns (bytes32 node) {
        if (bytes(name).length == 0) revert EmptyName();
        if (duration == 0) revert InvalidDuration();

        bytes32 commitment = makeCommitment(name, owner, secret);
        uint256 commitTs = commitments[commitment];
        if (commitTs == 0) revert CommitmentNotFound();
        if (block.timestamp < commitTs + minCommitAge) {
            revert CommitTooNew(commitTs, commitTs + minCommitAge, block.timestamp);
        }
        if (block.timestamp > commitTs + maxCommitAge) revert CommitExpired();

        node = computeNode(name);
        if (block.timestamp < records[node].expiry) {
            revert NameAlreadyActive(records[node].expiry);
        }

        delete commitments[commitment];
        uint256 expiry = block.timestamp + duration;
        records[node] = NameRecord({ owner: owner, resolverAddr: owner, expiry: expiry });
        emit NameRegistered(node, name, owner, expiry);
    }

    function renew(string calldata name, uint256 extraDuration) external returns (uint256 newExpiry) {
        if (extraDuration == 0) revert InvalidDuration();
        bytes32 node = computeNode(name);
        NameRecord storage rec = records[node];
        if (rec.owner == address(0) || block.timestamp >= rec.expiry) revert NameExpired();
        newExpiry = rec.expiry + extraDuration;
        rec.expiry = newExpiry;
        emit NameRenewed(node, name, newExpiry);
    }

    function setAddr(bytes32 node, address newAddr) external {
        NameRecord storage rec = records[node];
        if (rec.owner != msg.sender) revert NotNodeOwner();
        if (block.timestamp >= rec.expiry) revert NameExpired();
        rec.resolverAddr = newAddr;
        emit AddrChanged(node, newAddr);
    }

    function setText(bytes32 node, string calldata key, string calldata value) external {
        NameRecord storage rec = records[node];
        if (rec.owner != msg.sender) revert NotNodeOwner();
        if (block.timestamp >= rec.expiry) revert NameExpired();
        textRecords[node][key] = value;
        emit TextChanged(node, key, value);
    }

    function setSubnodeOwner(bytes32 parentNode, string calldata label, address subOwner) external returns (bytes32 subnode) {
        NameRecord storage parent = records[parentNode];
        if (parent.owner != msg.sender) revert NotNodeOwner();
        if (block.timestamp >= parent.expiry) revert NameExpired();
        if (bytes(label).length == 0) revert EmptyName();
        subnode = computeSubnode(parentNode, label);
        records[subnode] = NameRecord({ owner: subOwner, resolverAddr: subOwner, expiry: parent.expiry });
        emit SubnodeCreated(parentNode, subnode, label, subOwner, parent.expiry);
    }

    function setPrimaryName(string calldata name) external {
        bytes32 node = computeNode(name);
        if (resolve(node) != msg.sender) revert ReverseMismatch();
        string memory fullName = string.concat(name, ".xdc");
        reverseNames[msg.sender] = fullName;
        emit PrimaryNameSet(msg.sender, fullName);
    }

    function resolve(bytes32 node) public view returns (address) {
        NameRecord storage rec = records[node];
        if (block.timestamp >= rec.expiry) return address(0);
        return rec.resolverAddr;
    }

    function ownerOf(bytes32 node) external view returns (address) {
        NameRecord storage rec = records[node];
        if (block.timestamp >= rec.expiry) return address(0);
        return rec.owner;
    }

    function expiryOf(bytes32 node) external view returns (uint256) {
        return records[node].expiry;
    }

    function text(bytes32 node, string calldata key) external view returns (string memory) {
        if (block.timestamp >= records[node].expiry) return "";
        return textRecords[node][key];
    }

    function reverseResolve(address addr) external view returns (string memory) {
        return reverseNames[addr];
    }
}

// ============================================================================
// TRACK 2: ERC-3643 Permissioned RWA Security Token
// ============================================================================
contract RWAIdentityRegistry {
    address public immutable admin;

    struct Identity {
        bool verified;
        uint16 country;
        bytes32 identityHash;
    }

    mapping(address => Identity) public identities;

    event IdentityRegistered(address indexed investor, uint16 country, bytes32 identityHash);
    event IdentityRevoked(address indexed investor);

    error OnlyAdmin();

    constructor() {
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function registerIdentity(address investor, uint16 country, bytes32 identityHash) external {
        if (msg.sender != admin) revert OnlyAdmin();
        identities[investor] = Identity({ verified: true, country: country, identityHash: identityHash });
        emit IdentityRegistered(investor, country, identityHash);
    }

    function revokeIdentity(address investor) external {
        if (msg.sender != admin) revert OnlyAdmin();
        identities[investor].verified = false;
        emit IdentityRevoked(investor);
    }

    function isVerified(address investor) external view returns (bool) {
        return identities[investor].verified;
    }

    function investorCountry(address investor) external view returns (uint16) {
        return identities[investor].country;
    }
}

contract ERC3643RWAToken {
    string public name;
    string public symbol;
    uint8 public constant decimals = 18;
    uint256 public totalSupply;

    RWAIdentityRegistry public immutable identityRegistry;
    address public immutable complianceAgent;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => bool) public frozen;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event AddressFrozenSet(address indexed investor, bool indexed isFrozen);
    event ForcedTransfer(address indexed from, address indexed to, uint256 amount, address indexed agent);

    error OnlyComplianceAgent();
    error AddressFrozen(address investor);
    error IdentityNotVerified(address investor);
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor(string memory _name, string memory _symbol, address _identityRegistry) {
        name = _name;
        symbol = _symbol;
        identityRegistry = RWAIdentityRegistry(_identityRegistry);
        complianceAgent = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != complianceAgent) revert OnlyComplianceAgent();
        if (frozen[to]) revert AddressFrozen(to);
        if (!identityRegistry.isVerified(to)) revert IdentityNotVerified(to);
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function setAddressFrozen(address investor, bool isFrozen) external {
        if (msg.sender != complianceAgent) revert OnlyComplianceAgent();
        frozen[investor] = isFrozen;
        emit AddressFrozenSet(investor, isFrozen);
    }

    function forcedTransfer(address from, address to, uint256 amount) external returns (bool) {
        if (msg.sender != complianceAgent) revert OnlyComplianceAgent();
        if (!identityRegistry.isVerified(to)) revert IdentityNotVerified(to);
        if (frozen[to]) revert AddressFrozen(to);
        if (balanceOf[from] < amount) revert InsufficientBalance();
        unchecked {
            balanceOf[from] -= amount;
            balanceOf[to] += amount;
        }
        emit ForcedTransfer(from, to, amount, msg.sender);
        emit Transfer(from, to, amount);
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _compliantTransfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        if (allowed != type(uint256).max) allowance[from][msg.sender] = allowed - amount;
        _compliantTransfer(from, to, amount);
        return true;
    }

    function _compliantTransfer(address from, address to, uint256 amount) internal {
        if (frozen[from]) revert AddressFrozen(from);
        if (frozen[to]) revert AddressFrozen(to);
        if (!identityRegistry.isVerified(from)) revert IdentityNotVerified(from);
        if (!identityRegistry.isVerified(to)) revert IdentityNotVerified(to);
        if (balanceOf[from] < amount) revert InsufficientBalance();
        unchecked {
            balanceOf[from] -= amount;
            balanceOf[to] += amount;
        }
        emit Transfer(from, to, amount);
    }
}

// ============================================================================
// TRACK 3: Curve-Style StableSwap AMM (2-Coin Amplification Invariant A = 100)
// ============================================================================
contract StableSwap2Pool {
    uint256 public constant N_COINS = 2;
    uint256 public constant A = 100;
    uint256 public constant FEE_DENOMINATOR = 10_000;
    uint256 public constant FEE_BPS = 4; // 0.04%

    IERC20[2] public coins;
    uint256[2] public balances;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;

    event LiquidityAdded(address indexed provider, uint256[2] amounts, uint256 mintedLP, uint256 invariantD);
    event TokenExchange(address indexed buyer, uint256 soldId, uint256 tokensSold, uint256 boughtId, uint256 tokensBought, uint256 fee);
    event LiquidityRemovedImbalance(address indexed provider, uint256[2] amounts, uint256 burnedLP, uint256 invariantD);

    error InvalidCoinIndex();
    error SlippageExceeded();
    error InsufficientLP();
    error ZeroAmount();
    error ConvergenceFailed();

    constructor(address coin0, address coin1) {
        coins[0] = IERC20(coin0);
        coins[1] = IERC20(coin1);
    }

    function getD(uint256[2] memory xp) public pure returns (uint256) {
        uint256 S = xp[0] + xp[1];
        if (S == 0) return 0;

        uint256 D = S;
        uint256 Ann = A * N_COINS * N_COINS; // 400
        for (uint256 i = 0; i < 255; i++) {
            uint256 D_P = D;
            D_P = (D_P * D) / (xp[0] * N_COINS);
            D_P = (D_P * D) / (xp[1] * N_COINS);
            uint256 Dprev = D;
            D = ((Ann * S + D_P * N_COINS) * D) / ((Ann - 1) * D + (N_COINS + 1) * D_P);
            if (D > Dprev) {
                if (D - Dprev <= 1) return D;
            } else {
                if (Dprev - D <= 1) return D;
            }
        }
        revert ConvergenceFailed();
    }

    function getY(uint256 i, uint256 j, uint256 x, uint256[2] memory xp) public pure returns (uint256) {
        if (i == j || i >= N_COINS || j >= N_COINS) revert InvalidCoinIndex();
        uint256 D = getD(xp);
        uint256 Ann = A * N_COINS * N_COINS;
        uint256 c = (D * D) / (x * N_COINS);
        c = (c * D) / (Ann * N_COINS);
        uint256 b = x + D / Ann;
        uint256 y = D;
        for (uint256 k = 0; k < 255; k++) {
            uint256 yPrev = y;
            y = (y * y + c) / (2 * y + b - D);
            if (y > yPrev) {
                if (y - yPrev <= 1) return y;
            } else {
                if (yPrev - y <= 1) return y;
            }
        }
        revert ConvergenceFailed();
    }

    function invariantD() external view returns (uint256) {
        return getD(balances);
    }

    function getDy(uint256 i, uint256 j, uint256 dx) public view returns (uint256 dy, uint256 fee) {
        if (i == j || i >= N_COINS || j >= N_COINS) revert InvalidCoinIndex();
        uint256 x = balances[i] + dx;
        uint256 y = getY(i, j, x, balances);
        uint256 rawDy = balances[j] - y - 1;
        fee = (rawDy * FEE_BPS) / FEE_DENOMINATOR;
        dy = rawDy - fee;
    }

    function addLiquidity(uint256[2] calldata amounts, uint256 minMintAmount) external returns (uint256 mintAmount) {
        uint256 D0 = totalSupply > 0 ? getD(balances) : 0;
        uint256[2] memory newBalances = [balances[0] + amounts[0], balances[1] + amounts[1]];
        uint256 D1 = getD(newBalances);
        if (D1 <= D0) revert ZeroAmount();

        if (totalSupply == 0) {
            mintAmount = D1;
        } else {
            mintAmount = ((D1 - D0) * totalSupply) / D0;
        }
        if (mintAmount < minMintAmount) revert SlippageExceeded();

        for (uint256 k = 0; k < N_COINS; k++) {
            if (amounts[k] > 0) {
                require(coins[k].transferFrom(msg.sender, address(this), amounts[k]), "transferFrom failed");
                balances[k] = newBalances[k];
            }
        }
        totalSupply += mintAmount;
        balanceOf[msg.sender] += mintAmount;
        emit LiquidityAdded(msg.sender, amounts, mintAmount, D1);
    }

    function exchange(uint256 i, uint256 j, uint256 dx, uint256 minDy) external returns (uint256 dy) {
        if (dx == 0) revert ZeroAmount();
        uint256 fee;
        (dy, fee) = getDy(i, j, dx);
        if (dy < minDy) revert SlippageExceeded();

        require(coins[i].transferFrom(msg.sender, address(this), dx), "transferFrom failed");
        balances[i] += dx;
        balances[j] -= dy;
        require(coins[j].transfer(msg.sender, dy), "transfer failed");
        emit TokenExchange(msg.sender, i, dx, j, dy, fee);
    }

    function removeLiquidityImbalance(uint256[2] calldata amounts, uint256 maxBurnAmount) external returns (uint256 burnAmount) {
        uint256 D0 = getD(balances);
        uint256[2] memory newBalances = [balances[0] - amounts[0], balances[1] - amounts[1]];
        uint256 D1 = getD(newBalances);

        // Apply Curve imbalance fee (2 bps on deviation from ideal balance)
        uint256[2] memory feeAdjusted = newBalances;
        uint256 imbalFeeBps = (FEE_BPS * N_COINS) / (4 * (N_COINS - 1)); // 2 bps
        for (uint256 k = 0; k < N_COINS; k++) {
            uint256 ideal = (D1 * balances[k]) / D0;
            uint256 diff = ideal > newBalances[k] ? ideal - newBalances[k] : newBalances[k] - ideal;
            uint256 fee = (diff * imbalFeeBps) / FEE_DENOMINATOR;
            feeAdjusted[k] = newBalances[k] - fee;
        }
        uint256 D2 = getD(feeAdjusted);
        burnAmount = ((D0 - D2) * totalSupply) / D0 + 1;
        if (burnAmount > maxBurnAmount) revert SlippageExceeded();
        if (balanceOf[msg.sender] < burnAmount) revert InsufficientLP();

        balanceOf[msg.sender] -= burnAmount;
        totalSupply -= burnAmount;
        for (uint256 k = 0; k < N_COINS; k++) {
            balances[k] = newBalances[k];
            if (amounts[k] > 0) {
                require(coins[k].transfer(msg.sender, amounts[k]), "transfer failed");
            }
        }
        emit LiquidityRemovedImbalance(msg.sender, amounts, burnAmount, D1);
    }
}

// ============================================================================
// TRACK 4: Gasless PQ DAO Voting (0x0113 ML-DSA-65 Signed Ballot Relay + Timelock)
// Uses EIP-8037 pubkey-hash storage (keccak256(mlDsa65Pubkey)).
// ============================================================================
contract PQTimelockTarget {
    address public governor;
    address public immutable admin;
    uint256 public treasuryFee;

    event GovernorSet(address indexed governor);
    event TreasuryFeeUpdated(uint256 oldFee, uint256 newFee);

    error OnlyAdmin();
    error OnlyGovernor();

    constructor(uint256 initialFee) {
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        treasuryFee = initialFee;
    }

    function setGovernor(address _governor) external {
        if (msg.sender != admin) revert OnlyAdmin();
        governor = _governor;
        emit GovernorSet(_governor);
    }

    function setTreasuryFee(uint256 newFee) external {
        if (msg.sender != governor) revert OnlyGovernor();
        uint256 old = treasuryFee;
        treasuryFee = newFee;
        emit TreasuryFeeUpdated(old, newFee);
    }
}

contract PQRelayedGovernor {
    address public constant MLDSA65 = address(0x0113);

    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant BALLOT_TYPEHASH =
        keccak256("PQBallot(uint256 proposalId,uint8 support,uint256 nonce)");

    bytes32 public immutable DOMAIN_SEPARATOR;
    address public immutable admin;
    uint256 public immutable quorum;
    uint256 public immutable timelockDelay;

    struct Voter {
        bytes32 pubkeyHash;
        uint256 weight;
        uint256 nonce;
        bool registered;
    }

    struct Proposal {
        address target;
        bytes callData;
        string description;
        uint256 forVotes;
        uint256 againstVotes;
        uint256 eta;
        bool queued;
        bool executed;
    }

    uint256 public proposalCount;
    mapping(address => Voter) public voters;
    mapping(uint256 => Proposal) public proposals;
    mapping(uint256 => mapping(address => bool)) public hasVoted;

    event VoterRegistered(address indexed voter, bytes32 indexed pubkeyHash, uint256 weight);
    event ProposalCreated(uint256 indexed proposalId, address indexed target, string description);
    event PQVoteRelayed(uint256 indexed proposalId, address indexed voter, address indexed relayer, uint8 support, uint256 weight, bytes32 digest);
    event ProposalQueued(uint256 indexed proposalId, uint256 eta);
    event ProposalExecuted(uint256 indexed proposalId, address indexed target);

    error OnlyAdmin();
    error VoterNotRegistered();
    error AlreadyVoted();
    error InvalidNonce();
    error InvalidPubkeyHash();
    error InvalidMLDSASignature();
    error ProposalNotFound();
    error QuorumNotMet();
    error AlreadyQueued();
    error NotQueued();
    error AlreadyExecuted();
    error TimelockNotReady(uint256 eta, uint256 nowTs);
    error ExecutionFailed();

    constructor(uint256 _quorum, uint256 _timelockDelay) {
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        quorum = _quorum;
        timelockDelay = _timelockDelay;
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(DOMAIN_TYPEHASH, keccak256("PQRelayedGovernor"), keccak256("1"), block.chainid, address(this))
        );
    }

    function registerVoter(address voter, bytes32 pubkeyHash, uint256 weight) external {
        if (msg.sender != admin) revert OnlyAdmin();
        voters[voter] = Voter({ pubkeyHash: pubkeyHash, weight: weight, nonce: 0, registered: true });
        emit VoterRegistered(voter, pubkeyHash, weight);
    }

    function propose(address target, bytes calldata callData, string calldata description) external returns (uint256 proposalId) {
        proposalId = ++proposalCount;
        proposals[proposalId] = Proposal({
            target: target,
            callData: callData,
            description: description,
            forVotes: 0,
            againstVotes: 0,
            eta: 0,
            queued: false,
            executed: false
        });
        emit ProposalCreated(proposalId, target, description);
    }

    function getBallotDigest(uint256 proposalId, uint8 support, uint256 nonce) public view returns (bytes32) {
        bytes32 structHash = keccak256(abi.encode(BALLOT_TYPEHASH, proposalId, support, nonce));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function castVoteByMLDSA(
        address voter,
        uint256 proposalId,
        uint8 support,
        uint256 nonce,
        bytes calldata mlPk,
        bytes calldata mlSig
    ) external {
        if (proposalId == 0 || proposalId > proposalCount) revert ProposalNotFound();
        Voter storage v = voters[voter];
        if (!v.registered) revert VoterNotRegistered();
        if (hasVoted[proposalId][voter]) revert AlreadyVoted();
        if (nonce != v.nonce) revert InvalidNonce();
        if (mlPk.length != 1952 || keccak256(mlPk) != v.pubkeyHash) revert InvalidPubkeyHash();
        if (mlSig.length != 3309) revert InvalidMLDSASignature();

        bytes32 digest = getBallotDigest(proposalId, support, nonce);
        (bool ok, bytes memory ret) = MLDSA65.staticcall(bytes.concat(mlPk, mlSig, digest));
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) revert InvalidMLDSASignature();

        v.nonce = nonce + 1;
        hasVoted[proposalId][voter] = true;
        if (support == 1) {
            proposals[proposalId].forVotes += v.weight;
        } else {
            proposals[proposalId].againstVotes += v.weight;
        }
        emit PQVoteRelayed(proposalId, voter, msg.sender, support, v.weight, digest);
    }

    function queue(uint256 proposalId) external returns (uint256 eta) {
        Proposal storage p = proposals[proposalId];
        if (p.target == address(0)) revert ProposalNotFound();
        if (p.queued) revert AlreadyQueued();
        if (p.forVotes < quorum || p.forVotes <= p.againstVotes) revert QuorumNotMet();
        eta = block.timestamp + timelockDelay;
        p.eta = eta;
        p.queued = true;
        emit ProposalQueued(proposalId, eta);
    }

    function execute(uint256 proposalId) external {
        Proposal storage p = proposals[proposalId];
        if (p.target == address(0)) revert ProposalNotFound();
        if (!p.queued) revert NotQueued();
        if (p.executed) revert AlreadyExecuted();
        if (block.timestamp < p.eta) revert TimelockNotReady(p.eta, block.timestamp);
        p.executed = true;
        (bool ok, ) = p.target.call(p.callData);
        if (!ok) revert ExecutionFailed();
        emit ProposalExecuted(proposalId, p.target);
    }
}

// ============================================================================
// TRACK 5: ERC-2981 NFT Royalty Marketplace + Batch Disperse/Multisend
// ============================================================================
interface IERC2981 {
    function royaltyInfo(uint256 tokenId, uint256 salePrice) external view returns (address receiver, uint256 royaltyAmount);
}

interface IMinimalERC721 {
    function ownerOf(uint256 tokenId) external view returns (address);
    function transferFrom(address from, address to, uint256 tokenId) external;
}

contract ERC2981RoyaltyNFT {
    bytes4 public constant INTERFACE_ID_ERC165 = 0x01ffc9a7;
    bytes4 public constant INTERFACE_ID_ERC721 = 0x80ac58cd;
    bytes4 public constant INTERFACE_ID_ERC2981 = 0x2a55205a;

    string public name;
    string public symbol;
    address public immutable minter;
    uint256 public nextTokenId = 1;

    struct RoyaltyConfig {
        address receiver;
        uint96 bps;
    }

    mapping(uint256 => address) public ownerOf;
    mapping(address => uint256) public balanceOf;
    mapping(uint256 => address) public getApproved;
    mapping(address => mapping(address => bool)) public isApprovedForAll;
    mapping(uint256 => RoyaltyConfig) public royalties;

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);
    event Approval(address indexed owner, address indexed approved, uint256 indexed tokenId);
    event ApprovalForAll(address indexed owner, address indexed operator, bool approved);

    error OnlyMinter();
    error NotAuthorized();
    error InvalidBps();
    error InvalidOwner();

    constructor(string memory _name, string memory _symbol) {
        name = _name;
        symbol = _symbol;
        minter = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return interfaceId == INTERFACE_ID_ERC165 || interfaceId == INTERFACE_ID_ERC721 || interfaceId == INTERFACE_ID_ERC2981;
    }

    function mint(address to, address royaltyReceiver, uint96 royaltyBps) external returns (uint256 tokenId) {
        if (msg.sender != minter) revert OnlyMinter();
        if (royaltyBps > 2500) revert InvalidBps();
        tokenId = nextTokenId++;
        ownerOf[tokenId] = to;
        balanceOf[to] += 1;
        royalties[tokenId] = RoyaltyConfig({ receiver: royaltyReceiver, bps: royaltyBps });
        emit Transfer(address(0), to, tokenId);
    }

    function approve(address spender, uint256 tokenId) external {
        address owner = ownerOf[tokenId];
        if (msg.sender != owner && !isApprovedForAll[owner][msg.sender]) revert NotAuthorized();
        getApproved[tokenId] = spender;
        emit Approval(owner, spender, tokenId);
    }

    function setApprovalForAll(address operator, bool approved) external {
        isApprovedForAll[msg.sender][operator] = approved;
        emit ApprovalForAll(msg.sender, operator, approved);
    }

    function transferFrom(address from, address to, uint256 tokenId) external {
        address owner = ownerOf[tokenId];
        if (owner != from) revert InvalidOwner();
        if (msg.sender != owner && getApproved[tokenId] != msg.sender && !isApprovedForAll[owner][msg.sender]) {
            revert NotAuthorized();
        }
        delete getApproved[tokenId];
        balanceOf[from] -= 1;
        balanceOf[to] += 1;
        ownerOf[tokenId] = to;
        emit Transfer(from, to, tokenId);
    }

    function royaltyInfo(uint256 tokenId, uint256 salePrice) external view returns (address receiver, uint256 royaltyAmount) {
        RoyaltyConfig storage cfg = royalties[tokenId];
        receiver = cfg.receiver;
        royaltyAmount = (salePrice * cfg.bps) / 10_000;
    }
}

contract RoyaltyMarketplace {
    struct Listing {
        address seller;
        uint256 price;
        bool active;
    }

    mapping(address => mapping(uint256 => Listing)) public listings;
    mapping(address => mapping(uint256 => mapping(address => uint256))) public offers;

    event Listed(address indexed nft, uint256 indexed tokenId, address indexed seller, uint256 price);
    event SaleSettled(address indexed nft, uint256 indexed tokenId, address indexed seller, address buyer, uint256 price, address royaltyReceiver, uint256 royaltyAmount);
    event OfferMade(address indexed nft, uint256 indexed tokenId, address indexed offeror, uint256 amount);
    event OfferAccepted(address indexed nft, uint256 indexed tokenId, address indexed seller, address offeror, uint256 amount, address royaltyReceiver, uint256 royaltyAmount);

    error NotTokenOwner();
    error InvalidPrice();
    error ListingNotActive();
    error IncorrectPayment();
    error OfferNotFound();
    error PayoutFailed();

    function list(address nft, uint256 tokenId, uint256 price) external {
        if (price == 0) revert InvalidPrice();
        if (IMinimalERC721(nft).ownerOf(tokenId) != msg.sender) revert NotTokenOwner();
        listings[nft][tokenId] = Listing({ seller: msg.sender, price: price, active: true });
        emit Listed(nft, tokenId, msg.sender, price);
    }

    function buy(address nft, uint256 tokenId) external payable {
        Listing memory l = listings[nft][tokenId];
        if (!l.active) revert ListingNotActive();
        if (msg.value != l.price) revert IncorrectPayment();
        delete listings[nft][tokenId];

        IMinimalERC721(nft).transferFrom(l.seller, msg.sender, tokenId);
        (address royaltyReceiver, uint256 royaltyAmount) = IERC2981(nft).royaltyInfo(tokenId, l.price);
        uint256 sellerProceeds = l.price - royaltyAmount;

        if (royaltyAmount > 0 && royaltyReceiver != address(0)) {
            (bool okR, ) = payable(royaltyReceiver).call{ value: royaltyAmount }("");
            if (!okR) revert PayoutFailed();
        }
        (bool okS, ) = payable(l.seller).call{ value: sellerProceeds }("");
        if (!okS) revert PayoutFailed();

        emit SaleSettled(nft, tokenId, l.seller, msg.sender, l.price, royaltyReceiver, royaltyAmount);
    }

    function makeOffer(address nft, uint256 tokenId) external payable {
        if (msg.value == 0) revert InvalidPrice();
        offers[nft][tokenId][msg.sender] += msg.value;
        emit OfferMade(nft, tokenId, msg.sender, offers[nft][tokenId][msg.sender]);
    }

    function acceptOffer(address nft, uint256 tokenId, address offeror) external {
        if (IMinimalERC721(nft).ownerOf(tokenId) != msg.sender) revert NotTokenOwner();
        uint256 amount = offers[nft][tokenId][offeror];
        if (amount == 0) revert OfferNotFound();
        delete offers[nft][tokenId][offeror];
        delete listings[nft][tokenId];

        IMinimalERC721(nft).transferFrom(msg.sender, offeror, tokenId);
        (address royaltyReceiver, uint256 royaltyAmount) = IERC2981(nft).royaltyInfo(tokenId, amount);
        uint256 sellerProceeds = amount - royaltyAmount;

        if (royaltyAmount > 0 && royaltyReceiver != address(0)) {
            (bool okR, ) = payable(royaltyReceiver).call{ value: royaltyAmount }("");
            if (!okR) revert PayoutFailed();
        }
        (bool okS, ) = payable(msg.sender).call{ value: sellerProceeds }("");
        if (!okS) revert PayoutFailed();

        emit OfferAccepted(nft, tokenId, msg.sender, offeror, amount, royaltyReceiver, royaltyAmount);
    }
}

contract BatchDisperse {
    event NativeDispersed(address indexed sender, uint256 recipientCount, uint256 totalAmount);
    event TokenDispersed(address indexed sender, address indexed token, uint256 recipientCount, uint256 totalAmount);

    error LengthMismatch();
    error ValueMismatch();
    error TransferFailed();

    function disperseNative(address[] calldata recipients, uint256[] calldata amounts) external payable {
        uint256 n = recipients.length;
        if (n != amounts.length || n == 0) revert LengthMismatch();
        uint256 total;
        for (uint256 i = 0; i < n; i++) {
            total += amounts[i];
            (bool ok, ) = payable(recipients[i]).call{ value: amounts[i] }("");
            if (!ok) revert TransferFailed();
        }
        if (total != msg.value) revert ValueMismatch();
        emit NativeDispersed(msg.sender, n, total);
    }

    function disperseToken(IERC20 token, address[] calldata recipients, uint256[] calldata amounts) external {
        uint256 n = recipients.length;
        if (n != amounts.length || n == 0) revert LengthMismatch();
        uint256 total;
        for (uint256 i = 0; i < n; i++) {
            total += amounts[i];
        }
        require(token.transferFrom(msg.sender, address(this), total), "pull failed");
        for (uint256 i = 0; i < n; i++) {
            require(token.transfer(recipients[i], amounts[i]), "push failed");
        }
        emit TokenDispersed(msg.sender, address(token), n, total);
    }
}
