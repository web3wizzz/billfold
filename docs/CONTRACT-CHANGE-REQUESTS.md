# Contract change requests

Cross-network USDC is testnet-only. The sample at `circlefin/arc-fintech` signs with `@circle-fin/adapter-circle-wallets` and a developer-controlled wallet (entity secret). Billfold cannot use that. Accounts stay passkey smart accounts. The user signs every move. No key is stored in this repo. A Circle API key, if one is ever required for the forwarding service, is read only on the server from `CIRCLE_API_KEY` and is never given a `VITE_` name.

Until the items below exist, the app uses the mock services (`VITE_USE_MOCKS` defaults on). Setting `VITE_USE_MOCKS=false` calls the real path, which refuses the move instead of signing with a custodial wallet.

## Why the sample adapter does not fit

Bridge Kit (`@circle-fin/bridge-kit` / App Kit `kit.bridge`) and Gateway both need a signer:

- `createViemAdapterFromPrivateKey` holds a private key.
- `createCircleWalletsAdapter` calls Circle to sign. That is a developer-controlled wallet.

BillfoldAccount is a counterfactual ERC-4337 account (factory `getAddress`, WebAuthn verifier). It has no private key and no Circle wallet id. A passkey assertion cannot be passed to either adapter.

Gateway deposits are `approve` + `deposit` on the Gateway Wallet contract. Spending the unified balance is an EIP-712 burn intent. Circle documents ERC-1271 for contract wallets, but the fintech sample still uses its own smart contract account and, in older notes, an EOA delegate. We will not add a delegate key.

## What has to change

1. **Passkey UserOperation batch.** `BillfoldAccount` must `executeBatch` USDC `approve` and the source-network call in one user operation:
   - Bring in / send out: CCTP `depositForBurn` (Bridge Kit route, testnet only: Arc testnet, Base Sepolia, Ethereum Sepolia, Polygon Amoy).
   - Hold together: Gateway Wallet `deposit`.
2. **Destination mint without a second key.** Use the forwarding service (`useForwarder: true`) so the user does not need a signer on the destination network. The recipient is the same account address, or an explicit address the passkey owner confirms.
3. **ERC-1271 on BillfoldAccount.** `isValidSignature` must accept the Gateway burn-intent hash when the WebAuthn verifier accepts the passkey assertion. Do not add an EOA delegate.
4. **Same account on each test network.** The factory address must be deployed (or the counterfactual address recognized) on every test network we list, or the forwarding recipient will not match this wallet.
5. **Bundler still out of scope.** Do not call a bundler or paymaster until that work is explicit. Gas on Arc is USDC; other test networks still need a fee policy the passkey flow can show before confirm.
6. **No custodial fallback.** Do not add developer-controlled wallets, an entity secret, or a server-side signer for user funds.

## Service swap

The drop-in module is `app/src/lib/services`. `VITE_USE_MOCKS` defaults to mocks unless it is the string `false`.

`CrossChainService.bringIn` / `sendOut` and `UnifiedBalanceService.deposit` / `spend` are the only call sites. Replace the mock bodies with a custom Bridge Kit adapter whose `sign` asks for a passkey UserOperation. Keep quotes (`estimate` + forwarding fee) server-side when they need a Circle key.

`circle.server.ts` is the only file that may read `CIRCLE_API_KEY`. Import it from a server route, never from the client. Do not give that variable a `VITE_` name. The value is never returned.
