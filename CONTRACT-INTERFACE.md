# Billfold contract interface (handoff for the frontend team)

Network: **Arc Testnet** (chain ID `5042002`, RPC `https://rpc.testnet.arc.io`, explorer https://explorer.testnet.arc.io).
This interface is **stable**. No signature, event or struct changes without telling the frontend team first.

## Deployed addresses (Arc Testnet)

| Contract | Address |
| --- | --- |
| SubscriptionManager | `0xf260a0e00791d5a1c235cee6b56dc1b618698151` |
| ReceiptRegistry (created by SubscriptionManager, read `receipts()`) | `0x1B5AfE0fef5fCca13636a8FFB83191e05492a1AF` |
| BillfoldAccountFactory (with guardian recovery) | `0x6c6ed78b733d27f7194791ba904f14cf236b38d3` |
| WebAuthn verifier (created by the factory, read `webAuthnVerifier()`) | `0xb29876Bcf0371e38425BF6164FC3EAa2eF730Ebd` |
| ERC-4337 EntryPoint v0.7 (pre-existing on Arc) | `0x0000000071727De22E5E9d8BAf0edAc6f37da032` |
| USDC (ERC-20 view, 6 decimals) | `0x3600000000000000000000000000000000000000` |

`BillfoldAccount` has no fixed address: every user gets their own, created by the factory.

**Superseded (accounts created here have NO recovery, do not use):** factory `0x61064d4482df7551ea0fe71af1dff42c3d51d10c`, verifier `0x37dc5856009AdB7A3AC0EAF2781aA2def811527a`.
Account addresses differ between the two factories (the account bytecode changed), and passkeys registered against the old verifier are not valid on the new one. SubscriptionManager and ReceiptRegistry are unchanged and shared by both.
Full ABI JSON files live in `contracts/abi/` (`SubscriptionManager.json`, `BillfoldAccount.json`, `BillfoldAccountFactory.json`, `ReceiptRegistry.json`) and are also embedded at the bottom of this file.

## Arc rules the frontend must respect

- USDC amounts in every Billfold contract are the **6-decimal ERC-20 view**. Never mix them with the 18-decimal native gas balance (same pool of money, 10^12 apart). Show one USDC balance.
- Gas is USDC. The ERC-4337 `maxFeePerGas` must be at least 20 gwei on Arc. A bundler and paymaster (Pimlico is the one Arc documents) are needed for gasless UX.
- Subscribing needs a USDC allowance to `SubscriptionManager`. Always send `USDC.approve(manager, amount)` and `subscribe(planId)` together in one `executeBatch`.

## Structs and enums

```solidity
// SubscriptionManager
struct Plan { address merchant; address token; uint96 amount; uint32 interval; bool paused; }
struct Subscription { uint256 planId; address subscriber; uint64 nextChargeAt; uint64 lastChargedAt; bool active; }
enum ChargeFailReason { InsufficientBalance /*0*/, InsufficientAllowance /*1*/, TransferFailed /*2*/ }
// BillfoldAccount
struct Call { address target; uint256 value; bytes data; }
// BillfoldAccount: guardian recovery
struct PendingGuardianChange { address[] guardians; uint8 threshold; uint32 changeDelay; uint32 recoveryDelay; uint64 executableAt; } // executableAt == 0: none pending
struct Recovery { uint256 id; bytes newSigner; bytes[] removeSigners; uint8 approvals; uint64 initiatedAt; uint64 executableAt; bool active; } // executableAt == 0 until the guardian threshold is reached
```

Constants: `MIN_INTERVAL = 60` seconds, `MAX_INTERVAL = 365 days`. Account recovery constants: `MAX_GUARDIANS = 7`, `MIN_DELAY = 1 days`, `DEFAULT_DELAY = 2 days`, `MAX_DELAY = 30 days`. Plan and subscription IDs start at 1; `0` means "none".
`Receipt.kind`: `0` = direct payment through `ReceiptRegistry.pay`, `1` = subscription charge.

## Behaviour the UI can rely on

- `subscribe` moves no money. The first charge is due immediately (`nextChargeAt = now`). Anyone (a keeper) calls `charge` or `chargeBatch`.
- `charge(subId)` reverts for: inactive subscription (`SubscriptionNotActive`), paused plan (`PlanIsPaused`), early or repeat charge (`NotDueYet(nextChargeAt)`). Low balance or allowance does **not** revert: it emits `ChargeFailed` and returns `false`; the schedule is untouched and the charge can be retried.
- `chargeBatch(ids)` never reverts because of one subscription. It skips inactive, paused and not-due entries silently and emits `ChargeFailed` for funding failures.
- After a successful charge `nextChargeAt = now + interval` (no catch-up billing for missed periods).
- Plans are immutable (token, amount, interval, merchant). Only `paused` can change, and only by the merchant. To change a price, create a new plan.
- Only one active subscription per (subscriber, plan). Cancel is subscriber-only and always works, even when the plan or protocol is paused.
- Every successful subscription charge emits both `SubscriptionManager.Charged` and `ReceiptRegistry.Receipt` (kind 1, `ref = bytes32(subId)`). Direct payments emit `Receipt` kind 0.
- Protocol owner can only `pause()` / `unpause()` (blocks createPlan, subscribe, charge, chargeBatch; never cancel). Ownership transfer is two-step, renounce is disabled.
- Only tokens in the constructor allowlist can be used (Arc USDC only, immutable).

## Passkey account flow (BillfoldAccount)

1. Get the passkey public key `(qx, qy)` from the WebAuthn registration (P-256).
2. Counterfactual address: `factory.getAddress(qx, qy, salt)`. Fund it with USDC.
3. First UserOperation `initCode` = factory address ++ `createAccount(qx, qy, salt)` calldata (idempotent).
4. `signature` of a UserOperation = `abi.encode(bytes[] signers, bytes[] signatures)` where `signers = [factory.signerKey(qx, qy)]` (that is `webAuthnVerifier ++ qx ++ qy`) and `signatures = [abi.encode(WebAuthnAuth)]` with
   `WebAuthnAuth { bytes32 r; bytes32 s; uint256 challengeIndex; uint256 typeIndex; bytes authenticatorData; string clientDataJSON }`.
   The WebAuthn **challenge is the raw 32-byte `userOpHash`** (base64url in `clientDataJSON`). The authenticator must set the UP and UV flags. `s` must be low-s normalised.
5. Execution is only possible through the EntryPoint (or the account itself): `execute(target, value, data)` and `executeBatch(Call[])`.
6. Signer management: `addSigners(bytes[])`, `removeSigners(bytes[])`, `setThreshold(uint64)`. A signer is an ERC-7913 key (`verifier ++ key`). Add a backup passkey early and set up guardians (next section).

## Guardian social recovery (BillfoldAccount)

Existing account functions and signatures are unchanged. Recovery can only add or remove signers. It cannot move funds, call other contracts, change the signer threshold, or change guardians. There is no admin.

**Guardians.** Up to 7 addresses and a threshold M (1 to N). A guardian is an EOA (including a secp256k1 recovery-phrase address) or a smart account (ERC-1271). A recovery phrase is just one more guardian, so a single phrase guardian with M = 1 works.

**Setting guardians (owner = any registered signer, via the normal UserOperation path).**
1. `queueGuardianChange(guardians, threshold, changeDelay, recoveryDelay)`. Every change is timelocked by the CURRENT `guardianChangeDelay()` (48h until configured), including the first setup. Delays must be 1 to 30 days. An empty list with threshold 0 disables recovery.
2. After the delay anyone calls `executeGuardianChange()`. The new delays apply from then on. Executing voids all open recovery proposals.
3. Veto: `cancelGuardianChange()` (through the account), or one registered signer signs `cancelGuardianChangeDigest(guardianChangeNonce(), deadline)` and anyone relays `cancelGuardianChangeBySigner(signer, deadline, signature)`. `signer` is the ERC-7913 key (for a passkey: `factory.signerKey(qx, qy)`), `signature` is that key's signature over the digest (WebAuthn: the digest is the challenge). This works even when the account threshold is above 1.

**Recovery flow.**
1. A guardian calls `initiateRecovery(newSigner, removeSigners)` and gets a `recoveryId`. Each call is an independent proposal: nobody can erase another guardian's approvals. `newSigner` and `removeSigners` are ERC-7913 keys (`verifier ++ key`, or a 20-byte address). The initiator counts as the first approval.
2. Other guardians call `supportRecovery(recoveryId)`. When approvals reach the threshold, `executableAt = now + recoveryDelay()` is set (visible in `getRecovery(recoveryId)` and the `RecoveryInitiated` / `RecoverySupported` events).
3. After `executableAt` anyone calls `executeRecovery(recoveryId)`. It adds `newSigner` first, then removes the listed old signers that are still signers. The account can never end up with zero signers. Executing voids every earlier proposal.
4. Veto at any time: `cancelRecovery(recoveryId)` (through the account), or one registered signer signs `cancelRecoveryDigest(recoveryId, deadline)` and anyone relays `cancelRecoveryBySigner(recoveryId, signer, deadline, signature)`.

**Gasless guardian actions (needed for a recovery phrase, which holds no USDC for gas).** The guardian signs EIP-712 typed data and any relayer submits it. Domain: name `BillfoldAccount`, version `1`, chain 5042002, verifyingContract = the account (`eip712Domain()` returns it). Use the digest views to build or check what to sign.
- `initiateRecoveryBySig(guardian, newSigner, removeSigners, deadline, signature)`. Type `InitiateRecovery(address guardian,bytes newSigner,bytes[] removeSigners,uint256 nonce,uint256 deadline)`, with `nonce = initiationNonce(guardian)` (per guardian, so other guardians cannot invalidate it). Digest view: `initiateRecoveryDigest(guardian, newSigner, removeSigners, nonce, deadline)`.
- `supportRecoveryBySig(guardian, recoveryId, deadline, signature)`. Type `SupportRecovery(address guardian,uint256 recoveryId,uint256 deadline)`. Digest view: `supportRecoveryDigest(guardian, recoveryId, deadline)`.
- EOA guardians sign the digest with ECDSA (no prefix). Smart-account guardians are checked with ERC-1271 and must be deployed.
- Deadlines are inclusive timestamps.

**Rules the UI can rely on.** A guardian removed by an executed change cannot initiate or support (`NotGuardian`). Support is rejected once a proposal reached its threshold (`ThresholdAlreadyReached`). Executing twice reverts (`NoActiveRecovery`). Executing early reverts `RecoveryNotReady(executableAt)`. A change or recovery that is void, cancelled or executed reads as empty from `getRecovery`. Recovery fails with `RecoveryWouldBreakThreshold` if removals would leave fewer signers than the account threshold. `cancelRecovery`, `cancelGuardianChange`, `queueGuardianChange` need the account's normal signature threshold; the `...BySigner` vetoes need only one registered signer.

Events: `GuardiansChangeQueued`, `GuardiansChangeExecuted`, `GuardiansChangeCancelled`, `RecoveryInitiated`, `RecoverySupported`, `RecoveryCancelled`, `RecoveryExecuted`. `RecoveryCancelled(recoveryCount, account)` emitted by `executeGuardianChange` is one aggregate event for all proposals it voided.

---

## SubscriptionManager

Constructor: `constructor(address owner_, address[] allowedTokens_)`

**State-changing functions**

- `acceptOwnership()`
- `cancel(uint256 subId)`
- `charge(uint256 subId) returns (bool charged)`
- `chargeBatch(uint256[] subIds) returns (uint256 chargedCount)`
- `createPlan(address token, uint96 amount, uint32 interval) returns (uint256 planId)`
- `pause()`
- `renounceOwnership()`
- `setPlanPaused(uint256 planId, bool paused_)`
- `subscribe(uint256 planId) returns (uint256 subId)`
- `transferOwnership(address newOwner)`
- `unpause()`

**Read-only functions**

- `MAX_INTERVAL() returns (uint32)`
- `MIN_INTERVAL() returns (uint32)`
- `getPlan(uint256 planId) returns ((address,address,uint96,uint32,bool))`
- `getSubscription(uint256 subId) returns ((uint256,address,uint64,uint64,bool))`
- `isDue(uint256 subId) returns (bool)`
- `isTokenAllowed(address token) returns (bool)`
- `owner() returns (address)`
- `paused() returns (bool)`
- `pendingOwner() returns (address)`
- `planCount() returns (uint256)`
- `receipts() returns (address)`
- `subscriptionCount() returns (uint256)`
- `subscriptionOf(address subscriber, uint256 planId) returns (uint256)`

**Events**

- `Cancelled(uint256 indexed subId, uint256 indexed planId, address indexed subscriber)`
- `ChargeFailed(uint256 indexed subId, uint256 indexed planId, address indexed subscriber, uint8 reason)`
- `Charged(uint256 indexed subId, uint256 indexed planId, address indexed subscriber, address merchant, address token, uint256 amount, uint64 nextChargeAt)`
- `OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner)`
- `OwnershipTransferred(address indexed previousOwner, address indexed newOwner)`
- `Paused(address account)`
- `PlanCreated(uint256 indexed planId, address indexed merchant, address token, uint96 amount, uint32 interval)`
- `PlanPausedSet(uint256 indexed planId, bool paused)`
- `Subscribed(uint256 indexed subId, uint256 indexed planId, address indexed subscriber, uint64 nextChargeAt)`
- `Unpaused(address account)`

**Errors**

- `AlreadySubscribed(uint256 subId)`
- `EnforcedPause()`
- `ExpectedPause()`
- `InvalidAmount()`
- `InvalidInterval(uint32 interval)`
- `InvalidToken(address token)`
- `NotDueYet(uint64 nextChargeAt)`
- `NotPlanMerchant()`
- `NotSubscriber()`
- `OwnableInvalidOwner(address owner)`
- `OwnableUnauthorizedAccount(address account)`
- `OwnershipRenunciationDisabled()`
- `PlanIsPaused()`
- `PlanNotFound(uint256 planId)`
- `ReentrancyGuardReentrantCall()`
- `SubscriptionNotActive()`
- `TimestampOutOfRange()`
- `TokenNotAllowed(address token)`

## BillfoldAccount

Constructor: `constructor(address entryPoint_, bytes[] initialSigners, uint64 initialThreshold)`

**State-changing functions**

- `addSigners(bytes[] signers)`
- `cancelGuardianChange()`
- `cancelGuardianChangeBySigner(bytes signer, uint256 deadline, bytes signature)`
- `cancelRecovery(uint256 recoveryId)`
- `cancelRecoveryBySigner(uint256 recoveryId, bytes signer, uint256 deadline, bytes signature)`
- `execute(address target, uint256 value, bytes data) returns (bytes)`
- `executeBatch((address,uint256,bytes)[] calls)`
- `executeGuardianChange()`
- `executeRecovery(uint256 recoveryId)`
- `initiateRecovery(bytes newSigner, bytes[] removeSigners) returns (uint256 recoveryId)`
- `initiateRecoveryBySig(address guardian, bytes newSigner, bytes[] removeSigners, uint256 deadline, bytes signature) returns (uint256 recoveryId)`
- `queueGuardianChange(address[] newGuardians, uint8 newThreshold, uint32 newChangeDelay, uint32 newRecoveryDelay)`
- `removeSigners(bytes[] signers)`
- `setThreshold(uint64 newThreshold)`
- `supportRecovery(uint256 recoveryId)`
- `supportRecoveryBySig(address guardian, uint256 recoveryId, uint256 deadline, bytes signature)`
- `validateUserOp((address,uint256,bytes,bytes,bytes32,uint256,bytes32,bytes,bytes) userOp, bytes32 userOpHash, uint256 missingAccountFunds) returns (uint256)`

**Read-only functions**

- `DEFAULT_DELAY() returns (uint32)`
- `MAX_DELAY() returns (uint32)`
- `MAX_GUARDIANS() returns (uint256)`
- `MIN_DELAY() returns (uint32)`
- `cancelGuardianChangeDigest(uint256 changeNonce, uint256 deadline) returns (bytes32)`
- `cancelRecoveryDigest(uint256 recoveryId, uint256 deadline) returns (bytes32)`
- `eip712Domain() returns (bytes1 fields, string name, string version, uint256 chainId, address verifyingContract, bytes32 salt, uint256[] extensions)`
- `entryPoint() returns (address)`
- `getGuardians() returns (address[] guardians, uint8 threshold)`
- `getNonce(uint192 key) returns (uint256)`
- `getNonce() returns (uint256)`
- `getPendingGuardianChange() returns ((address[],uint8,uint32,uint32,uint64))`
- `getRecovery(uint256 recoveryId) returns ((uint256,bytes,bytes[],uint8,uint64,uint64,bool) request)`
- `getSignerCount() returns (uint256)`
- `getSigners(uint64 start, uint64 end) returns (bytes[])`
- `guardianChangeDelay() returns (uint32)`
- `guardianChangeNonce() returns (uint256)`
- `hasSupported(uint256 recoveryId, address guardian) returns (bool)`
- `initiateRecoveryDigest(address guardian, bytes newSigner, bytes[] removeSigners, uint256 nonce, uint256 deadline) returns (bytes32)`
- `initiationNonce(address guardian) returns (uint256)`
- `isGuardian(address) returns (bool)`
- `isSigner(bytes signer) returns (bool)`
- `recoveryCount() returns (uint256)`
- `recoveryDelay() returns (uint32)`
- `supportRecoveryDigest(address guardian, uint256 recoveryId, uint256 deadline) returns (bytes32)`
- `threshold() returns (uint64)`

**Events**

- `EIP712DomainChanged()`
- `ERC7913SignerAdded(bytes indexed signers)`
- `ERC7913SignerRemoved(bytes indexed signers)`
- `ERC7913ThresholdSet(uint64 threshold)`
- `GuardiansChangeCancelled()`
- `GuardiansChangeExecuted(address[] guardians, uint8 threshold, uint32 changeDelay, uint32 recoveryDelay)`
- `GuardiansChangeQueued(address[] guardians, uint8 threshold, uint32 changeDelay, uint32 recoveryDelay, uint64 executableAt)`
- `RecoveryCancelled(uint256 indexed recoveryId, address indexed cancelledBy)`
- `RecoveryExecuted(uint256 indexed recoveryId, bytes newSigner, bytes[] removeSigners)`
- `RecoveryInitiated(uint256 indexed recoveryId, address indexed guardian, bytes newSigner, bytes[] removeSigners, uint64 executableAt)`
- `RecoverySupported(uint256 indexed recoveryId, address indexed guardian, uint8 approvals, uint64 executableAt)`

**Errors**

- `AccountUnauthorized(address sender)`
- `AlreadySupported()`
- `FailedCall()`
- `GuardianChangeAlreadyPending()`
- `GuardianChangeNotReady(uint64 executableAt)`
- `InvalidEntryPoint()`
- `InvalidGuardianConfiguration()`
- `InvalidGuardianDelay()`
- `InvalidRecoveryRequest()`
- `InvalidRecoverySignature()`
- `InvalidShortString()`
- `InvalidSignerAuthorization()`
- `MultiSignerERC7913AlreadyExists(bytes signer)`
- `MultiSignerERC7913InvalidSigner(bytes signer)`
- `MultiSignerERC7913NonexistentSigner(bytes signer)`
- `MultiSignerERC7913UnreachableThreshold(uint64 signers, uint64 threshold)`
- `MultiSignerERC7913ZeroThreshold()`
- `NoActiveRecovery()`
- `NoGuardianChangePending()`
- `NotGuardian()`
- `RecoveryNotReady(uint64 executableAt)`
- `RecoveryThresholdNotReached()`
- `RecoveryWouldBreakThreshold()`
- `ReentrancyGuardReentrantCall()`
- `SafeCastOverflowedUintDowncast(uint8 bits, uint256 value)`
- `SignatureExpired()`
- `StringTooLong(string str)`
- `ThresholdAlreadyReached()`

## BillfoldAccountFactory

Constructor: `constructor(address entryPoint_)`

**State-changing functions**

- `createAccount(bytes32 qx, bytes32 qy, bytes32 salt) returns (address)`

**Read-only functions**

- `getAddress(bytes32 qx, bytes32 qy, bytes32 salt) returns (address)`
- `signerKey(bytes32 qx, bytes32 qy) returns (bytes)`
- `webAuthnVerifier() returns (address)`

**Events**

- `AccountCreated(address indexed account, bytes32 qx, bytes32 qy, bytes32 salt)`

**Errors**

- `Create2EmptyBytecode()`
- `FailedDeployment()`
- `InsufficientBalance(uint256 balance, uint256 needed)`
- `InvalidEntryPoint()`
- `ReentrancyGuardReentrantCall()`

## ReceiptRegistry

Constructor: `constructor(address subscriptionManager_)`

**State-changing functions**

- `pay(address token, address merchant, uint256 amount, bytes32 ref) returns (uint256 receiptId)`
- `recordSubscriptionCharge(address payer, address merchant, address token, uint256 amount, bytes32 ref) returns (uint256 receiptId)`

**Read-only functions**

- `receiptCount() returns (uint256)`
- `subscriptionManager() returns (address)`

**Events**

- `Receipt(uint256 indexed receiptId, address indexed payer, address indexed merchant, address token, uint256 amount, bytes32 ref, uint8 kind)`

**Errors**

- `InvalidAmount()`
- `InvalidMerchant(address merchant)`
- `InvalidSubscriptionManager()`
- `NotSubscriptionManager()`
- `ReentrancyGuardReentrantCall()`
- `SafeERC20FailedOperation(address token)`
- `TokenNotAllowed(address token)`

---

## Full ABI JSON

### SubscriptionManager

```json
[
  {
    "type": "constructor",
    "inputs": [
      {
        "name": "owner_",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "allowedTokens_",
        "type": "address[]",
        "internalType": "address[]"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "MAX_INTERVAL",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint32",
        "internalType": "uint32"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "MIN_INTERVAL",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint32",
        "internalType": "uint32"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "acceptOwnership",
    "inputs": [],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "cancel",
    "inputs": [
      {
        "name": "subId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "charge",
    "inputs": [
      {
        "name": "subId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [
      {
        "name": "charged",
        "type": "bool",
        "internalType": "bool"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "chargeBatch",
    "inputs": [
      {
        "name": "subIds",
        "type": "uint256[]",
        "internalType": "uint256[]"
      }
    ],
    "outputs": [
      {
        "name": "chargedCount",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "createPlan",
    "inputs": [
      {
        "name": "token",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "amount",
        "type": "uint96",
        "internalType": "uint96"
      },
      {
        "name": "interval",
        "type": "uint32",
        "internalType": "uint32"
      }
    ],
    "outputs": [
      {
        "name": "planId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "getPlan",
    "inputs": [
      {
        "name": "planId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "tuple",
        "internalType": "struct SubscriptionManager.Plan",
        "components": [
          {
            "name": "merchant",
            "type": "address",
            "internalType": "address"
          },
          {
            "name": "token",
            "type": "address",
            "internalType": "address"
          },
          {
            "name": "amount",
            "type": "uint96",
            "internalType": "uint96"
          },
          {
            "name": "interval",
            "type": "uint32",
            "internalType": "uint32"
          },
          {
            "name": "paused",
            "type": "bool",
            "internalType": "bool"
          }
        ]
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "getSubscription",
    "inputs": [
      {
        "name": "subId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "tuple",
        "internalType": "struct SubscriptionManager.Subscription",
        "components": [
          {
            "name": "planId",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "subscriber",
            "type": "address",
            "internalType": "address"
          },
          {
            "name": "nextChargeAt",
            "type": "uint64",
            "internalType": "uint64"
          },
          {
            "name": "lastChargedAt",
            "type": "uint64",
            "internalType": "uint64"
          },
          {
            "name": "active",
            "type": "bool",
            "internalType": "bool"
          }
        ]
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "isDue",
    "inputs": [
      {
        "name": "subId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "bool",
        "internalType": "bool"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "isTokenAllowed",
    "inputs": [
      {
        "name": "token",
        "type": "address",
        "internalType": "address"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "bool",
        "internalType": "bool"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "owner",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "address",
        "internalType": "address"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "pause",
    "inputs": [],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "paused",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "bool",
        "internalType": "bool"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "pendingOwner",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "address",
        "internalType": "address"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "planCount",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "receipts",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "address",
        "internalType": "contract ReceiptRegistry"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "renounceOwnership",
    "inputs": [],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "setPlanPaused",
    "inputs": [
      {
        "name": "planId",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "paused_",
        "type": "bool",
        "internalType": "bool"
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "subscribe",
    "inputs": [
      {
        "name": "planId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [
      {
        "name": "subId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "subscriptionCount",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "subscriptionOf",
    "inputs": [
      {
        "name": "subscriber",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "planId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "transferOwnership",
    "inputs": [
      {
        "name": "newOwner",
        "type": "address",
        "internalType": "address"
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "unpause",
    "inputs": [],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "event",
    "name": "Cancelled",
    "inputs": [
      {
        "name": "subId",
        "type": "uint256",
        "indexed": true,
        "internalType": "uint256"
      },
      {
        "name": "planId",
        "type": "uint256",
        "indexed": true,
        "internalType": "uint256"
      },
      {
        "name": "subscriber",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "ChargeFailed",
    "inputs": [
      {
        "name": "subId",
        "type": "uint256",
        "indexed": true,
        "internalType": "uint256"
      },
      {
        "name": "planId",
        "type": "uint256",
        "indexed": true,
        "internalType": "uint256"
      },
      {
        "name": "subscriber",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      },
      {
        "name": "reason",
        "type": "uint8",
        "indexed": false,
        "internalType": "enum SubscriptionManager.ChargeFailReason"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "Charged",
    "inputs": [
      {
        "name": "subId",
        "type": "uint256",
        "indexed": true,
        "internalType": "uint256"
      },
      {
        "name": "planId",
        "type": "uint256",
        "indexed": true,
        "internalType": "uint256"
      },
      {
        "name": "subscriber",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      },
      {
        "name": "merchant",
        "type": "address",
        "indexed": false,
        "internalType": "address"
      },
      {
        "name": "token",
        "type": "address",
        "indexed": false,
        "internalType": "address"
      },
      {
        "name": "amount",
        "type": "uint256",
        "indexed": false,
        "internalType": "uint256"
      },
      {
        "name": "nextChargeAt",
        "type": "uint64",
        "indexed": false,
        "internalType": "uint64"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "OwnershipTransferStarted",
    "inputs": [
      {
        "name": "previousOwner",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      },
      {
        "name": "newOwner",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "OwnershipTransferred",
    "inputs": [
      {
        "name": "previousOwner",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      },
      {
        "name": "newOwner",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "Paused",
    "inputs": [
      {
        "name": "account",
        "type": "address",
        "indexed": false,
        "internalType": "address"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "PlanCreated",
    "inputs": [
      {
        "name": "planId",
        "type": "uint256",
        "indexed": true,
        "internalType": "uint256"
      },
      {
        "name": "merchant",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      },
      {
        "name": "token",
        "type": "address",
        "indexed": false,
        "internalType": "address"
      },
      {
        "name": "amount",
        "type": "uint96",
        "indexed": false,
        "internalType": "uint96"
      },
      {
        "name": "interval",
        "type": "uint32",
        "indexed": false,
        "internalType": "uint32"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "PlanPausedSet",
    "inputs": [
      {
        "name": "planId",
        "type": "uint256",
        "indexed": true,
        "internalType": "uint256"
      },
      {
        "name": "paused",
        "type": "bool",
        "indexed": false,
        "internalType": "bool"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "Subscribed",
    "inputs": [
      {
        "name": "subId",
        "type": "uint256",
        "indexed": true,
        "internalType": "uint256"
      },
      {
        "name": "planId",
        "type": "uint256",
        "indexed": true,
        "internalType": "uint256"
      },
      {
        "name": "subscriber",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      },
      {
        "name": "nextChargeAt",
        "type": "uint64",
        "indexed": false,
        "internalType": "uint64"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "Unpaused",
    "inputs": [
      {
        "name": "account",
        "type": "address",
        "indexed": false,
        "internalType": "address"
      }
    ],
    "anonymous": false
  },
  {
    "type": "error",
    "name": "AlreadySubscribed",
    "inputs": [
      {
        "name": "subId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ]
  },
  {
    "type": "error",
    "name": "EnforcedPause",
    "inputs": []
  },
  {
    "type": "error",
    "name": "ExpectedPause",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidAmount",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidInterval",
    "inputs": [
      {
        "name": "interval",
        "type": "uint32",
        "internalType": "uint32"
      }
    ]
  },
  {
    "type": "error",
    "name": "InvalidToken",
    "inputs": [
      {
        "name": "token",
        "type": "address",
        "internalType": "address"
      }
    ]
  },
  {
    "type": "error",
    "name": "NotDueYet",
    "inputs": [
      {
        "name": "nextChargeAt",
        "type": "uint64",
        "internalType": "uint64"
      }
    ]
  },
  {
    "type": "error",
    "name": "NotPlanMerchant",
    "inputs": []
  },
  {
    "type": "error",
    "name": "NotSubscriber",
    "inputs": []
  },
  {
    "type": "error",
    "name": "OwnableInvalidOwner",
    "inputs": [
      {
        "name": "owner",
        "type": "address",
        "internalType": "address"
      }
    ]
  },
  {
    "type": "error",
    "name": "OwnableUnauthorizedAccount",
    "inputs": [
      {
        "name": "account",
        "type": "address",
        "internalType": "address"
      }
    ]
  },
  {
    "type": "error",
    "name": "OwnershipRenunciationDisabled",
    "inputs": []
  },
  {
    "type": "error",
    "name": "PlanIsPaused",
    "inputs": []
  },
  {
    "type": "error",
    "name": "PlanNotFound",
    "inputs": [
      {
        "name": "planId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ]
  },
  {
    "type": "error",
    "name": "ReentrancyGuardReentrantCall",
    "inputs": []
  },
  {
    "type": "error",
    "name": "SubscriptionNotActive",
    "inputs": []
  },
  {
    "type": "error",
    "name": "TimestampOutOfRange",
    "inputs": []
  },
  {
    "type": "error",
    "name": "TokenNotAllowed",
    "inputs": [
      {
        "name": "token",
        "type": "address",
        "internalType": "address"
      }
    ]
  }
]
```

### BillfoldAccount

```json
[
  {
    "type": "constructor",
    "inputs": [
      {
        "name": "entryPoint_",
        "type": "address",
        "internalType": "contract IEntryPoint"
      },
      {
        "name": "initialSigners",
        "type": "bytes[]",
        "internalType": "bytes[]"
      },
      {
        "name": "initialThreshold",
        "type": "uint64",
        "internalType": "uint64"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "receive",
    "stateMutability": "payable"
  },
  {
    "type": "function",
    "name": "DEFAULT_DELAY",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint32",
        "internalType": "uint32"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "MAX_DELAY",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint32",
        "internalType": "uint32"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "MAX_GUARDIANS",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "MIN_DELAY",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint32",
        "internalType": "uint32"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "addSigners",
    "inputs": [
      {
        "name": "signers",
        "type": "bytes[]",
        "internalType": "bytes[]"
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "cancelGuardianChange",
    "inputs": [],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "cancelGuardianChangeBySigner",
    "inputs": [
      {
        "name": "signer",
        "type": "bytes",
        "internalType": "bytes"
      },
      {
        "name": "deadline",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "signature",
        "type": "bytes",
        "internalType": "bytes"
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "cancelGuardianChangeDigest",
    "inputs": [
      {
        "name": "changeNonce",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "deadline",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "bytes32",
        "internalType": "bytes32"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "cancelRecovery",
    "inputs": [
      {
        "name": "recoveryId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "cancelRecoveryBySigner",
    "inputs": [
      {
        "name": "recoveryId",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "signer",
        "type": "bytes",
        "internalType": "bytes"
      },
      {
        "name": "deadline",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "signature",
        "type": "bytes",
        "internalType": "bytes"
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "cancelRecoveryDigest",
    "inputs": [
      {
        "name": "recoveryId",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "deadline",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "bytes32",
        "internalType": "bytes32"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "eip712Domain",
    "inputs": [],
    "outputs": [
      {
        "name": "fields",
        "type": "bytes1",
        "internalType": "bytes1"
      },
      {
        "name": "name",
        "type": "string",
        "internalType": "string"
      },
      {
        "name": "version",
        "type": "string",
        "internalType": "string"
      },
      {
        "name": "chainId",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "verifyingContract",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "salt",
        "type": "bytes32",
        "internalType": "bytes32"
      },
      {
        "name": "extensions",
        "type": "uint256[]",
        "internalType": "uint256[]"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "entryPoint",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "address",
        "internalType": "contract IEntryPoint"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "execute",
    "inputs": [
      {
        "name": "target",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "value",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "data",
        "type": "bytes",
        "internalType": "bytes"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "bytes",
        "internalType": "bytes"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "executeBatch",
    "inputs": [
      {
        "name": "calls",
        "type": "tuple[]",
        "internalType": "struct BillfoldAccount.Call[]",
        "components": [
          {
            "name": "target",
            "type": "address",
            "internalType": "address"
          },
          {
            "name": "value",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "data",
            "type": "bytes",
            "internalType": "bytes"
          }
        ]
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "executeGuardianChange",
    "inputs": [],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "executeRecovery",
    "inputs": [
      {
        "name": "recoveryId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "getGuardians",
    "inputs": [],
    "outputs": [
      {
        "name": "guardians",
        "type": "address[]",
        "internalType": "address[]"
      },
      {
        "name": "threshold",
        "type": "uint8",
        "internalType": "uint8"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "getNonce",
    "inputs": [
      {
        "name": "key",
        "type": "uint192",
        "internalType": "uint192"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "getNonce",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "getPendingGuardianChange",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "tuple",
        "internalType": "struct GuardianRecovery.PendingGuardianChange",
        "components": [
          {
            "name": "guardians",
            "type": "address[]",
            "internalType": "address[]"
          },
          {
            "name": "threshold",
            "type": "uint8",
            "internalType": "uint8"
          },
          {
            "name": "changeDelay",
            "type": "uint32",
            "internalType": "uint32"
          },
          {
            "name": "recoveryDelay",
            "type": "uint32",
            "internalType": "uint32"
          },
          {
            "name": "executableAt",
            "type": "uint64",
            "internalType": "uint64"
          }
        ]
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "getRecovery",
    "inputs": [
      {
        "name": "recoveryId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [
      {
        "name": "request",
        "type": "tuple",
        "internalType": "struct GuardianRecovery.Recovery",
        "components": [
          {
            "name": "id",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "newSigner",
            "type": "bytes",
            "internalType": "bytes"
          },
          {
            "name": "removeSigners",
            "type": "bytes[]",
            "internalType": "bytes[]"
          },
          {
            "name": "approvals",
            "type": "uint8",
            "internalType": "uint8"
          },
          {
            "name": "initiatedAt",
            "type": "uint64",
            "internalType": "uint64"
          },
          {
            "name": "executableAt",
            "type": "uint64",
            "internalType": "uint64"
          },
          {
            "name": "active",
            "type": "bool",
            "internalType": "bool"
          }
        ]
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "getSignerCount",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "getSigners",
    "inputs": [
      {
        "name": "start",
        "type": "uint64",
        "internalType": "uint64"
      },
      {
        "name": "end",
        "type": "uint64",
        "internalType": "uint64"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "bytes[]",
        "internalType": "bytes[]"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "guardianChangeDelay",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint32",
        "internalType": "uint32"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "guardianChangeNonce",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "hasSupported",
    "inputs": [
      {
        "name": "recoveryId",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "guardian",
        "type": "address",
        "internalType": "address"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "bool",
        "internalType": "bool"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "initiateRecovery",
    "inputs": [
      {
        "name": "newSigner",
        "type": "bytes",
        "internalType": "bytes"
      },
      {
        "name": "removeSigners",
        "type": "bytes[]",
        "internalType": "bytes[]"
      }
    ],
    "outputs": [
      {
        "name": "recoveryId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "initiateRecoveryBySig",
    "inputs": [
      {
        "name": "guardian",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "newSigner",
        "type": "bytes",
        "internalType": "bytes"
      },
      {
        "name": "removeSigners",
        "type": "bytes[]",
        "internalType": "bytes[]"
      },
      {
        "name": "deadline",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "signature",
        "type": "bytes",
        "internalType": "bytes"
      }
    ],
    "outputs": [
      {
        "name": "recoveryId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "initiateRecoveryDigest",
    "inputs": [
      {
        "name": "guardian",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "newSigner",
        "type": "bytes",
        "internalType": "bytes"
      },
      {
        "name": "removeSigners",
        "type": "bytes[]",
        "internalType": "bytes[]"
      },
      {
        "name": "nonce",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "deadline",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "bytes32",
        "internalType": "bytes32"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "initiationNonce",
    "inputs": [
      {
        "name": "guardian",
        "type": "address",
        "internalType": "address"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "isGuardian",
    "inputs": [
      {
        "name": "",
        "type": "address",
        "internalType": "address"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "bool",
        "internalType": "bool"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "isSigner",
    "inputs": [
      {
        "name": "signer",
        "type": "bytes",
        "internalType": "bytes"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "bool",
        "internalType": "bool"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "queueGuardianChange",
    "inputs": [
      {
        "name": "newGuardians",
        "type": "address[]",
        "internalType": "address[]"
      },
      {
        "name": "newThreshold",
        "type": "uint8",
        "internalType": "uint8"
      },
      {
        "name": "newChangeDelay",
        "type": "uint32",
        "internalType": "uint32"
      },
      {
        "name": "newRecoveryDelay",
        "type": "uint32",
        "internalType": "uint32"
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "recoveryCount",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "recoveryDelay",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint32",
        "internalType": "uint32"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "removeSigners",
    "inputs": [
      {
        "name": "signers",
        "type": "bytes[]",
        "internalType": "bytes[]"
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "setThreshold",
    "inputs": [
      {
        "name": "newThreshold",
        "type": "uint64",
        "internalType": "uint64"
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "supportRecovery",
    "inputs": [
      {
        "name": "recoveryId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "supportRecoveryBySig",
    "inputs": [
      {
        "name": "guardian",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "recoveryId",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "deadline",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "signature",
        "type": "bytes",
        "internalType": "bytes"
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "supportRecoveryDigest",
    "inputs": [
      {
        "name": "guardian",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "recoveryId",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "deadline",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "bytes32",
        "internalType": "bytes32"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "threshold",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint64",
        "internalType": "uint64"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "validateUserOp",
    "inputs": [
      {
        "name": "userOp",
        "type": "tuple",
        "internalType": "struct PackedUserOperation",
        "components": [
          {
            "name": "sender",
            "type": "address",
            "internalType": "address"
          },
          {
            "name": "nonce",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "initCode",
            "type": "bytes",
            "internalType": "bytes"
          },
          {
            "name": "callData",
            "type": "bytes",
            "internalType": "bytes"
          },
          {
            "name": "accountGasLimits",
            "type": "bytes32",
            "internalType": "bytes32"
          },
          {
            "name": "preVerificationGas",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "gasFees",
            "type": "bytes32",
            "internalType": "bytes32"
          },
          {
            "name": "paymasterAndData",
            "type": "bytes",
            "internalType": "bytes"
          },
          {
            "name": "signature",
            "type": "bytes",
            "internalType": "bytes"
          }
        ]
      },
      {
        "name": "userOpHash",
        "type": "bytes32",
        "internalType": "bytes32"
      },
      {
        "name": "missingAccountFunds",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "event",
    "name": "EIP712DomainChanged",
    "inputs": [],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "ERC7913SignerAdded",
    "inputs": [
      {
        "name": "signers",
        "type": "bytes",
        "indexed": true,
        "internalType": "bytes"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "ERC7913SignerRemoved",
    "inputs": [
      {
        "name": "signers",
        "type": "bytes",
        "indexed": true,
        "internalType": "bytes"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "ERC7913ThresholdSet",
    "inputs": [
      {
        "name": "threshold",
        "type": "uint64",
        "indexed": false,
        "internalType": "uint64"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "GuardiansChangeCancelled",
    "inputs": [],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "GuardiansChangeExecuted",
    "inputs": [
      {
        "name": "guardians",
        "type": "address[]",
        "indexed": false,
        "internalType": "address[]"
      },
      {
        "name": "threshold",
        "type": "uint8",
        "indexed": false,
        "internalType": "uint8"
      },
      {
        "name": "changeDelay",
        "type": "uint32",
        "indexed": false,
        "internalType": "uint32"
      },
      {
        "name": "recoveryDelay",
        "type": "uint32",
        "indexed": false,
        "internalType": "uint32"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "GuardiansChangeQueued",
    "inputs": [
      {
        "name": "guardians",
        "type": "address[]",
        "indexed": false,
        "internalType": "address[]"
      },
      {
        "name": "threshold",
        "type": "uint8",
        "indexed": false,
        "internalType": "uint8"
      },
      {
        "name": "changeDelay",
        "type": "uint32",
        "indexed": false,
        "internalType": "uint32"
      },
      {
        "name": "recoveryDelay",
        "type": "uint32",
        "indexed": false,
        "internalType": "uint32"
      },
      {
        "name": "executableAt",
        "type": "uint64",
        "indexed": false,
        "internalType": "uint64"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "RecoveryCancelled",
    "inputs": [
      {
        "name": "recoveryId",
        "type": "uint256",
        "indexed": true,
        "internalType": "uint256"
      },
      {
        "name": "cancelledBy",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "RecoveryExecuted",
    "inputs": [
      {
        "name": "recoveryId",
        "type": "uint256",
        "indexed": true,
        "internalType": "uint256"
      },
      {
        "name": "newSigner",
        "type": "bytes",
        "indexed": false,
        "internalType": "bytes"
      },
      {
        "name": "removeSigners",
        "type": "bytes[]",
        "indexed": false,
        "internalType": "bytes[]"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "RecoveryInitiated",
    "inputs": [
      {
        "name": "recoveryId",
        "type": "uint256",
        "indexed": true,
        "internalType": "uint256"
      },
      {
        "name": "guardian",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      },
      {
        "name": "newSigner",
        "type": "bytes",
        "indexed": false,
        "internalType": "bytes"
      },
      {
        "name": "removeSigners",
        "type": "bytes[]",
        "indexed": false,
        "internalType": "bytes[]"
      },
      {
        "name": "executableAt",
        "type": "uint64",
        "indexed": false,
        "internalType": "uint64"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "RecoverySupported",
    "inputs": [
      {
        "name": "recoveryId",
        "type": "uint256",
        "indexed": true,
        "internalType": "uint256"
      },
      {
        "name": "guardian",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      },
      {
        "name": "approvals",
        "type": "uint8",
        "indexed": false,
        "internalType": "uint8"
      },
      {
        "name": "executableAt",
        "type": "uint64",
        "indexed": false,
        "internalType": "uint64"
      }
    ],
    "anonymous": false
  },
  {
    "type": "error",
    "name": "AccountUnauthorized",
    "inputs": [
      {
        "name": "sender",
        "type": "address",
        "internalType": "address"
      }
    ]
  },
  {
    "type": "error",
    "name": "AlreadySupported",
    "inputs": []
  },
  {
    "type": "error",
    "name": "FailedCall",
    "inputs": []
  },
  {
    "type": "error",
    "name": "GuardianChangeAlreadyPending",
    "inputs": []
  },
  {
    "type": "error",
    "name": "GuardianChangeNotReady",
    "inputs": [
      {
        "name": "executableAt",
        "type": "uint64",
        "internalType": "uint64"
      }
    ]
  },
  {
    "type": "error",
    "name": "InvalidEntryPoint",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidGuardianConfiguration",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidGuardianDelay",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidRecoveryRequest",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidRecoverySignature",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidShortString",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidSignerAuthorization",
    "inputs": []
  },
  {
    "type": "error",
    "name": "MultiSignerERC7913AlreadyExists",
    "inputs": [
      {
        "name": "signer",
        "type": "bytes",
        "internalType": "bytes"
      }
    ]
  },
  {
    "type": "error",
    "name": "MultiSignerERC7913InvalidSigner",
    "inputs": [
      {
        "name": "signer",
        "type": "bytes",
        "internalType": "bytes"
      }
    ]
  },
  {
    "type": "error",
    "name": "MultiSignerERC7913NonexistentSigner",
    "inputs": [
      {
        "name": "signer",
        "type": "bytes",
        "internalType": "bytes"
      }
    ]
  },
  {
    "type": "error",
    "name": "MultiSignerERC7913UnreachableThreshold",
    "inputs": [
      {
        "name": "signers",
        "type": "uint64",
        "internalType": "uint64"
      },
      {
        "name": "threshold",
        "type": "uint64",
        "internalType": "uint64"
      }
    ]
  },
  {
    "type": "error",
    "name": "MultiSignerERC7913ZeroThreshold",
    "inputs": []
  },
  {
    "type": "error",
    "name": "NoActiveRecovery",
    "inputs": []
  },
  {
    "type": "error",
    "name": "NoGuardianChangePending",
    "inputs": []
  },
  {
    "type": "error",
    "name": "NotGuardian",
    "inputs": []
  },
  {
    "type": "error",
    "name": "RecoveryNotReady",
    "inputs": [
      {
        "name": "executableAt",
        "type": "uint64",
        "internalType": "uint64"
      }
    ]
  },
  {
    "type": "error",
    "name": "RecoveryThresholdNotReached",
    "inputs": []
  },
  {
    "type": "error",
    "name": "RecoveryWouldBreakThreshold",
    "inputs": []
  },
  {
    "type": "error",
    "name": "ReentrancyGuardReentrantCall",
    "inputs": []
  },
  {
    "type": "error",
    "name": "SafeCastOverflowedUintDowncast",
    "inputs": [
      {
        "name": "bits",
        "type": "uint8",
        "internalType": "uint8"
      },
      {
        "name": "value",
        "type": "uint256",
        "internalType": "uint256"
      }
    ]
  },
  {
    "type": "error",
    "name": "SignatureExpired",
    "inputs": []
  },
  {
    "type": "error",
    "name": "StringTooLong",
    "inputs": [
      {
        "name": "str",
        "type": "string",
        "internalType": "string"
      }
    ]
  },
  {
    "type": "error",
    "name": "ThresholdAlreadyReached",
    "inputs": []
  }
]
```

### BillfoldAccountFactory

```json
[
  {
    "type": "constructor",
    "inputs": [
      {
        "name": "entryPoint_",
        "type": "address",
        "internalType": "contract IEntryPoint"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "createAccount",
    "inputs": [
      {
        "name": "qx",
        "type": "bytes32",
        "internalType": "bytes32"
      },
      {
        "name": "qy",
        "type": "bytes32",
        "internalType": "bytes32"
      },
      {
        "name": "salt",
        "type": "bytes32",
        "internalType": "bytes32"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "address",
        "internalType": "contract BillfoldAccount"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "getAddress",
    "inputs": [
      {
        "name": "qx",
        "type": "bytes32",
        "internalType": "bytes32"
      },
      {
        "name": "qy",
        "type": "bytes32",
        "internalType": "bytes32"
      },
      {
        "name": "salt",
        "type": "bytes32",
        "internalType": "bytes32"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "address",
        "internalType": "address"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "signerKey",
    "inputs": [
      {
        "name": "qx",
        "type": "bytes32",
        "internalType": "bytes32"
      },
      {
        "name": "qy",
        "type": "bytes32",
        "internalType": "bytes32"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "bytes",
        "internalType": "bytes"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "webAuthnVerifier",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "address",
        "internalType": "address"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "event",
    "name": "AccountCreated",
    "inputs": [
      {
        "name": "account",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      },
      {
        "name": "qx",
        "type": "bytes32",
        "indexed": false,
        "internalType": "bytes32"
      },
      {
        "name": "qy",
        "type": "bytes32",
        "indexed": false,
        "internalType": "bytes32"
      },
      {
        "name": "salt",
        "type": "bytes32",
        "indexed": false,
        "internalType": "bytes32"
      }
    ],
    "anonymous": false
  },
  {
    "type": "error",
    "name": "Create2EmptyBytecode",
    "inputs": []
  },
  {
    "type": "error",
    "name": "FailedDeployment",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InsufficientBalance",
    "inputs": [
      {
        "name": "balance",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "needed",
        "type": "uint256",
        "internalType": "uint256"
      }
    ]
  },
  {
    "type": "error",
    "name": "InvalidEntryPoint",
    "inputs": []
  },
  {
    "type": "error",
    "name": "ReentrancyGuardReentrantCall",
    "inputs": []
  }
]
```

### ReceiptRegistry

```json
[
  {
    "type": "constructor",
    "inputs": [
      {
        "name": "subscriptionManager_",
        "type": "address",
        "internalType": "address"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "pay",
    "inputs": [
      {
        "name": "token",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "merchant",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "amount",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "ref",
        "type": "bytes32",
        "internalType": "bytes32"
      }
    ],
    "outputs": [
      {
        "name": "receiptId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "receiptCount",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "recordSubscriptionCharge",
    "inputs": [
      {
        "name": "payer",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "merchant",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "token",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "amount",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "ref",
        "type": "bytes32",
        "internalType": "bytes32"
      }
    ],
    "outputs": [
      {
        "name": "receiptId",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "subscriptionManager",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "address",
        "internalType": "address"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "event",
    "name": "Receipt",
    "inputs": [
      {
        "name": "receiptId",
        "type": "uint256",
        "indexed": true,
        "internalType": "uint256"
      },
      {
        "name": "payer",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      },
      {
        "name": "merchant",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      },
      {
        "name": "token",
        "type": "address",
        "indexed": false,
        "internalType": "address"
      },
      {
        "name": "amount",
        "type": "uint256",
        "indexed": false,
        "internalType": "uint256"
      },
      {
        "name": "ref",
        "type": "bytes32",
        "indexed": false,
        "internalType": "bytes32"
      },
      {
        "name": "kind",
        "type": "uint8",
        "indexed": false,
        "internalType": "uint8"
      }
    ],
    "anonymous": false
  },
  {
    "type": "error",
    "name": "InvalidAmount",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidMerchant",
    "inputs": [
      {
        "name": "merchant",
        "type": "address",
        "internalType": "address"
      }
    ]
  },
  {
    "type": "error",
    "name": "InvalidSubscriptionManager",
    "inputs": []
  },
  {
    "type": "error",
    "name": "NotSubscriptionManager",
    "inputs": []
  },
  {
    "type": "error",
    "name": "ReentrancyGuardReentrantCall",
    "inputs": []
  },
  {
    "type": "error",
    "name": "SafeERC20FailedOperation",
    "inputs": [
      {
        "name": "token",
        "type": "address",
        "internalType": "address"
      }
    ]
  },
  {
    "type": "error",
    "name": "TokenNotAllowed",
    "inputs": [
      {
        "name": "token",
        "type": "address",
        "internalType": "address"
      }
    ]
  }
]
```
