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
