# Moki CHIP Collect Production Setup

This production path is separate from the existing CHIP Collect sandbox path. Do not replace the existing `CHIP_COLLECT_ENV=test` credentials; the sandbox functions continue to use them.

## Production Edge Function secrets

Set these in Supabase Dashboard → Project Settings → Edge Functions → Secrets. Never paste provider credentials into chat or commit them to GitHub.

- `CHIP_COLLECT_LIVE_ENV=production`
- `CHIP_COLLECT_LIVE_SECRET_KEY` — CHIP Collect production API secret
- `CHIP_COLLECT_LIVE_BRAND_ID` — production Brand ID
- `MOKI_LIVE_PAYMENT_RETURN_URL` — HTTPS URL in the Moki app to return the customer after checkout

Supabase supplies `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `SUPABASE_SERVICE_ROLE_KEY` to Edge Functions.

## Callback

Configure the production CHIP Collect success callback URL as:

`https://mhwhsncmzywoseanngsi.supabase.co/functions/v1/moki-chip-collect-live-webhook`

The callback verifies CHIP's RSA signature against the production public key, fetches the purchase directly from CHIP, requires `is_test=false`, checks the production Brand ID, MYR currency and exact purchase amount, then posts the balanced Moki ledger and credits the Paid Coin wallet idempotently.

The authenticated `moki-chip-collect-live-status` Edge Function also re-fetches the CHIP purchase after redirect. A browser success URL by itself never credits coins. Webhook and return-status settlement use the same idempotent database settlement function.

## Required Moki approvals

Production checkout remains blocked until all of these are true in the Moki Payment Readiness record:

- Platform entity registration is approved/registered.
- CHIP Collect production merchant is approved.
- Virtual coin business model is approved.
- Production webhook is verified.
- Live payments are explicitly enabled by an authorized admin.

The commission policy must also be configured and approved. Coin purchase and LIVE gift rates must be below 100%. Video Gift and Creator Payout fee rates must remain 0 until their own settlement flows are implemented.

## Owner onboarding note

The owner has stated they are a Myanmar citizen living in Malaysia. Do not assume Malaysian citizenship or an existing Malaysian company. Confirm CHIP's accepted legal-entity and KYC route for this ownership/residency situation before applying.

## Catalog setup

After the approval gates are complete, an admin can use Admin → Payment Operations:

1. Set and save commission rates. Saving rates does not enable charging.
2. Enable the commission policy only after the readiness gates are complete.
3. Add paid coin packages with a package code, MYR price and coin quantity.
4. Activate packages only after the server accepts the approval gates.
5. Enable paid LIVE gift catalog entries only after real-money LIVE gifts are approved.

The production package catalog starts empty intentionally. Sandbox package prices are not silently copied into the real-money catalog. The four current gift designs are copied as inactive catalog entries; they must be explicitly activated after approval.

## Important separation

- Existing `moki-chip-collect-checkout` and `moki-chip-collect-webhook` remain sandbox-only and credit only Test Coins. The production checkout reads `MOKI_LIVE_PAYMENT_RETURN_URL`; the sandbox continues to read `MOKI_PAYMENT_RETURN_URL`.
- New `moki-chip-collect-live-checkout` and `moki-chip-collect-live-webhook` handle production purchases and the separate Paid Coin Wallet.
- Paid LIVE Gifts use a separate double-entry MYR ledger and do not write to Test Diamond or Test Gift tables.
- Creator MYR earnings are credited to the creator ledger account. CHIP Send payout settlement uses a separate payout-clearing account, not Platform Commission revenue.
- No live payment, paid coin purchase or paid LIVE gift has been processed yet. Provider credentials, merchant approval and legal/business-model approval are prerequisites.
