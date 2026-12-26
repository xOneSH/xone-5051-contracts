// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// ============================================================================
// TRACK 1: EIP-2612 Permit + PQ-Gated Permit (0x0113 ML-DSA-65) + PQPermit2
// ============================================================================

interface IERC20Min {
    function balanceOf(address a) external view returns (uint256);
    function allowance(address o, address s) external view returns (uint256);
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function approve(address spender, uint256 amount) external returns (bool);
}

contract PQPermitERC20 {
    address public constant MLDSA65 = address(0x0113);

    string public constant name = "xOne PQ Permit Token";
    string public constant symbol = "XPQP";
    uint8 public constant decimals = 18;

    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    // EIP-2612
    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant PERMIT_TYPEHASH =
        keccak256("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)");
    bytes32 public constant PQ_PERMIT_TYPEHASH =
        keccak256("PQPermit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)");

    bytes32 public immutable DOMAIN_SEPARATOR;
    mapping(address => uint256) public nonces;
    mapping(address => uint256) public pqNonces;
    mapping(address => bytes) public mlDsaPublicKeys;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event PQKeyRegistered(address indexed owner, bytes32 indexed keyHash);
    event PQPermitUsed(address indexed owner, address indexed spender, uint256 value, uint256 nonce);

    error PermitExpired(uint256 deadline, uint256 nowTs);
    error InvalidSigner();
    error InvalidPQKeyLength();
    error PQKeyNotRegistered();
    error InvalidPQSignature();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor(uint256 initialSupply) {
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(DOMAIN_TYPEHASH, keccak256(bytes(name)), keccak256("1"), block.chainid, address(this))
        );
        totalSupply = initialSupply;
        balanceOf[address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90)] = initialSupply;
        emit Transfer(address(0), address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90), initialSupply);
    }

    function approve(address spender, uint256 value) external returns (bool) {
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transfer(address to, uint256 value) external returns (bool) {
        if (balanceOf[msg.sender] < value) revert InsufficientBalance();
        unchecked {
            balanceOf[msg.sender] -= value;
            balanceOf[to] += value;
        }
        emit Transfer(msg.sender, to, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            if (allowed < value) revert InsufficientAllowance();
            unchecked {
                allowance[from][msg.sender] = allowed - value;
            }
        }
        if (balanceOf[from] < value) revert InsufficientBalance();
        unchecked {
            balanceOf[from] -= value;
            balanceOf[to] += value;
        }
        emit Transfer(from, to, value);
        return true;
    }

    function getPermitDigest(
        address owner,
        address spender,
        uint256 value,
        uint256 nonce,
        uint256 deadline
    ) public view returns (bytes32) {
        bytes32 structHash = keccak256(abi.encode(PERMIT_TYPEHASH, owner, spender, value, nonce, deadline));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function permit(
        address owner,
        address spender,
        uint256 value,
        uint256 deadline,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external {
        if (block.timestamp > deadline) revert PermitExpired(deadline, block.timestamp);
        uint256 nonce = nonces[owner];
        bytes32 digest = getPermitDigest(owner, spender, value, nonce, deadline);
        address recovered = ecrecover(digest, v, r, s);
        if (recovered == address(0) || recovered != owner) revert InvalidSigner();
        unchecked {
            nonces[owner] = nonce + 1;
        }
        allowance[owner][spender] = value;
        emit Approval(owner, spender, value);
    }

    function registerPQKey(bytes calldata mlPk) external {
        if (mlPk.length != 1952) revert InvalidPQKeyLength();
        mlDsaPublicKeys[msg.sender] = mlPk;
        emit PQKeyRegistered(msg.sender, keccak256(mlPk));
    }

    function getPQPermitDigest(
        address owner,
        address spender,
        uint256 value,
        uint256 nonce,
        uint256 deadline
    ) public view returns (bytes32) {
        bytes32 structHash = keccak256(abi.encode(PQ_PERMIT_TYPEHASH, owner, spender, value, nonce, deadline));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function permitPQ(
        address owner,
        address spender,
        uint256 value,
        uint256 deadline,
        bytes calldata mlSig
    ) external {
        if (block.timestamp > deadline) revert PermitExpired(deadline, block.timestamp);
        bytes memory pk = mlDsaPublicKeys[owner];
        if (pk.length != 1952) revert PQKeyNotRegistered();
        if (mlSig.length != 3309) revert InvalidPQSignature();

        uint256 nonce = pqNonces[owner];
        bytes32 digest = getPQPermitDigest(owner, spender, value, nonce, deadline);
        (bool ok, bytes memory ret) = MLDSA65.staticcall(bytes.concat(pk, mlSig, digest));
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) revert InvalidPQSignature();

        unchecked {
            pqNonces[owner] = nonce + 1;
        }
        allowance[owner][spender] = value;
        emit Approval(owner, spender, value);
        emit PQPermitUsed(owner, spender, value, nonce);
    }
}

contract PQPermit2 {
    address public constant MLDSA65 = address(0x0113);

    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,uint256 chainId,address verifyingContract)");
    bytes32 public constant PERMIT_SINGLE_TYPEHASH =
        keccak256("PermitSingle(PermitDetails details,address spender,uint256 sigDeadline)PermitDetails(address token,uint160 amount,uint48 expiration,uint48 nonce)");
    bytes32 public constant PERMIT_DETAILS_TYPEHASH =
        keccak256("PermitDetails(address token,uint160 amount,uint48 expiration,uint48 nonce)");
    bytes32 public constant PERMIT_TRANSFER_FROM_TYPEHASH =
        keccak256("PermitTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline)TokenPermissions(address token,uint256 amount)");
    bytes32 public constant TOKEN_PERMISSIONS_TYPEHASH =
        keccak256("TokenPermissions(address token,uint256 amount)");

    bytes32 public immutable DOMAIN_SEPARATOR;

    struct PermitDetails {
        address token;
        uint160 amount;
        uint48 expiration;
        uint48 nonce;
    }

    struct PermitSingle {
        PermitDetails details;
        address spender;
        uint256 sigDeadline;
    }

    struct PackedAllowance {
        uint160 amount;
        uint48 expiration;
        uint48 nonce;
    }

    struct TokenPermissions {
        address token;
        uint256 amount;
    }

    struct PermitTransferFrom {
        TokenPermissions permitted;
        uint256 nonce;
        uint256 deadline;
    }

    struct SignatureTransferDetails {
        address to;
        uint256 requestedAmount;
    }

    // owner => token => spender => PackedAllowance
    mapping(address => mapping(address => mapping(address => PackedAllowance))) public allowance;
    // owner => wordPos => bitmap
    mapping(address => mapping(uint256 => uint256)) public nonceBitmap;
    // owner => 1952-byte ML-DSA-65 public key
    mapping(address => bytes) public mlDsaPublicKeys;

    event Permit2Allowance(address indexed owner, address indexed token, address indexed spender, uint160 amount, uint48 expiration, uint48 nonce);
    event Permit2SignatureTransfer(address indexed owner, address indexed token, address indexed to, uint256 amount, uint256 nonce, bool pqVerified);

    error SignatureExpired(uint256 deadline);
    error InvalidNonce();
    error InvalidSigner();
    error InvalidAmount();
    error AllowanceExpired(uint48 expiration);
    error InsufficientAllowance();
    error TransferFailed();
    error InvalidPQSignature();

    constructor() {
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(DOMAIN_TYPEHASH, keccak256("Permit2"), block.chainid, address(this))
        );
    }

    function registerPQKey(bytes calldata mlPk) external {
        require(mlPk.length == 1952, "ml pk len");
        mlDsaPublicKeys[msg.sender] = mlPk;
    }

    function getPermitSingleDigest(PermitSingle calldata permitSingle) public view returns (bytes32) {
        bytes32 detailsHash = keccak256(
            abi.encode(
                PERMIT_DETAILS_TYPEHASH,
                permitSingle.details.token,
                permitSingle.details.amount,
                permitSingle.details.expiration,
                permitSingle.details.nonce
            )
        );
        bytes32 structHash = keccak256(
            abi.encode(PERMIT_SINGLE_TYPEHASH, detailsHash, permitSingle.spender, permitSingle.sigDeadline)
        );
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function permit(address owner, PermitSingle calldata permitSingle, bytes calldata signature) external {
        if (block.timestamp > permitSingle.sigDeadline) revert SignatureExpired(permitSingle.sigDeadline);
        PackedAllowance storage allowed = allowance[owner][permitSingle.details.token][permitSingle.spender];
        if (allowed.nonce != permitSingle.details.nonce) revert InvalidNonce();

        bytes32 digest = getPermitSingleDigest(permitSingle);
        if (signature.length != 65) revert InvalidSigner();
        bytes32 r;
        bytes32 s;
        uint8 v;
        assembly {
            r := calldataload(signature.offset)
            s := calldataload(add(signature.offset, 32))
            v := byte(0, calldataload(add(signature.offset, 64)))
        }
        address recovered = ecrecover(digest, v, r, s);
        if (recovered == address(0) || recovered != owner) revert InvalidSigner();

        allowed.amount = permitSingle.details.amount;
        allowed.expiration = permitSingle.details.expiration;
        allowed.nonce = permitSingle.details.nonce + 1;
        emit Permit2Allowance(owner, permitSingle.details.token, permitSingle.spender, allowed.amount, allowed.expiration, allowed.nonce);
    }

    function transferFrom(address from, address to, uint160 amount, address token) external {
        PackedAllowance storage allowed = allowance[from][token][msg.sender];
        if (block.timestamp > allowed.expiration) revert AllowanceExpired(allowed.expiration);
        if (allowed.amount < amount) revert InsufficientAllowance();
        if (allowed.amount != type(uint160).max) {
            unchecked {
                allowed.amount -= amount;
            }
        }
        bool ok = IERC20Min(token).transferFrom(from, to, amount);
        if (!ok) revert TransferFailed();
    }

    function getSignatureTransferDigest(
        PermitTransferFrom calldata permitData,
        address spender
    ) public view returns (bytes32) {
        bytes32 tpHash = keccak256(abi.encode(TOKEN_PERMISSIONS_TYPEHASH, permitData.permitted.token, permitData.permitted.amount));
        bytes32 structHash = keccak256(abi.encode(PERMIT_TRANSFER_FROM_TYPEHASH, tpHash, spender, permitData.nonce, permitData.deadline));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function _useUnorderedNonce(address from, uint256 nonce) internal {
        uint256 wordPos = uint248(nonce >> 8);
        uint256 bitPos = uint8(nonce);
        uint256 bit = 1 << bitPos;
        uint256 flipped = nonceBitmap[from][wordPos] ^= bit;
        if (flipped & bit == 0) revert InvalidNonce();
    }

    function permitTransferFrom(
        PermitTransferFrom calldata permitData,
        SignatureTransferDetails calldata transferDetails,
        address owner,
        bytes calldata signature
    ) external {
        if (block.timestamp > permitData.deadline) revert SignatureExpired(permitData.deadline);
        if (transferDetails.requestedAmount > permitData.permitted.amount) revert InvalidAmount();
        _useUnorderedNonce(owner, permitData.nonce);

        bytes32 digest = getSignatureTransferDigest(permitData, msg.sender);
        if (signature.length != 65) revert InvalidSigner();
        bytes32 r;
        bytes32 s;
        uint8 v;
        assembly {
            r := calldataload(signature.offset)
            s := calldataload(add(signature.offset, 32))
            v := byte(0, calldataload(add(signature.offset, 64)))
        }
        address recovered = ecrecover(digest, v, r, s);
        if (recovered == address(0) || recovered != owner) revert InvalidSigner();

        bool ok = IERC20Min(permitData.permitted.token).transferFrom(owner, transferDetails.to, transferDetails.requestedAmount);
        if (!ok) revert TransferFailed();
        emit Permit2SignatureTransfer(owner, permitData.permitted.token, transferDetails.to, transferDetails.requestedAmount, permitData.nonce, false);
    }

    function permitTransferFromPQ(
        PermitTransferFrom calldata permitData,
        SignatureTransferDetails calldata transferDetails,
        address owner,
        bytes calldata mlSig
    ) external {
        if (block.timestamp > permitData.deadline) revert SignatureExpired(permitData.deadline);
        if (transferDetails.requestedAmount > permitData.permitted.amount) revert InvalidAmount();
        bytes memory pk = mlDsaPublicKeys[owner];
        if (pk.length != 1952 || mlSig.length != 3309) revert InvalidPQSignature();
        _useUnorderedNonce(owner, permitData.nonce);

        bytes32 digest = getSignatureTransferDigest(permitData, msg.sender);
        (bool ok, bytes memory ret) = MLDSA65.staticcall(bytes.concat(pk, mlSig, digest));
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) revert InvalidPQSignature();

        bool tokOk = IERC20Min(permitData.permitted.token).transferFrom(owner, transferDetails.to, transferDetails.requestedAmount);
        if (!tokOk) revert TransferFailed();
        emit Permit2SignatureTransfer(owner, permitData.permitted.token, transferDetails.to, transferDetails.requestedAmount, permitData.nonce, true);
    }
}

// ============================================================================
// TRACK 2: EIP-2535 Diamond Proxy + EIP-1167 Minimal Proxy Clones Factory
// ============================================================================

interface IDiamondCut {
    enum FacetCutAction { Add, Replace, Remove }
    struct FacetCut {
        address facetAddress;
        FacetCutAction action;
        bytes4[] functionSelectors;
    }
    event DiamondCut(FacetCut[] _diamondCut, address _init, bytes _calldata);
    function diamondCut(FacetCut[] calldata _diamondCut, address _init, bytes calldata _calldata) external;
}

interface IDiamondLoupe {
    struct Facet {
        address facetAddress;
        bytes4[] functionSelectors;
    }
    function facets() external view returns (Facet[] memory facets_);
    function facetFunctionSelectors(address _facet) external view returns (bytes4[] memory facetFunctionSelectors_);
    function facetAddresses() external view returns (address[] memory facetAddresses_);
    function facetAddress(bytes4 _functionSelector) external view returns (address facetAddress_);
}

library LibDiamond {
    bytes32 constant DIAMOND_STORAGE_POSITION = keccak256("diamond.standard.diamond.storage");

    struct FacetAddressAndPosition {
        address facetAddress;
        uint96 functionSelectorPosition;
    }

    struct FacetFunctionSelectors {
        bytes4[] functionSelectors;
        uint256 facetAddressPosition;
    }

    struct DiamondStorage {
        mapping(bytes4 => FacetAddressAndPosition) selectorToFacetAndPosition;
        mapping(address => FacetFunctionSelectors) facetFunctionSelectors;
        address[] facetAddresses;
        address contractOwner;
    }

    function diamondStorage() internal pure returns (DiamondStorage storage ds) {
        bytes32 position = DIAMOND_STORAGE_POSITION;
        assembly {
            ds.slot := position
        }
    }

    function setContractOwner(address _newOwner) internal {
        diamondStorage().contractOwner = _newOwner;
    }

    function enforceIsContractOwner() internal view {
        require(msg.sender == diamondStorage().contractOwner, "LibDiamond: Not owner");
    }

    function diamondCut(IDiamondCut.FacetCut[] memory _diamondCut, address _init, bytes memory _calldata) internal {
        for (uint256 i = 0; i < _diamondCut.length; i++) {
            IDiamondCut.FacetCutAction action = _diamondCut[i].action;
            if (action == IDiamondCut.FacetCutAction.Add) {
                addFunctions(_diamondCut[i].facetAddress, _diamondCut[i].functionSelectors);
            } else if (action == IDiamondCut.FacetCutAction.Replace) {
                replaceFunctions(_diamondCut[i].facetAddress, _diamondCut[i].functionSelectors);
            } else if (action == IDiamondCut.FacetCutAction.Remove) {
                removeFunctions(_diamondCut[i].facetAddress, _diamondCut[i].functionSelectors);
            }
        }
        emit IDiamondCut.DiamondCut(_diamondCut, _init, _calldata);
        if (_init != address(0)) {
            (bool ok, bytes memory err) = _init.delegatecall(_calldata);
            require(ok, string(err));
        }
    }

    function addFunctions(address _facetAddress, bytes4[] memory _selectors) internal {
        require(_selectors.length > 0 && _facetAddress != address(0), "LibDiamond: bad add");
        DiamondStorage storage ds = diamondStorage();
        uint96 pos = uint96(ds.facetFunctionSelectors[_facetAddress].functionSelectors.length);
        if (pos == 0) {
            ds.facetFunctionSelectors[_facetAddress].facetAddressPosition = ds.facetAddresses.length;
            ds.facetAddresses.push(_facetAddress);
        }
        for (uint256 i = 0; i < _selectors.length; i++) {
            bytes4 sel = _selectors[i];
            require(ds.selectorToFacetAndPosition[sel].facetAddress == address(0), "LibDiamond: exists");
            ds.selectorToFacetAndPosition[sel] = FacetAddressAndPosition(_facetAddress, pos);
            ds.facetFunctionSelectors[_facetAddress].functionSelectors.push(sel);
            pos++;
        }
    }

    function replaceFunctions(address _facetAddress, bytes4[] memory _selectors) internal {
        require(_selectors.length > 0 && _facetAddress != address(0), "LibDiamond: bad replace");
        DiamondStorage storage ds = diamondStorage();
        uint96 pos = uint96(ds.facetFunctionSelectors[_facetAddress].functionSelectors.length);
        if (pos == 0) {
            ds.facetFunctionSelectors[_facetAddress].facetAddressPosition = ds.facetAddresses.length;
            ds.facetAddresses.push(_facetAddress);
        }
        for (uint256 i = 0; i < _selectors.length; i++) {
            bytes4 sel = _selectors[i];
            address oldFacet = ds.selectorToFacetAndPosition[sel].facetAddress;
            require(oldFacet != address(0) && oldFacet != _facetAddress, "LibDiamond: bad old");
            removeFunction(ds, oldFacet, sel);
            ds.selectorToFacetAndPosition[sel] = FacetAddressAndPosition(_facetAddress, pos);
            ds.facetFunctionSelectors[_facetAddress].functionSelectors.push(sel);
            pos++;
        }
    }

    function removeFunctions(address _facetAddress, bytes4[] memory _selectors) internal {
        require(_selectors.length > 0 && _facetAddress == address(0), "LibDiamond: bad remove");
        DiamondStorage storage ds = diamondStorage();
        for (uint256 i = 0; i < _selectors.length; i++) {
            bytes4 sel = _selectors[i];
            address oldFacet = ds.selectorToFacetAndPosition[sel].facetAddress;
            require(oldFacet != address(0), "LibDiamond: missing");
            removeFunction(ds, oldFacet, sel);
        }
    }

    function removeFunction(DiamondStorage storage ds, address _facetAddress, bytes4 _selector) internal {
        uint256 selectorPos = ds.selectorToFacetAndPosition[_selector].functionSelectorPosition;
        uint256 lastPos = ds.facetFunctionSelectors[_facetAddress].functionSelectors.length - 1;
        if (selectorPos != lastPos) {
            bytes4 lastSel = ds.facetFunctionSelectors[_facetAddress].functionSelectors[lastPos];
            ds.facetFunctionSelectors[_facetAddress].functionSelectors[selectorPos] = lastSel;
            ds.selectorToFacetAndPosition[lastSel].functionSelectorPosition = uint96(selectorPos);
        }
        ds.facetFunctionSelectors[_facetAddress].functionSelectors.pop();
        delete ds.selectorToFacetAndPosition[_selector];

        if (lastPos == 0) {
            uint256 lastFacetPos = ds.facetAddresses.length - 1;
            uint256 facetPos = ds.facetFunctionSelectors[_facetAddress].facetAddressPosition;
            if (facetPos != lastFacetPos) {
                address lastFacet = ds.facetAddresses[lastFacetPos];
                ds.facetAddresses[facetPos] = lastFacet;
                ds.facetFunctionSelectors[lastFacet].facetAddressPosition = facetPos;
            }
            ds.facetAddresses.pop();
            delete ds.facetFunctionSelectors[_facetAddress].facetAddressPosition;
        }
    }
}

contract DiamondCutFacet is IDiamondCut {
    function diamondCut(FacetCut[] calldata _diamondCut, address _init, bytes calldata _calldata) external override {
        LibDiamond.enforceIsContractOwner();
        LibDiamond.diamondCut(_diamondCut, _init, _calldata);
    }
}

contract DiamondLoupeFacet is IDiamondLoupe {
    function facets() external view override returns (Facet[] memory facets_) {
        LibDiamond.DiamondStorage storage ds = LibDiamond.diamondStorage();
        uint256 num = ds.facetAddresses.length;
        facets_ = new Facet[](num);
        for (uint256 i = 0; i < num; i++) {
            address f = ds.facetAddresses[i];
            facets_[i].facetAddress = f;
            facets_[i].functionSelectors = ds.facetFunctionSelectors[f].functionSelectors;
        }
    }

    function facetFunctionSelectors(address _facet) external view override returns (bytes4[] memory) {
        return LibDiamond.diamondStorage().facetFunctionSelectors[_facet].functionSelectors;
    }

    function facetAddresses() external view override returns (address[] memory) {
        return LibDiamond.diamondStorage().facetAddresses;
    }

    function facetAddress(bytes4 _functionSelector) external view override returns (address) {
        return LibDiamond.diamondStorage().selectorToFacetAndPosition[_functionSelector].facetAddress;
    }
}

library CounterStorage {
    bytes32 constant SLOT = keccak256("xone.wave7.diamond.counter.storage");
    struct Layout {
        uint256 count;
    }
    function layout() internal pure returns (Layout storage l) {
        bytes32 slot = SLOT;
        assembly { l.slot := slot }
    }
}

contract CounterFacetV1 {
    event CounterUpdated(uint256 newCount, uint256 version);

    function increment() external returns (uint256) {
        CounterStorage.Layout storage l = CounterStorage.layout();
        l.count += 1;
        emit CounterUpdated(l.count, 1);
        return l.count;
    }

    function getCount() external view returns (uint256) {
        return CounterStorage.layout().count;
    }

    function version() external pure returns (uint256) {
        return 1;
    }
}

contract CounterFacetV2 {
    event CounterUpdated(uint256 newCount, uint256 version);

    function increment() external returns (uint256) {
        CounterStorage.Layout storage l = CounterStorage.layout();
        l.count += 10;
        emit CounterUpdated(l.count, 2);
        return l.count;
    }

    function getCount() external view returns (uint256) {
        return CounterStorage.layout().count;
    }

    function version() external pure returns (uint256) {
        return 2;
    }
}

contract MathFacet {
    function mulAdd(uint256 a, uint256 b, uint256 c) external pure returns (uint256) {
        return a * b + c;
    }
}

contract Diamond {
    constructor(address _owner, address _cutFacet, address _loupeFacet) {
        LibDiamond.setContractOwner(_owner);

        IDiamondCut.FacetCut[] memory cuts = new IDiamondCut.FacetCut[](2);
        bytes4[] memory cutSels = new bytes4[](1);
        cutSels[0] = IDiamondCut.diamondCut.selector;
        cuts[0] = IDiamondCut.FacetCut(_cutFacet, IDiamondCut.FacetCutAction.Add, cutSels);

        bytes4[] memory loupeSels = new bytes4[](4);
        loupeSels[0] = IDiamondLoupe.facets.selector;
        loupeSels[1] = IDiamondLoupe.facetFunctionSelectors.selector;
        loupeSels[2] = IDiamondLoupe.facetAddresses.selector;
        loupeSels[3] = IDiamondLoupe.facetAddress.selector;
        cuts[1] = IDiamondCut.FacetCut(_loupeFacet, IDiamondCut.FacetCutAction.Add, loupeSels);

        LibDiamond.diamondCut(cuts, address(0), "");
    }

    fallback() external payable {
        LibDiamond.DiamondStorage storage ds = LibDiamond.diamondStorage();
        address facet = ds.selectorToFacetAndPosition[msg.sig].facetAddress;
        require(facet != address(0), "Diamond: Function does not exist");
        assembly {
            calldatacopy(0, 0, calldatasize())
            let result := delegatecall(gas(), facet, 0, calldatasize(), 0, 0)
            returndatacopy(0, 0, returndatasize())
            switch result
            case 0 { revert(0, returndatasize()) }
            default { return(0, returndatasize()) }
        }
    }

    receive() external payable {}
}

// EIP-1167 Minimal Proxy Clones Factory
contract VaultCloneImpl {
    address public owner;
    string public label;
    uint256 public storedValue;
    bool public initialized;

    event CloneInitialized(address indexed clone, address indexed owner, string label);
    event ValueStored(address indexed clone, uint256 value);

    function initialize(address _owner, string calldata _label) external {
        require(!initialized, "already init");
        initialized = true;
        owner = _owner;
        label = _label;
        emit CloneInitialized(address(this), _owner, _label);
    }

    function setValue(uint256 v) external {
        require(msg.sender == owner, "not owner");
        storedValue = v;
        emit ValueStored(address(this), v);
    }
}

contract ClonesFactory {
    event CloneCreated(address indexed implementation, address indexed clone, bytes32 salt, bool deterministic);

    function clone(address implementation) external returns (address instance) {
        assembly {
            mstore(0x00, or(shr(0xe8, shl(0x60, implementation)), 0x3d602d80600a3d3981f3363d3d373d3d3d363d73000000))
            mstore(0x20, or(shl(0x78, implementation), 0x5af43d82803e903d91602b57fd5bf3))
            instance := create(0, 0x09, 0x37)
        }
        require(instance != address(0), "ERC1167: create failed");
        emit CloneCreated(implementation, instance, bytes32(0), false);
    }

    function cloneDeterministic(address implementation, bytes32 salt) external returns (address instance) {
        assembly {
            mstore(0x00, or(shr(0xe8, shl(0x60, implementation)), 0x3d602d80600a3d3981f3363d3d373d3d3d363d73000000))
            mstore(0x20, or(shl(0x78, implementation), 0x5af43d82803e903d91602b57fd5bf3))
            instance := create2(0, 0x09, 0x37, salt)
        }
        require(instance != address(0), "ERC1167: create2 failed");
        emit CloneCreated(implementation, instance, salt, true);
    }

    function predictDeterministicAddress(address implementation, bytes32 salt) external view returns (address predicted) {
        assembly {
            let ptr := mload(0x40)
            mstore(add(ptr, 0x38), address())
            mstore(add(ptr, 0x24), 0x5af43d82803e903d91602b57fd5bf3ff)
            mstore(add(ptr, 0x14), implementation)
            mstore(ptr, 0x3d602d80600a3d3981f3363d3d373d3d3d363d73)
            mstore(add(ptr, 0x58), salt)
            mstore(add(ptr, 0x78), keccak256(add(ptr, 0x0c), 0x37))
            predicted := keccak256(add(ptr, 0x43), 0x55)
        }
    }
}

// ============================================================================
// TRACK 3: ERC-6551 Token-Bound Accounts (TBA) & ERC-5192 Soulbound NFTs
// ============================================================================

interface IERC721Owner {
    function ownerOf(uint256 tokenId) external view returns (address);
}

contract Wave7NFT {
    string public constant name = "xOne TBA Pass";
    string public constant symbol = "XTBAP";
    mapping(uint256 => address) public ownerOf;
    mapping(address => uint256) public balanceOf;

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);

    function mint(address to, uint256 tokenId) external {
        require(ownerOf[tokenId] == address(0) && to != address(0), "bad mint");
        ownerOf[tokenId] = to;
        balanceOf[to] += 1;
        emit Transfer(address(0), to, tokenId);
    }

    function transferFrom(address from, address to, uint256 tokenId) external {
        require(ownerOf[tokenId] == from && msg.sender == from && to != address(0), "not auth");
        ownerOf[tokenId] = to;
        balanceOf[from] -= 1;
        balanceOf[to] += 1;
        emit Transfer(from, to, tokenId);
    }
}

