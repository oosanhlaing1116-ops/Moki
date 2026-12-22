# Moki CHIP Collect Sandbox Setup

This integration is TEST MODE ONLY. It must not be switched to live mode until CHIP has approved the merchant account and Moki's virtual-coin / LIVE-gifting business model in writing.

## Supabase Edge Function secrets

In Supabase Dashboard → Project Settings → Edge Functions → Secrets, set:

- `CHIP_COLLECT_ENV=test`
- `CHIP_COLLECT_SECRET_KEY=<CHIP Collect test-mode API key>`
- `CHIP_COLLECT_BRAND_ID=<CHIP Collect Brand ID>`
- `MOKI_PAYMENT_RETURN_URL=https://<your-Moki-host>/`

Never commit or send API keys in chat. Do not use production credentials for this test integration.

Supabase supplies `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `SUPABASE_SERVICE_ROLE_KEY` to Edge Functions.

## Deployed functions

- `moki-chip-collect-checkout` — signed-in user creates a fixed-catalog test purchase.
- `moki-chip-collect-status` — signed-in user checks only their own purchase; status is retrieved from CHIP server-side.
- `moki-chip-collect-webhook` — public callback endpoint; verifies CHIP's `X-Signature` against the raw body with the CHIP public key, then independently retrieves the purchase before crediting.

The callback URL is:

`https://mhwhsncmzywoseanngsi.supabase.co/functions/v1/moki-chip-collect-webhook`

The checkout function registers this URL as CHIP's `success_callback`.

## Test packages

| Package | Price | Test coins |
|---|---:|---:|
| starter_500 | RM5.00 | 500 |
| value_1100 | RM10.00 | 1,100 |
| pro_2800 | RM25.00 | 2,800 |

CHIP prices are sent in sen. Coin credit is idempotent and is performed only after the provider confirms a paid test purchase with matching brand, test flag, MYR currency, and amount.

## Sandbox card test

CHIP's published test card is `4444 3333 2222 1111`, CVC `123`, any future expiry date, and any Latin cardholder name. Use this only on CHIP's sandbox checkout.

## Current limitations

- This does not enable live payments or real-money payouts.
- Do not remove the `CHIP_COLLECT_ENV=test` guard or use production credentials.
- CHIP merchant onboarding and written approval for virtual coins, LIVE gifts, and creator rewards are still required before a live integration can be considered.


## LIVE gift test-flow security

The sandbox-only `moki_test_send_gift` RPC additionally enforces:

- The sender must be the authenticated, active, non-anonymous account.
- The recipient must be an active account.
- Gifts are rejected when either account has blocked the other.
- The request UUID remains idempotent, and coin debit plus test-Diamond credit happen in the same database transaction.
- The gift-to-Diamond rate remains a test value only (1 coin => 0.50 test Diamonds); it is not a live cash conversion rate.

These checks do not mean LIVE streaming or creator payouts have passed end-to-end testing. The database currently has no gift events, Diamond entries, payout requests, or provider webhook events, so a real signed-in two-account test is still required.


## CHIP Send creator payout staging integration

The deployed `moki-chip-send-payout` Edge Function is **staging-only**. It hard-codes the CHIP staging API host and refuses to run unless `CHIP_SEND_ENV=staging` and `MOKI_CHIP_SEND_STAGING_PAYOUTS_ENABLED=true`. It does not support production transfers.

Set these Supabase Edge Function secrets only after CHIP has provisioned staging credentials:

- `CHIP_SEND_ENV=staging`
- `CHIP_SEND_API_KEY=<CHIP Send staging API key>`
- `CHIP_SEND_API_SECRET=<CHIP Send staging API secret>`
- `MOKI_CHIP_SEND_STAGING_PAYOUTS_ENABLED=false` initially; set to `true` only when deliberately testing the staging payout flow.

Never commit or send credentials in chat. The API Secret is used only for server-side HMAC-SHA512 signing. Each request uses checksum version 2, a fresh epoch and nonce, and signs the exact HTTP method, path and body.

### Admin staging flow

1. An admin explicitly enables the separate staging-payout switch in the Creator payout Admin panel. This does not enable live payments.
2. The admin approves a requested payout for staging after the Creator and CHIP bank account are verified and the bank-holder name is confirmed.
3. The admin may submit the staging send instruction from the queue. The function retrieves the approved payout details from the database; it never accepts a client-supplied bank account or amount.
4. The function stores the CHIP instruction ID and state. The admin can refresh the state from CHIP.
5. A CHIP `completed` state posts the balanced ledger settlement and marks the request paid. A `rejected` or `deleted` state releases reserved funds back to the Creator's available balance.
6. Network timeouts and unexpected responses are marked for manual reconciliation. The UI explicitly warns not to retry until the CHIP dashboard has been checked, preventing duplicate transfers.

### Staging safeguards

- The staging switch is false by default in the database.
- The Edge Function rejects production configuration and always calls `https://staging-api.chip-in.asia/api`.
- The function requires an authenticated Moki admin.
- Staging payout approval requires the Creator profile, CHIP-verified bank account and holder-name confirmation.
- Real-money creator payouts remain independently disabled by `creator_payouts_enabled=false` until the platform readiness approvals are complete.
- The CHIP staging environment documents a virtual RM1,000 daily conversion allowance; staging does not move real money.
- No staging transfer has been executed as part of this code deployment. CHIP credentials and the separate staging secret switch must be configured before an end-to-end test.
