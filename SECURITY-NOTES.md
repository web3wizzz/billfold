# Billfold contracts: security notes

Status: testnet MVP. Not independently audited. Do not deploy to mainnet without a paid third-party audit.

## What was checked

- 239 Foundry tests pass (`forge test`), 118 of them for guardian recovery (see the recovery section below). Subscriptions and receipts: double charge, early charge, cancel, low balance, low allowance, merchant-only pause, subscriber cancel, immutable plan terms, reentrancy through a malicious token, full subscribe, charge x3, cancel flow, WebAuthn signature validation, factory determinism, receipts, plus fuzz and invariant tests.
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

- **Recovery is opt-in.** Accounts with no guardians configured and a single lost passkey still lose their funds. Accounts created by the first factory (`0x6106...d10c`) have no recovery code at all. The UI should push users to add a second passkey and set up guardians at onboarding.
- **WebAuthn:** the verifier checks challenge, type, UP and UV flags, and the signature. It does not check origin or RP ID hash (the authenticator does). Replay is prevented by the UserOperation hash, which includes the account, chain and EntryPoint.
- **The account does not implement ERC-1271** (it can use ERC-1271 guardians, but cannot itself act as a contract guardian or sign off-chain messages for third-party apps yet).
- **Keepers:** nothing charges automatically. A keeper (any address) must call `charge` or `chargeBatch`. A batch needs enough gas for all entries, so keep batches modest.
- **Allowance risk:** subscribers approve USDC to the manager. Each charge is capped at the plan amount, but the allowance itself can be larger. Prefer approving a bounded amount (for example 12 periods) and re-approving.
- **Token assumptions:** only standard, non-fee-on-transfer, non-rebasing tokens belong in the allowlist. USDC on Arc can blocklist addresses, in which case a charge emits `ChargeFailed(TransferFailed)` and retries are possible but useless until unblocked.
- **Event spam:** a permanently failing subscription can be retried by anyone and emits `ChargeFailed` each time. Indexers should de-duplicate. A future version could add an automatic cancel after N failures.
- **Time:** schedules use `block.timestamp`. Arc's sub-second finality makes miner-style skew irrelevant, but intervals under a few seconds are not meaningful (minimum is 60 seconds).
- **Merchant trust:** a merchant can pause their plan and later resume it, and the resumed plan charges overdue subscribers once. A merchant cannot charge more than the plan amount or more often than the interval.

## Guardian social recovery (added in this version)

New code: `contracts/GuardianRecovery.sol`, inherited by `BillfoldAccount`. Existing signatures and behaviour are unchanged. The account bytecode changed, so a new factory was deployed (`0x6c6ed78b733d27f7194791ba904f14cf236b38d3`) and counterfactual account addresses differ from the first factory. The old factory (`0x61064d4482df7551ea0fe71af1dff42c3d51d10c`) is superseded.

**What it guarantees (covered by tests)**
- Recovery can only add or remove signers. It never moves funds, calls other contracts, changes the signer threshold, guardians or delays, or leaves the account with zero signers (the new signer is added before removals).
- No admin or privileged address. Execution of a matured guardian change or recovery is permissionless.
- Every guardian change is timelocked (default 48h, 24h to 30 days), including the first setup. A recovery starts its delay (default 48h, 24h to 30 days) only when M guardians approved. Executing early reverts.
- A stolen single passkey cannot swap guardians instantly: the change waits for the delay and any other signer can veto it (tested with a two-passkey account).
- A recovery phrase is an ordinary guardian address. Threshold 1 with one phrase guardian works, including gasless through EIP-712 signatures relayed by anyone (the phrase address needs no USDC).
- Guardians that are smart accounts are checked with ERC-1271; EOAs with ECDSA.
- Independent proposals: one malicious guardian cannot erase other guardians' approvals or invalidate their relayed signatures. Initiation signatures use a per-guardian nonce, approvals are bound to the proposal id, all signatures are bound to the account address and chain.
- A removed guardian cannot initiate or support. Executing a recovery or a guardian change voids all earlier proposals, so approvals never mix guardian sets.
- Reentrancy guards on every state-changing entry point that is not owner-hook-only, custom errors, NatSpec.

**Review history for this feature.** Two review rounds. Round one found (1) a single guardian could replace the open proposal and keep erasing approvals, and (2) a single signer could not veto when the account threshold is above 1. Round two (on the fix) found that a guardian could front-run another guardian's relayed initiation by bumping the global proposal counter. All three were fixed (independent proposals, single-signer relayed vetoes, per-guardian initiation nonce) and re-tested. The last fix was verified by the test suite and not by a third review pass.

**Known limitations and trade-offs**
- **Any registered signer can veto recovery** (the spec requires it). A thief who holds one still-registered passkey can keep cancelling guardian recoveries and guardian changes. Recovery from a stolen passkey therefore only works if the honest owner can still remove that key with another signer. Recovery protects against LOSS, not against a thief who keeps the old key and watches the chain. Remove compromised keys quickly.
- **On accounts with a signature threshold above 1, one stolen key can veto** (through the single-signer paths). Accounts created by the factory have threshold 1, where this is no change.
- **Guardians are trusted as a group.** M colluding guardians can take over the account after the delay. Choose M and guardians accordingly, and watch `RecoveryInitiated` events: the delay is the only window to react.
- **The first guardian setup also takes the full default delay (48h)** before it is active.
- **Guardian smart accounts must be deployed** (ERC-1271 needs code). A counterfactual guardian cannot sign yet.
- **Delay length is chosen by the owner** within 24h to 30 days. A thief with the signature threshold could shorten delays only through a queued change, which is itself delayed and vetoable.
- **Proposal spam:** any guardian can create many proposals. Honest participants should track the `recoveryId` from events. Spam cannot reach the threshold on its own.
- **A recovery can fail at execution** if removals would drop the signer count below the account threshold at that moment (`RecoveryWouldBreakThreshold`). Stale removals (signer already gone) are skipped.
- **Block timestamps** drive all delays and deadlines. Slither reports these comparisons, which are intended.
- **Tooling:** Slither's IR build fails on OpenZeppelin's EIP712 short strings, so only its detector output was used. It reported only timestamp comparisons and the pre-existing batch-call loop.
- **Not tested:** a real EntryPoint `handleOps` with these flows, real WebAuthn authenticators for the veto signatures, and a live bundler. Do an end-to-end run on Arc Testnet.

## Needs an audit before mainnet

- The full set of contracts, with emphasis on the account's signature path, signer management, the guardian recovery module (timelocks, proposal voiding, EIP-712 relayed approvals and vetoes) and the factory's CREATE2 flow.
- Interaction with a real bundler and paymaster (prefund, gas limits, 20 gwei floor).
- Operational keys: pauser address (use a multisig), keeper infrastructure, and monitoring.
- A decision on token additions, which require redeploying the manager.

Mainnet note: Arc Studio does not deploy to mainnet. If you deploy yourself, review every address and setting independently first.
