# Billfold contracts: security notes

Status: testnet MVP. Not independently audited. Do not deploy to mainnet without a paid third-party audit.

## What was checked

- 121 Foundry tests pass (`forge test`): double charge, early charge, cancel, low balance, low allowance, merchant-only pause, subscriber cancel, immutable plan terms, reentrancy through a malicious token, full subscribe, charge x3, cancel flow, WebAuthn signature validation, factory determinism, receipts, plus fuzz and invariant tests.
- An automated review (rule-based and behaviour-based) and Slither ran on the final code. Slither only reports by-design items: the subscription pull model (`transferFrom` from the subscriber, bounded by their allowance and an explicit subscribe) and a custom `transferFrom` interface used to tolerate odd token return data.
- Not covered: a real EntryPoint `handleOps` run, a real WebAuthn authenticator, and a live bundler. Do an end-to-end test on Arc Testnet with a real passkey before any release.

## Arc capabilities confirmed (Arc Testnet, chain 5042002)

- ERC-4337 EntryPoint v0.7, v0.8 and v0.9 have code on chain. The account uses **v0.7** (`0x0000000071727De22E5E9d8BAf0edAc6f37da032`), set as an immutable constructor argument.
- P-256 verification: the RIP-7212 precompile at `0x100` returned `1` for a valid signature (tested with `eth_call`). OpenZeppelin's P256 library uses it and falls back to Solidity code elsewhere. A Daimo P-256 verifier is also deployed.
- Bundler and paymaster: Arc's docs name Pimlico as the bundler for Arc Testnet and describe deploying an ERC-4337 paymaster. This was **not** tested live (it needs a Pimlico key). Circle Gas Station is the other candidate.
- Arc-specific: the minimum `maxFeePerGas` is 20 gwei, native gas USDC has 18 decimals while the ERC-20 view has 6, and value sends to `address(0)` revert.

## Decisions taken where the brief was unclear

CONTRACTS.md was referenced in the prompt but was not attached, so the written prompt was the spec.

1. **Path:** ERC-4337 smart account (OpenZeppelin `Account` + `MultiSignerERC7913` + `ERC7913WebAuthnVerifier`), not a plain contract wallet, because the EntryPoint and the P-256 precompile both exist on Arc.
2. **Token policy:** the token allowlist is fixed in the `SubscriptionManager` constructor (Arc USDC only). Plans pick a token from it, so a merchant can never choose a malicious token. There is no setter. Adding EURC later means a new deployment.
3. **Immutable plans:** token, amount and interval can never change after creation, not only after someone subscribes. Price changes mean a new plan.
4. **First charge:** `subscribe` moves no funds and the first charge is due immediately.
5. **Missed payments:** a failed charge leaves the schedule unchanged and can be retried. A successful charge sets `nextChargeAt = now + interval`, so a late charge never triggers catch-up billing.
6. **Pause semantics:** a paused plan blocks new subscriptions and all charges. On resume, overdue subscribers are charged once, then the normal cadence continues. Subscribers can cancel at any time.
7. **Duplicate subscriptions:** one active subscription per (subscriber, plan).
8. **Owner:** can only pause or unpause the whole protocol. Two-step ownership transfer, renounce disabled. The deployed owner is the shared Arc Studio testnet deployer wallet (`0x5B12...Ef42`), which you do not control. For a real deployment set your own pauser address (`PAUSER` in `contracts/script/Deploy.s.sol`).
9. **Receipts:** `ReceiptRegistry` is created by `SubscriptionManager`, so only the manager can record subscription receipts and nobody can forge them. `pay` accepts only allowlisted tokens.
10. **Pragma:** `^0.8.24`, compiled with 0.8.28, EVM `cancun`. Arc targets Osaka, which is a superset.

## Known limitations

- **No account recovery.** If the only passkey is lost, the funds are gone. The UI should push users to add a second passkey (`addSigners`) at onboarding.
- **WebAuthn:** the verifier checks challenge, type, UP and UV flags, and the signature. It does not check origin or RP ID hash (the authenticator does). Replay is prevented by the UserOperation hash, which includes the account, chain and EntryPoint.
- **ERC-1271 is not implemented**, so the account cannot sign off-chain messages for third-party apps yet.
- **Keepers:** nothing charges automatically. A keeper (any address) must call `charge` or `chargeBatch`. A batch needs enough gas for all entries, so keep batches modest.
- **Allowance risk:** subscribers approve USDC to the manager. Each charge is capped at the plan amount, but the allowance itself can be larger. Prefer approving a bounded amount (for example 12 periods) and re-approving.
- **Token assumptions:** only standard, non-fee-on-transfer, non-rebasing tokens belong in the allowlist. USDC on Arc can blocklist addresses, in which case a charge emits `ChargeFailed(TransferFailed)` and retries are possible but useless until unblocked.
- **Event spam:** a permanently failing subscription can be retried by anyone and emits `ChargeFailed` each time. Indexers should de-duplicate. A future version could add an automatic cancel after N failures.
- **Time:** schedules use `block.timestamp`. Arc's sub-second finality makes miner-style skew irrelevant, but intervals under a few seconds are not meaningful (minimum is 60 seconds).
- **Merchant trust:** a merchant can pause their plan and later resume it, and the resumed plan charges overdue subscribers once. A merchant cannot charge more than the plan amount or more often than the interval.

## Needs an audit before mainnet

- The full set of contracts, with emphasis on the account's signature path, signer management and the factory's CREATE2 flow.
- Interaction with a real bundler and paymaster (prefund, gas limits, 20 gwei floor).
- Operational keys: pauser address (use a multisig), keeper infrastructure, and monitoring.
- A decision on token additions, which require redeploying the manager.

Mainnet note: Arc Studio does not deploy to mainnet. If you deploy yourself, review every address and setting independently first.