contract ERC6551Registry {
    event ERC6551AccountCreated(
        address account,
        address indexed implementation,
        bytes32 salt,
        uint256 chainId,
        address indexed tokenContract,
        uint256 indexed tokenId
    );

    error AccountCreationFailed();

    function _creationCode(
        address implementation,
        bytes32 salt,
        uint256 chainId,
        address tokenContract,
        uint256 tokenId
    ) internal pure returns (bytes memory) {
        return abi.encodePacked(
            hex"3d60ad80600a3d3981f3363d3d373d3d3d363d73",
            implementation,
            hex"5af43d82803e903d91602b57fd5bf3",
            abi.encode(salt, chainId, tokenContract, tokenId)
        );
    }

    function createAccount(
        address implementation,
        bytes32 salt,
        uint256 chainId,
        address tokenContract,
        uint256 tokenId
    ) external returns (address _account) {
        bytes memory code = _creationCode(implementation, salt, chainId, tokenContract, tokenId);
        bytes32 initHash = keccak256(code);
        _account = address(uint160(uint256(keccak256(abi.encodePacked(bytes1(0xff), address(this), salt, initHash)))));
        if (_account.code.length != 0) return _account;

        assembly {
            _account := create2(0, add(code, 0x20), mload(code), salt)
        }
        if (_account == address(0)) revert AccountCreationFailed();
        emit ERC6551AccountCreated(_account, implementation, salt, chainId, tokenContract, tokenId);
    }

    function account(
        address implementation,
        bytes32 salt,
        uint256 chainId,
        address tokenContract,
        uint256 tokenId
    ) external view returns (address) {
        bytes32 initHash = keccak256(_creationCode(implementation, salt, chainId, tokenContract, tokenId));
        return address(uint160(uint256(keccak256(abi.encodePacked(bytes1(0xff), address(this), salt, initHash)))));
    }
}

