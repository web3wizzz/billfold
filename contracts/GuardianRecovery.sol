// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MultiSignerERC7913} from "@openzeppelin/contracts/utils/cryptography/signers/MultiSignerERC7913.sol";
import {EIP712} from "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import {SignatureChecker} from "@openzeppelin/contracts/utils/cryptography/SignatureChecker.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {SafeCast} from "@openzeppelin/contracts/utils/math/SafeCast.sol";

/// @title Timelocked guardian recovery for an ERC-7913 signer set
/// @notice Guardians can only add and remove signer keys; recovery cannot execute calls or transfer funds.
/// @dev The inheriting account supplies signer authorization and initializes MultiSignerERC7913.
abstract contract GuardianRecovery is MultiSignerERC7913, EIP712, ReentrancyGuard {
    using SafeCast for uint256;

    /// @notice Maximum number of configured guardians.
    uint256 public constant MAX_GUARDIANS = 7;
    /// @notice Minimum guardian-change and recovery delay, in seconds.
    uint32 public constant MIN_DELAY = 1 days;
    /// @notice Delay used before any guardian configuration has executed, in seconds.
    uint32 public constant DEFAULT_DELAY = 2 days;
    /// @notice Maximum guardian-change and recovery delay, in seconds.
    uint32 public constant MAX_DELAY = 30 days;

    bytes32 private constant _INITIATE_TYPEHASH = keccak256(
        "InitiateRecovery(address guardian,bytes newSigner,bytes[] removeSigners,uint256 nonce,uint256 deadline)"
    );
    bytes32 private constant _SUPPORT_TYPEHASH = keccak256(
        "SupportRecovery(address guardian,uint256 recoveryId,uint256 deadline)"
    );
    bytes32 private constant _CANCEL_RECOVERY_TYPEHASH = keccak256(
        "CancelRecovery(uint256 recoveryId,uint256 deadline)"
    );
    bytes32 private constant _CANCEL_GUARDIAN_CHANGE_TYPEHASH = keccak256(
        "CancelGuardianChange(uint256 changeNonce,uint256 deadline)"
    );

    /// @notice A complete replacement guardian configuration awaiting its current change delay.
    /// @dev executableAt equal to zero means that no change is pending.
    struct PendingGuardianChange {
        address[] guardians;
        uint8 threshold;
        uint32 changeDelay;
        uint32 recoveryDelay;
        uint64 executableAt;
    }

    /// @notice One signer-replacement request and its approval/timelock state.
    /// @dev executableAt stays zero until the guardian threshold is reached; validity also requires id above the floor.
    struct Recovery {
        uint256 id;
        bytes newSigner;
        bytes[] removeSigners;
        uint8 approvals;
        uint64 initiatedAt;
        uint64 executableAt;
        bool active;
    }

    address[] private _guardians;
    uint8 private _guardianThreshold;
    uint32 private _changeDelay = DEFAULT_DELAY;
    uint32 private _recoveryDelay = DEFAULT_DELAY;
    /// @notice Whether an address belongs to the currently executed guardian configuration.
    mapping(address => bool) public isGuardian;
    PendingGuardianChange private _pendingGuardianChange;
    mapping(uint256 id => Recovery) private _recoveries;
    /// @dev Proposals at or below this ID are void, without deleting their historical approvals.
    uint256 private _recoveryFloor;
    /// @dev Counts active proposals above the floor, allowing constant-time guardian-change cancellation.
    uint256 private _activeRecoveryCount;
    mapping(uint256 id => mapping(address guardian => bool)) private _approved;
    /// @notice Monotonically increasing count of successfully initiated recovery requests.
    uint256 public recoveryCount;
    /// @notice Per-guardian replay counter for relayed initiations; another guardian's activity cannot change it.
    mapping(address guardian => uint256) public initiationNonce;
    /// @notice Incremented on every queued guardian change to bind single-signer vetoes to that change.
    uint256 public guardianChangeNonce;

    error GuardianChangeAlreadyPending();
    error NoGuardianChangePending();
    error GuardianChangeNotReady(uint64 executableAt);
    error InvalidGuardianConfiguration();
    error InvalidGuardianDelay();
    error NotGuardian();
    error InvalidRecoveryRequest();
    error RecoveryWouldBreakThreshold();
    error NoActiveRecovery();
    error AlreadySupported();
    error ThresholdAlreadyReached();
    error SignatureExpired();
    error InvalidRecoverySignature();
    error InvalidSignerAuthorization();
    error RecoveryThresholdNotReached();
    error RecoveryNotReady(uint64 executableAt);

    /// @notice Emitted when a signer queues a complete guardian configuration replacement.
    event GuardiansChangeQueued(
        address[] guardians, uint8 threshold, uint32 changeDelay, uint32 recoveryDelay, uint64 executableAt
    );
    /// @notice Emitted when a queued guardian configuration takes effect.
    event GuardiansChangeExecuted(address[] guardians, uint8 threshold, uint32 changeDelay, uint32 recoveryDelay);
    /// @notice Emitted when account authorization or one registered signer cancels the pending guardian configuration.
    event GuardiansChangeCancelled();
    /// @notice Emitted when a guardian initiates recovery and supplies its first approval.
    event RecoveryInitiated(
        uint256 indexed recoveryId, address indexed guardian, bytes newSigner, bytes[] removeSigners, uint64 executableAt
    );
    /// @notice Emitted when another current guardian approves a specific active recovery.
    event RecoverySupported(uint256 indexed recoveryId, address indexed guardian, uint8 approvals, uint64 executableAt);
    /// @notice Emitted when a recovery is cancelled by account authorization, one signer, or an executed guardian change.
    /// @dev Explicit vetoes report msg.sender, including the relayer; the authorizing signer key is checked but not emitted.
    /// A guardian change emits once with recoveryCount and address(this) if any active proposals were voided.
    event RecoveryCancelled(uint256 indexed recoveryId, address indexed cancelledBy);
    /// @notice Emitted after the recovery's signer additions and non-stale removals succeed.
    /// @dev removeSigners is the original requested list, including any skipped stale keys.
    event RecoveryExecuted(uint256 indexed recoveryId, bytes newSigner, bytes[] removeSigners);

    /// @dev Initializes the fixed recovery-signature domain without changing the account constructor API.
    constructor() EIP712("BillfoldAccount", "1") {}

    modifier onlySigner() {
        _checkSigner();
        _;
    }

    /// @dev Must revert unless the caller is authorized to manage the account's signer configuration.
    function _checkSigner() internal view virtual;

    /// @notice Queues a validated guardian replacement using the CURRENT change delay, including initial setup.
    /// @dev Increments guardianChangeNonce so a veto signature cannot cancel a later queued change.
    function queueGuardianChange(
        address[] calldata newGuardians,
        uint8 newThreshold,
        uint32 newChangeDelay,
        uint32 newRecoveryDelay
    ) external onlySigner {
        if (_pendingGuardianChange.executableAt != 0) revert GuardianChangeAlreadyPending();
        _validateGuardianConfiguration(newGuardians, newThreshold, newChangeDelay, newRecoveryDelay);

        uint64 executableAt = _afterDelay(_changeDelay);
        _pendingGuardianChange.guardians = newGuardians;
        _pendingGuardianChange.threshold = newThreshold;
        _pendingGuardianChange.changeDelay = newChangeDelay;
        _pendingGuardianChange.recoveryDelay = newRecoveryDelay;
        _pendingGuardianChange.executableAt = executableAt;
        ++guardianChangeNonce;
        emit GuardiansChangeQueued(newGuardians, newThreshold, newChangeDelay, newRecoveryDelay, executableAt);
    }

    /// @notice Applies a matured guardian change permissionlessly and voids all existing recovery proposals.
    /// @dev If any proposal above the old floor was active, emits one RecoveryCancelled(recoveryCount, address(this)).
    /// This aggregate event uses the highest voided ID, which need not itself have been active.
    function executeGuardianChange() external nonReentrant {
        PendingGuardianChange memory pending = _pendingGuardianChange;
        if (pending.executableAt == 0) revert NoGuardianChangePending();
        if (block.timestamp < pending.executableAt) revert GuardianChangeNotReady(pending.executableAt);
        delete _pendingGuardianChange;

        for (uint256 i; i < _guardians.length; ++i) {
            delete isGuardian[_guardians[i]];
        }
        _guardians = pending.guardians;
        for (uint256 i; i < pending.guardians.length; ++i) {
            isGuardian[pending.guardians[i]] = true;
        }
        _guardianThreshold = pending.threshold;
        _changeDelay = pending.changeDelay;
        _recoveryDelay = pending.recoveryDelay;
        _recoveryFloor = recoveryCount;
        if (_activeRecoveryCount != 0) {
            _activeRecoveryCount = 0;
            emit RecoveryCancelled(recoveryCount, address(this));
        }
        emit GuardiansChangeExecuted(pending.guardians, pending.threshold, pending.changeDelay, pending.recoveryDelay);
    }

    /// @notice Cancels the pending guardian change using the account's signer authorization hook.
    function cancelGuardianChange() external onlySigner {
        if (_pendingGuardianChange.executableAt == 0) revert NoGuardianChangePending();
        delete _pendingGuardianChange;
        emit GuardiansChangeCancelled();
    }

    /// @notice Relays one currently registered signer's veto of the pending guardian change, without an account threshold.
    /// @dev Checks the inclusive deadline and current guardianChangeNonce; the authorizing key is checked but not emitted.
    function cancelGuardianChangeBySigner(bytes calldata signer, uint256 deadline, bytes calldata signature)
        external nonReentrant
    {
        if (block.timestamp > deadline) revert SignatureExpired();
        _checkSignerAuthorization(cancelGuardianChangeDigest(guardianChangeNonce, deadline), signer, signature);
        if (_pendingGuardianChange.executableAt == 0) revert NoGuardianChangePending();
        delete _pendingGuardianChange;
        emit GuardiansChangeCancelled();
    }

    /// @notice Initiates an independent recovery proposal as a current guardian, without replacing any other proposal.
    function initiateRecovery(bytes calldata newSigner, bytes[] calldata removeSigners)
        external nonReentrant returns (uint256 recoveryId)
    {
        return _initiate(msg.sender, newSigner, removeSigners);
    }

    /// @notice Approves the specified active proposal as a current guardian; the threshold-reaching approval starts its delay.
    function supportRecovery(uint256 recoveryId) external nonReentrant {
        _support(msg.sender, recoveryId);
    }

    /// @notice Relays a current guardian's EIP-712 initiation signature bound to that guardian's initiationNonce and a deadline.
    /// @dev Creates an independent proposal. Supports EOA and ERC-1271 guardians; the relayer receives no authority or funds.
    function initiateRecoveryBySig(
        address guardian,
        bytes calldata newSigner,
        bytes[] calldata removeSigners,
        uint256 deadline,
        bytes calldata signature
    ) external nonReentrant returns (uint256 recoveryId) {
        if (block.timestamp > deadline) revert SignatureExpired();
        if (!isGuardian[guardian]) revert NotGuardian();
        bytes32 digest = initiateRecoveryDigest(guardian, newSigner, removeSigners, initiationNonce[guardian], deadline);
        if (!SignatureChecker.isValidSignatureNow(guardian, digest, signature)) revert InvalidRecoverySignature();
        ++initiationNonce[guardian];
        return _initiate(guardian, newSigner, removeSigners);
    }

    /// @notice Relays a current guardian's EIP-712 approval signature for a specific active proposal and deadline.
    /// @dev Supports EOA and ERC-1271 guardians without requiring the guardian to fund gas.
    function supportRecoveryBySig(
        address guardian, uint256 recoveryId, uint256 deadline, bytes calldata signature
    ) external nonReentrant {
        if (block.timestamp > deadline) revert SignatureExpired();
        if (!isGuardian[guardian]) revert NotGuardian();
        bytes32 digest = supportRecoveryDigest(guardian, recoveryId, deadline);
        if (!SignatureChecker.isValidSignatureNow(guardian, digest, signature)) revert InvalidRecoverySignature();
        _support(guardian, recoveryId);
    }

    /// @notice Cancels one active proposal using account authorization, including during its threshold-approved delay.
    /// @dev Emits RecoveryCancelled with cancelledBy equal to msg.sender.
    function cancelRecovery(uint256 recoveryId) external onlySigner {
        _cancelRecovery(recoveryId);
    }

    /// @notice Relays one currently registered signer's veto of an active proposal, without an account threshold.
    /// @dev Checks the inclusive deadline. cancelledBy is the relayer msg.sender; the authorizing key is checked but not emitted.
    function cancelRecoveryBySigner(
        uint256 recoveryId, bytes calldata signer, uint256 deadline, bytes calldata signature
    ) external nonReentrant {
        if (block.timestamp > deadline) revert SignatureExpired();
        _checkSignerAuthorization(cancelRecoveryDigest(recoveryId, deadline), signer, signature);
        _cancelRecovery(recoveryId);
    }

    /// @notice Executes a matured proposal permissionlessly, adding first and skipping already-removed signer keys.
    /// @dev Only calls internal signer mutators, preserves the signer threshold, and consumes the request first.
    /// Successful execution voids all proposals initiated so far; proposals initiated later remain valid.
    function executeRecovery(uint256 recoveryId) external nonReentrant {
        if (recoveryId <= _recoveryFloor) revert NoActiveRecovery();
        Recovery memory request = _recoveries[recoveryId];
        if (!request.active) revert NoActiveRecovery();
        if (request.executableAt == 0) revert RecoveryThresholdNotReached();
        if (block.timestamp < request.executableAt) revert RecoveryNotReady(request.executableAt);
        delete _recoveries[recoveryId];

        bytes[] memory signer = new bytes[](1);
        if (!isSigner(request.newSigner)) {
            signer[0] = request.newSigner;
            _addSigners(signer);
        }
        for (uint256 i; i < request.removeSigners.length; ++i) {
            if (isSigner(request.removeSigners[i])) {
                signer[0] = request.removeSigners[i];
                _removeSigners(signer);
            }
        }
        _recoveryFloor = recoveryCount;
        _activeRecoveryCount = 0;
        emit RecoveryExecuted(request.id, request.newSigner, request.removeSigners);
    }

    /// @notice Returns the full EIP-712 initiation digest; use initiationNonce(guardian) for a live signature.
    /// @dev Each bytes-array element is hashed separately before concatenation and hashing, per EIP-712.
    function initiateRecoveryDigest(
        address guardian,
        bytes memory newSigner,
        bytes[] memory removeSigners,
        uint256 nonce,
        uint256 deadline
    ) public view returns (bytes32) {
        bytes32[] memory hashes = new bytes32[](removeSigners.length);
        for (uint256 i; i < removeSigners.length; ++i) {
            hashes[i] = keccak256(removeSigners[i]);
        }
        return _hashTypedDataV4(keccak256(abi.encode(
            _INITIATE_TYPEHASH,
            guardian,
            keccak256(newSigner),
            keccak256(abi.encodePacked(hashes)),
            nonce,
            deadline
        )));
    }

    /// @notice Returns the full EIP-712 support digest for this account and chain.
    function supportRecoveryDigest(address guardian, uint256 recoveryId, uint256 deadline)
        public view returns (bytes32)
    {
        return _hashTypedDataV4(keccak256(abi.encode(_SUPPORT_TYPEHASH, guardian, recoveryId, deadline)));
    }

    /// @notice Returns the EIP-712 single-signer recovery-veto digest for this account and chain.
    function cancelRecoveryDigest(uint256 recoveryId, uint256 deadline) public view returns (bytes32) {
        return _hashTypedDataV4(keccak256(abi.encode(_CANCEL_RECOVERY_TYPEHASH, recoveryId, deadline)));
    }

    /// @notice Returns the EIP-712 single-signer guardian-change-veto digest; use the pending guardianChangeNonce().
    function cancelGuardianChangeDigest(uint256 changeNonce, uint256 deadline) public view returns (bytes32) {
        return _hashTypedDataV4(keccak256(abi.encode(_CANCEL_GUARDIAN_CHANGE_TYPEHASH, changeNonce, deadline)));
    }

    /// @notice Returns the current guardians and their approval threshold, initially empty and zero.
    function getGuardians() external view returns (address[] memory guardians, uint8 threshold) {
        return (_guardians, _guardianThreshold);
    }

    /// @notice Returns the current guardian-change delay, initially DEFAULT_DELAY.
    function guardianChangeDelay() external view returns (uint32) {
        return _changeDelay;
    }

    /// @notice Returns the current recovery delay, initially DEFAULT_DELAY.
    function recoveryDelay() external view returns (uint32) {
        return _recoveryDelay;
    }

    /// @notice Returns the pending change; executableAt is zero when none is pending.
    function getPendingGuardianChange() external view returns (PendingGuardianChange memory) {
        return _pendingGuardianChange;
    }

    /// @notice Returns the specified active proposal, or an empty struct if void, absent, cancelled, or executed.
    function getRecovery(uint256 recoveryId) external view returns (Recovery memory request) {
        if (recoveryId > _recoveryFloor && _recoveries[recoveryId].active) {
            request = _recoveries[recoveryId];
        }
    }

    /// @notice Returns whether a guardian approved a recovery ID, retaining history after cancellation or execution.
    /// @dev Also retains history for floor-voided proposals; this is not a proposal-validity check. Use getRecovery for validity.
    function hasSupported(uint256 recoveryId, address guardian) external view returns (bool) {
        return _approved[recoveryId][guardian];
    }

    /// @dev Validates one currently registered ERC-7913 signer without applying the account's signature threshold.
    function _checkSignerAuthorization(bytes32 digest, bytes calldata signer, bytes calldata signature) private view {
        bytes[] memory signers = new bytes[](1);
        bytes[] memory signatures = new bytes[](1);
        signers[0] = signer;
        signatures[0] = signature;
        if (!_validateSignatures(digest, signers, signatures)) revert InvalidSignerAuthorization();
    }

    function _cancelRecovery(uint256 recoveryId) private {
        if (recoveryId <= _recoveryFloor || !_recoveries[recoveryId].active) revert NoActiveRecovery();
        delete _recoveries[recoveryId];
        --_activeRecoveryCount;
        emit RecoveryCancelled(recoveryId, msg.sender);
    }

    function _validateGuardianConfiguration(
        address[] calldata guardians, uint8 required, uint32 changeDelay, uint32 recoveryDelay_
    ) private view {
        uint256 length = guardians.length;
        if (length > MAX_GUARDIANS) revert InvalidGuardianConfiguration();
        if (length == 0 ? required != 0 : required == 0 || required > length) {
            revert InvalidGuardianConfiguration();
        }
        if (changeDelay < MIN_DELAY || changeDelay > MAX_DELAY
            || recoveryDelay_ < MIN_DELAY || recoveryDelay_ > MAX_DELAY) {
            revert InvalidGuardianDelay();
        }
        for (uint256 i; i < length; ++i) {
            if (guardians[i] == address(0) || guardians[i] == address(this)) {
                revert InvalidGuardianConfiguration();
            }
            for (uint256 j; j < i; ++j) {
                if (guardians[j] == guardians[i]) revert InvalidGuardianConfiguration();
            }
        }
    }

    function _initiate(address guardian, bytes calldata newSigner, bytes[] calldata removeSigners)
        internal returns (uint256 recoveryId)
    {
        if (!isGuardian[guardian]) revert NotGuardian();
        _validateRecoveryRequest(newSigner, removeSigners);

        recoveryId = ++recoveryCount;
        Recovery storage request = _recoveries[recoveryId];
        request.id = recoveryId;
        request.newSigner = newSigner;
        for (uint256 i; i < removeSigners.length; ++i) {
            request.removeSigners.push(removeSigners[i]);
        }
        request.approvals = 1;
        request.initiatedAt = block.timestamp.toUint64();
        request.active = true;
        ++_activeRecoveryCount;
        _approved[recoveryId][guardian] = true;
        if (request.approvals >= _guardianThreshold) {
            request.executableAt = _afterDelay(_recoveryDelay);
        }
        emit RecoveryInitiated(recoveryId, guardian, newSigner, removeSigners, request.executableAt);
    }

    function _support(address guardian, uint256 recoveryId) internal {
        if (!isGuardian[guardian]) revert NotGuardian();
        Recovery storage request = _recoveries[recoveryId];
        if (recoveryId <= _recoveryFloor || !request.active) revert NoActiveRecovery();
        if (_approved[recoveryId][guardian]) revert AlreadySupported();
        if (request.executableAt != 0) revert ThresholdAlreadyReached();

        _approved[recoveryId][guardian] = true;
        ++request.approvals;
        if (request.approvals >= _guardianThreshold) {
            request.executableAt = _afterDelay(_recoveryDelay);
        }
        emit RecoverySupported(recoveryId, guardian, request.approvals, request.executableAt);
    }

    function _validateRecoveryRequest(bytes calldata newSigner, bytes[] calldata removeSigners) private view {
        if (newSigner.length < 20 || isSigner(newSigner)) revert InvalidRecoveryRequest();
        for (uint256 i; i < removeSigners.length; ++i) {
            if (!isSigner(removeSigners[i])) revert InvalidRecoveryRequest();
            bytes32 signerHash = keccak256(removeSigners[i]);
            for (uint256 j; j < i; ++j) {
                if (keccak256(removeSigners[j]) == signerHash) revert InvalidRecoveryRequest();
            }
        }
        if (getSignerCount() + 1 - removeSigners.length < threshold()) revert RecoveryWouldBreakThreshold();
    }

    function _afterDelay(uint32 delay) private view returns (uint64) {
        return (block.timestamp + delay).toUint64();
    }
}
