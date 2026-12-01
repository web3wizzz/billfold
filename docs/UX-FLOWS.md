# Billfold MVP Screens and Flows

## Screens
1. **Welcome / Sign up:** "Create your Billfold" with a passkey (Face ID). No seed phrase shown.
2. **Wallet (home):** balance card, quick actions, recent activity, upcoming charges.
3. **Add funds:** card on-ramp (sandbox for MVP). Amount, confirm, success.
4. **Send / Receive:** QR code and address, send by address or QR.
5. **Subscriptions:** list of active, paused, cancelled. Detail with next charge and history.
6. **Checkout approval** (opened from merchant link): plan summary, approve with Face ID.
7. **Activity:** filterable list (All, Payments, Subscriptions, Received). Receipt sheet on tap.
8. **Virtual card (mock for MVP):** card visual, "coming soon" state, freeze toggle.
9. **Settings:** account, security (passkeys, recovery), notifications, theme.

## Key flows
**Onboarding:** open PWA, passkey signup, account created on Arc, empty wallet with "Add funds" prompt.

**Add funds:** Add funds, enter amount, card on-ramp, balance updates, receipt created.

**Subscribe:** merchant checkout link, approval sheet (amount, interval, cancel anytime), Face ID, first charge, receipt, subscription appears.

**Recurring charge:** keeper calls charge, balance reduced, receipt, push notification "Netflix charged $15".

**Cancel:** Subscriptions, plan detail, Cancel, confirm sheet, status Cancelled, no future charges.

**Low balance:** warning card on Wallet 3 days before a charge if balance is short.

## Receipt data model
`id, type, merchantName, amount, currency, status, timestamp, txHash, planId?, fee, note?`