contract ERC6551Account {
    uint256 public state;

    event TBAExecuted(address indexed target, uint256 value, uint256 newState);

    error NotTokenOwner(address caller, address expected);
    error UnsupportedOperation();
    error ExecutionFailed();

    receive() external payable {}

    function token() public view returns (uint256 chainId, address tokenContract, uint256 tokenId) {
        bytes memory footer = new bytes(0x60);
        assembly {
            extcodecopy(address(), add(footer, 0x20), 0x4d, 0x60)
        }
        return abi.decode(footer, (uint256, address, uint256));
    }

    function owner() public view returns (address) {
        (uint256 chainId, address tokenContract, uint256 tokenId) = token();
        if (chainId != block.chainid) return address(0);
        return IERC721Owner(tokenContract).ownerOf(tokenId);
    }

    function execute(
        address to,
        uint256 value,
        bytes calldata data,
        uint8 operation
    ) external payable returns (bytes memory result) {
        address currentOwner = owner();
        if (msg.sender != currentOwner) revert NotTokenOwner(msg.sender, currentOwner);
        if (operation != 0) revert UnsupportedOperation();

        unchecked {
            state += 1;
        }
        bool ok;
        (ok, result) = to.call{value: value}(data);
        if (!ok) revert ExecutionFailed();
        emit TBAExecuted(to, value, state);
    }

    function isValidSigner(address signer, bytes calldata) external view returns (bytes4) {
        if (signer == owner()) return 0x523e3260;
        return bytes4(0);
    }

    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return interfaceId == 0x01ffc9a7 || interfaceId == 0x6faff5f1 || interfaceId == 0x51945447;
    }
}

