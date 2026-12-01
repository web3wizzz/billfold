# Billfold contract interface (handoff for the frontend team)

Network: **Arc Testnet** (chain ID `5042002`, RPC `https://rpc.testnet.arc.io`, explorer https://explorer.testnet.arc.io).
This interface is **stable**. No signature, event or struct changes without telling the frontend team first.

## Deployed addresses (Arc Testnet)

| Contract | Address |
| --- | --- |
| SubscriptionManager | `0xf260a0e00791d5a1c235cee6b56dc1b618698151` |
| ReceiptRegistry (created by SubscriptionManager, read `receipts()`) | `0x1B5AfE0fef5fCca13636a8FFB83191e05492a1AF` |
| BillfoldAccountFactory | `0x61064d4482df7551ea0fe71af1dff42c3d51d10c` |
| WebAuthn verifier (created by the factory, read `webAuthnVerifier()`) | `0x37dc5856009AdB7A3AC0EAF2781aA2def811527a` |
| ERC-4337 EntryPoint v0.7 (pre-existing on Arc) | `0x0000000071727De22E5E9d8BAf0edAc6f37da032` |
| USDC (ERC-20 view, 6 decimals) | `0x3600000000000000000000000000000000000000` |

`BillfoldAccount` has no fixed address: every user gets their own, created by the factory.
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
```

Constants: `MIN_INTERVAL = 60` seconds, `MAX_INTERVAL = 365 days`. Plan and subscription IDs start at 1; `0` means "none".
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
6. Signer management: `addSigners(bytes[])`, `removeSigners(bytes[])`, `setThreshold(uint64)`. A signer is an ERC-7913 key (`verifier ++ key`). Add a backup passkey early, because there is no recovery path.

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
- `execute(address target, uint256 value, bytes data) returns (bytes)`
- `executeBatch((address,uint256,bytes)[] calls)`
- `removeSigners(bytes[] signers)`
- `setThreshold(uint64 newThreshold)`
- `validateUserOp((address,uint256,bytes,bytes,bytes32,uint256,bytes32,bytes,bytes) userOp, bytes32 userOpHash, uint256 missingAccountFunds) returns (uint256)`

**Read-only functions**

- `entryPoint() returns (address)`
- `getNonce(uint192 key) returns (uint256)`
- `getNonce() returns (uint256)`
- `getSignerCount() returns (uint256)`
- `getSigners(uint64 start, uint64 end) returns (bytes[])`
- `isSigner(bytes signer) returns (bool)`
- `threshold() returns (uint64)`

**Events**

- `ERC7913SignerAdded(bytes indexed signers)`
- `ERC7913SignerRemoved(bytes indexed signers)`
- `ERC7913ThresholdSet(uint64 threshold)`

**Errors**

- `AccountUnauthorized(address sender)`
- `FailedCall()`
- `InvalidEntryPoint()`
- `MultiSignerERC7913AlreadyExists(bytes signer)`
- `MultiSignerERC7913InvalidSigner(bytes signer)`
- `MultiSignerERC7913NonexistentSigner(bytes signer)`
- `MultiSignerERC7913UnreachableThreshold(uint64 signers, uint64 threshold)`
- `MultiSignerERC7913ZeroThreshold()`
- `ReentrancyGuardReentrantCall()`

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
    "name": "FailedCall",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidEntryPoint",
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
    "name": "ReentrancyGuardReentrantCall",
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
