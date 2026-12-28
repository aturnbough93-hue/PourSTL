# PourSTL Pro App Store Connect draft

Create these as **draft metadata only**. Do **not** choose prices, introductory offers, or Family Sharing until Andrew explicitly decides them.

## Subscription group

- Reference name: `PourSTL Pro`

## Products

| Product ID | Reference name | Duration | Draft display name | Draft description |
|---|---|---:|---|---|
| `bar.pourstl.app.pro.monthly` | `PourSTL Pro Monthly` | 1 month | `PourSTL Pro Monthly` | `Costing, big batches, events and CSV export` |
| `bar.pourstl.app.pro.yearly` | `PourSTL Pro Yearly` | 1 year | `PourSTL Pro Yearly` | `A year of costing, batches, events and CSV` |

Apple allows [30 characters for the display name and 45 for the description](https://developer.apple.com/help/app-store-connect/reference/in-app-purchases-and-subscriptions/in-app-purchase-information).

The product IDs match `PourSTL/Services/ProProductID.swift` and must not drift from it. Leave **Billing Grace Period** off until Andrew decides it. When it is on, the app keeps Pro through a verified grace period. When it is off, new failed renewals get no grace and Pro ends at expiration, but subscribers already in grace keep Pro until their grace ends, and the sandbox grace check in the release checklists is skipped. To run that check before deciding, App Store Connect can enable grace for Sandbox only. Local StoreKit grace testing ([PERSONAL_TESTING.md](../../docs/PERSONAL_TESTING.md)) works either way.

Paid Apps, tax, and banking agreements must be complete before live purchase testing is meaningful.

## Check the live catalog

1. In App Store Connect, open the app with bundle ID `bar.pourstl.app`. Use the existing products above in the same group at level 1. Check both display names, review screenshots, prices and territories. Attach both plans to the first app version for review and choose manual release.
2. Test on a signed device with TestFlight or a development build with **StoreKit Configuration** set to **None**. Confirm the purchase sheet shows the sandbox environment. Stop if it doesn't. With a fresh sandbox account for each plan, cancel once, buy, then check Pro access after relaunch and restore. Verify expiration and free access. Record the build, product ID, storefront, price and test outcome without recording account details.
3. Before releasing, run the read-only check below for each storefront. Replace `USA` with the three-letter Apple territory ID. Use the existing team API key variables `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_PRIVATE_KEY` from a secure environment with Python 3 and OpenSSL. Keep the key out of source control and logs.

```sh
python3 scripts/check_subscriptions.py --territory USA
```

The command uses only GET requests. It checks approval, the two periods, shared group, level, en-US names, review screenshot processing, territory and current prices for new subscribers. A pending review returns a nonzero exit even if sandbox purchases work. Compare the reported customer prices with the owner's approved prices. Confirm agreements, tax, banking and the app's own availability separately.

The local Xcode configuration and `10-pro-local-plans.png` use simulated prices. They cannot verify the live catalog or replace screenshots from the signed candidate. CI runs offline checks and mock API tests without Apple credentials.