// ERC-5192 Minimal Soulbound NFT
contract SoulboundBadge {
    string public constant name = "xOne 5051 PQ Pioneer Badge";
    string public constant symbol = "XPQB";

    mapping(uint256 => address) public ownerOf;
    mapping(address => uint256) public balanceOf;
    mapping(uint256 => bool) private _locked;

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);
    event Locked(uint256 tokenId);

    error SoulboundLocked(uint256 tokenId);
    error NonexistentToken(uint256 tokenId);

    function mintSoulbound(address to, uint256 tokenId) external {
        require(ownerOf[tokenId] == address(0) && to != address(0), "bad mint");
        ownerOf[tokenId] = to;
        balanceOf[to] += 1;
        _locked[tokenId] = true;
        emit Transfer(address(0), to, tokenId);
        emit Locked(tokenId);
    }

    function locked(uint256 tokenId) external view returns (bool) {
        if (ownerOf[tokenId] == address(0)) revert NonexistentToken(tokenId);
        return _locked[tokenId];
    }

    function transferFrom(address, address, uint256 tokenId) external view {
        if (_locked[tokenId]) revert SoulboundLocked(tokenId);
        revert NonexistentToken(tokenId);
    }

    function safeTransferFrom(address, address, uint256 tokenId) external view {
        if (_locked[tokenId]) revert SoulboundLocked(tokenId);
        revert NonexistentToken(tokenId);
    }

    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        // ERC-165 (0x01ffc9a7), ERC-721 (0x80ac58cd), ERC-5192 (0xb45a3c0e)
        return interfaceId == 0x01ffc9a7 || interfaceId == 0x80ac58cd || interfaceId == 0xb45a3c0e;
    }
}

