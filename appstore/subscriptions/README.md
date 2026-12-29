# PourSTL Pro App Store Connect launch settings

Andrew approved **United States only** for both subscriptions. Set the monthly price to **US$4.99** and the yearly price to **US$39.99**, each billed in full at the start of the period. Turn off automatic availability in new countries or regions. Keep introductory offers and Family Sharing off pending a separate decision.

These settings describe the intended launch. The approval and pricing Apple actually reports still need verification.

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

1. In App Store Connect, open the app with bundle ID `bar.pourstl.app`. Use the existing products above in the same group at level 1. For each plan select only the United States under Availability. Check the display names, review screenshots and prices. Attach both plans to the first app version for review and choose manual release.
2. Test on a signed device with TestFlight or a development build with **StoreKit Configuration** set to **None**. Confirm the purchase sheet shows the sandbox environment. Stop if it doesn't. With a fresh sandbox account for each plan, cancel once, buy, then check Pro access after relaunch and restore. Verify expiration and free access. Record the build, product ID, storefront, price and test outcome without recording account details.
3. Before releasing, run the read-only check below. Use the existing team API key variables `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_PRIVATE_KEY` from a secure environment with Python 3.9 or later, time zone data and OpenSSL. Keep the key out of source control and logs.

```sh
python3 scripts/check_subscriptions.py --territory USA
```

The command uses only GET requests. It checks approval, billing periods, shared group, level, en-US names and review screenshot processing. It rejects extra storefronts, automatic expansion, incorrect US prices, conflicting future prices and active or scheduled US introductory offers. It uses the Pacific calendar date for pricing. A pending review returns a nonzero exit even if sandbox purchases work. Confirm agreements, tax, banking and the free app's availability separately.

The local Xcode configuration and `10-pro-local-plans.png` use simulated prices. They cannot verify the live catalog or replace screenshots from the signed candidate. CI runs offline checks and mock API tests without Apple credentials.