// ============================================================================
// TRACK 4: Linear Payment Stream + Commit-Reveal Auction + Two-Party Escrow
// ============================================================================

contract LinearStream {
    struct Stream {
        address sender;
        address recipient;
        address token;
        uint256 deposit;
        uint256 startTime;
        uint256 stopTime;
        uint256 withdrawn;
        bool canceled;
    }

    uint256 public nextStreamId = 1;
    mapping(uint256 => Stream) public streams;

    event StreamCreated(uint256 indexed streamId, address indexed sender, address indexed recipient, address token, uint256 deposit, uint256 startTime, uint256 stopTime);
    event StreamWithdrawn(uint256 indexed streamId, address indexed recipient, uint256 amount);
    event StreamCanceled(uint256 indexed streamId, address indexed sender, address indexed recipient, uint256 senderRefund, uint256 recipientPayout);

    error InvalidStreamParams();
    error NotAuthorized();
    error StreamAlreadyCanceled();
    error ExceedsWithdrawable(uint256 requested, uint256 available);

    function createStream(
        address recipient,
        address token,
        uint256 deposit,
        uint256 startTime,
        uint256 stopTime
    ) external returns (uint256 streamId) {
        if (recipient == address(0) || token == address(0) || deposit == 0 || stopTime <= startTime) {
            revert InvalidStreamParams();
        }
        require(IERC20Min(token).transferFrom(msg.sender, address(this), deposit), "transferFrom failed");
        streamId = nextStreamId++;
        streams[streamId] = Stream({
            sender: msg.sender,
            recipient: recipient,
            token: token,
            deposit: deposit,
            startTime: startTime,
            stopTime: stopTime,
            withdrawn: 0,
            canceled: false
        });
        emit StreamCreated(streamId, msg.sender, recipient, token, deposit, startTime, stopTime);
    }

    function streamedOf(uint256 streamId) public view returns (uint256) {
        Stream memory s = streams[streamId];
        if (s.deposit == 0 || block.timestamp <= s.startTime) return 0;
        if (block.timestamp >= s.stopTime) return s.deposit;
        return (s.deposit * (block.timestamp - s.startTime)) / (s.stopTime - s.startTime);
    }

    function withdrawableOf(uint256 streamId) public view returns (uint256) {
        Stream memory s = streams[streamId];
        if (s.canceled) return 0;
        uint256 vested = streamedOf(streamId);
        return vested > s.withdrawn ? vested - s.withdrawn : 0;
    }

    function withdrawFromStream(uint256 streamId, uint256 amount) external {
        Stream storage s = streams[streamId];
        if (s.canceled) revert StreamAlreadyCanceled();
        if (msg.sender != s.recipient && msg.sender != s.sender) revert NotAuthorized();
        uint256 avail = withdrawableOf(streamId);
        if (amount == 0 || amount > avail) revert ExceedsWithdrawable(amount, avail);
        s.withdrawn += amount;
        require(IERC20Min(s.token).transfer(s.recipient, amount), "transfer failed");
        emit StreamWithdrawn(streamId, s.recipient, amount);
    }

    function cancelStream(uint256 streamId) external returns (uint256 senderRefund, uint256 recipientPayout) {
        Stream storage s = streams[streamId];
        if (s.canceled) revert StreamAlreadyCanceled();
        if (msg.sender != s.sender && msg.sender != s.recipient) revert NotAuthorized();
        uint256 vested = streamedOf(streamId);
        recipientPayout = vested > s.withdrawn ? vested - s.withdrawn : 0;
        senderRefund = s.deposit - vested;
        s.canceled = true;
        s.withdrawn = vested;
        if (recipientPayout > 0) {
            require(IERC20Min(s.token).transfer(s.recipient, recipientPayout), "recipient transfer failed");
        }
        if (senderRefund > 0) {
            require(IERC20Min(s.token).transfer(s.sender, senderRefund), "sender transfer failed");
        }
        emit StreamCanceled(streamId, s.sender, s.recipient, senderRefund, recipientPayout);
    }
}

contract CommitRevealAuction {
    address public immutable beneficiary;
    uint256 public immutable commitEnd;
    uint256 public immutable revealEnd;

    struct Bid {
        bytes32 commitment;
        uint256 deposit;
        uint256 revealedAmount;
        bool revealed;
        bool refunded;
    }

    mapping(address => Bid) public bids;
    address[] public bidders;
    address public highestBidder;
    uint256 public highestBid;
    bool public finalized;

    event BidCommitted(address indexed bidder, bytes32 commitment, uint256 deposit);
    event BidRevealed(address indexed bidder, uint256 amount, uint256 excessRefund);
    event AuctionFinalized(address indexed winner, uint256 winningBid);
    event LoserRefunded(address indexed bidder, uint256 amount);

    error PhaseClosed();
    error AlreadyCommitted();
    error BadReveal();
    error AlreadyFinalized();

    constructor(address _beneficiary, uint256 _commitDuration, uint256 _revealDuration) {
        beneficiary = _beneficiary;
        commitEnd = block.timestamp + _commitDuration;
        revealEnd = commitEnd + _revealDuration;
    }

    function commitBid(bytes32 commitment) external payable {
        if (block.timestamp > commitEnd) revert PhaseClosed();
        if (bids[msg.sender].commitment != bytes32(0)) revert AlreadyCommitted();
        require(msg.value > 0 && commitment != bytes32(0), "bad commit");
        bids[msg.sender] = Bid({
            commitment: commitment,
            deposit: msg.value,
            revealedAmount: 0,
            revealed: false,
            refunded: false
        });
        bidders.push(msg.sender);
        emit BidCommitted(msg.sender, commitment, msg.value);
    }

    function revealBid(uint256 bidAmount, bytes32 salt) external {
        if (block.timestamp <= commitEnd || block.timestamp > revealEnd) revert PhaseClosed();
        Bid storage b = bids[msg.sender];
        if (b.commitment == bytes32(0) || b.revealed) revert BadReveal();
        bytes32 expected = keccak256(abi.encodePacked(msg.sender, bidAmount, salt));
        if (expected != b.commitment || bidAmount > b.deposit) revert BadReveal();

        b.revealed = true;
        b.revealedAmount = bidAmount;
        uint256 excess = b.deposit - bidAmount;
        b.deposit = bidAmount;

        if (bidAmount > highestBid) {
            highestBid = bidAmount;
            highestBidder = msg.sender;
        }
        if (excess > 0) {
            (bool ok, ) = payable(msg.sender).call{value: excess}("");
            require(ok, "excess refund failed");
        }
        emit BidRevealed(msg.sender, bidAmount, excess);
    }

    function finalize() external {
        if (block.timestamp <= revealEnd) revert PhaseClosed();
        if (finalized) revert AlreadyFinalized();
        finalized = true;

        if (highestBid > 0) {
            (bool ok, ) = payable(beneficiary).call{value: highestBid}("");
            require(ok, "payout failed");
        }
        for (uint256 i = 0; i < bidders.length; i++) {
            address bidder = bidders[i];
            Bid storage b = bids[bidder];
            if (bidder != highestBidder && !b.refunded && b.deposit > 0) {
                uint256 amt = b.deposit;
                b.refunded = true;
                b.deposit = 0;
                (bool ok, ) = payable(bidder).call{value: amt}("");
                require(ok, "loser refund failed");
                emit LoserRefunded(bidder, amt);
            }
        }
        emit AuctionFinalized(highestBidder, highestBid);
    }
}

contract TwoPartyEscrow {
    enum State { Open, Disputed, Released, Resolved }

    struct Escrow {
        address buyer;
        address seller;
        address arbiter;
        uint256 amount;
        State state;
    }

    uint256 public nextEscrowId = 1;
    mapping(uint256 => Escrow) public escrows;

    event EscrowCreated(uint256 indexed id, address indexed buyer, address indexed seller, address arbiter, uint256 amount);
    event EscrowReleased(uint256 indexed id, address indexed seller, uint256 amount);
    event EscrowDisputed(uint256 indexed id, address indexed initiator);
    event EscrowResolved(uint256 indexed id, uint256 sellerAmount, uint256 buyerAmount);

    error NotAuthorized();
    error InvalidState();
    error InvalidBps();

    function createEscrow(address seller, address arbiter) external payable returns (uint256 id) {
        require(seller != address(0) && arbiter != address(0) && msg.value > 0, "bad escrow");
        id = nextEscrowId++;
        escrows[id] = Escrow({
            buyer: msg.sender,
            seller: seller,
            arbiter: arbiter,
            amount: msg.value,
            state: State.Open
        });
        emit EscrowCreated(id, msg.sender, seller, arbiter, msg.value);
    }

    function release(uint256 id) external {
        Escrow storage e = escrows[id];
        if (msg.sender != e.buyer) revert NotAuthorized();
        if (e.state != State.Open) revert InvalidState();
        e.state = State.Released;
        (bool ok, ) = payable(e.seller).call{value: e.amount}("");
        require(ok, "release failed");
        emit EscrowReleased(id, e.seller, e.amount);
    }

    function dispute(uint256 id) external {
        Escrow storage e = escrows[id];
        if (msg.sender != e.buyer && msg.sender != e.seller) revert NotAuthorized();
        if (e.state != State.Open) revert InvalidState();
        e.state = State.Disputed;
        emit EscrowDisputed(id, msg.sender);
    }

    function resolveByArbiter(uint256 id, uint256 sellerBps) external {
        Escrow storage e = escrows[id];
        if (msg.sender != e.arbiter) revert NotAuthorized();
        if (e.state != State.Disputed) revert InvalidState();
        if (sellerBps > 10_000) revert InvalidBps();
        e.state = State.Resolved;
        uint256 sellerAmt = (e.amount * sellerBps) / 10_000;
        uint256 buyerAmt = e.amount - sellerAmt;
        if (sellerAmt > 0) {
            (bool ok1, ) = payable(e.seller).call{value: sellerAmt}("");
            require(ok1, "seller payout failed");
        }
        if (buyerAmt > 0) {
            (bool ok2, ) = payable(e.buyer).call{value: buyerAmt}("");
            require(ok2, "buyer payout failed");
        }
        emit EscrowResolved(id, sellerAmt, buyerAmt);
    }
}
