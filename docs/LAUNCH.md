# PourSTL 1.0 · iPhone App Store launch plan

## Problem statement

PourSTL Web is live at https://pourstl.com/try. The iPhone beta needs a verified release build, working subscriptions and a storefront before the site can offer a public download. Hold the announcement until a real customer can install the app. Budget two weeks for preparation, plus Apple's review and any fixes.

## Requirements

1. **R1** — Record the owner's approved storefronts and Pro settings.
2. **R2** — Qualify one signed build against the release checklist and retain the evidence.
3. **R3** — Submit that build and its first subscriptions with accurate listing material.
4. **R4** — Verify the public install path before promoting the app.
5. **R5** — Review stability, sales and support daily for the first week.

## Proposed design

### Days 1–2 · Owner and engineering (R1, R2)

- [ ] Run the Codemagic Mac workflows first: **PourSTL unit tests and unsigned simulator app**, then **PourSTL simulator UI QA and screenshots**, on Xcode 26.2. GitHub Actions is billing-locked and is not the Mac CI. Reserve two physical iPhones for device testing after the Codemagic runs pass.
- [ ] After those tests pass, use [Upload to TestFlight](#upload-to-testflight) for a signed App Store build. Do not submit that build for App Store review from Codemagic.
- [ ] Confirm Developer membership, signing team and App Store Connect record for `bar.pourstl.app`. Complete Paid Apps agreements, banking and tax. Record the decisions below before configuring products.
- [ ] Match both product IDs in `appstore/subscriptions/README.md` to StoreKit. Configure monthly and yearly at the same service level in one PourSTL Pro group. Add localized names, benefits, approved prices and review screenshots for both. The Xcode fixture doesn't create products.

### Days 3–7 · Engineering and beta testers (R2)

- [ ] Use the [internal TestFlight workflow](TESTFLIGHT.md) in **check_only** mode to confirm access and the proposed build number. Its uploads are **TestFlight Internal Only** and cannot be submitted for App Review. Use those builds only for preliminary testing.
- [ ] Freeze scope. Confirm [Apple's current SDK requirements](https://developer.apple.com/news/upcoming-requirements/). Run Release checks on the candidate with the previous release baseline if available. Verify the build number against App Store Connect too. Save the commit, workflow links, version and build number together.
- [ ] On a Mac, archive the qualified commit with a new build number. In Xcode Organizer choose **Distribute App → App Store Connect**. After processing, verify the build is eligible for App Review and assign it to internal testers in TestFlight. Record the actual uploaded number. Use this exact build for the following tests and submission.
- [ ] Install it fresh and over the previous beta. Test on the oldest supported iOS available and current iOS. Record device, OS, result and owner for each failure. Complete `BETA_CHECKLIST.md` including VoiceOver, large text, camera denial/manual entry, haptics and offline relaunch.
- [ ] Ask five testers including working bartenders to stock a bar, find a Negroni, scale to four, then add a missing ingredient to shopping without coaching. Require four independent completions; investigate any confusion. Verify favorites, inventory and custom recipes survive an update.
- [ ] In sandbox verify both localized offers, purchase, cancellation, restore after reinstall, expiration and grace if enabled. Check free scaling stops at 24, Pro reaches 200, and exported quantities and costs match a hand calculation. Verify Pro provides ongoing value under [Apple's subscription rules](https://developer.apple.com/app-store/review/guidelines/#subscriptions) before proceeding.
- **Stop** for any reproducible crash, lost data, incorrect measures, purchase/restore failure or missing required evidence. Fix, bump the build, repeat affected tests and requalify before submission.

### Days 8–10 · Marketing and owner (R3)

- [ ] Use `appstore/metadata/en-US` and the review instructions in `docs/APP_STORE.md`. Remove internal planning notes from reviewer copy. Supply a monitored contact, no-login instructions and exact steps to find Pro and restore. Test support email delivery, privacy and Terms links.
- [ ] Capture the actual build using [current screenshot sizes](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications). Lead with “See what you can make”, then “Stock My Bar”, “Scale a recipe”, “Build a shopping list” and “Cost a batch with Pro”. Label paid features; exclude historic QA shots and web mockups.
- [ ] Answer alcohol age-rating questions accurately. Review export compliance, content rights, territory requirements and App Privacy against the shipping binary, including actual analytics and third-party data flows. Check camera purpose and on-device handling. Distinguish web analytics from native collection.

### Days 11–14 · Owner (R3)

- [ ] Select the tested build and **manual release**. Attach both first subscriptions to the app version, confirm availability, and submit together for review. Check App Store Connect daily. Reply with reproducible steps for questions; requalify any replacement binary. Do not schedule a fixed announcement against estimated review time.

### After approval · Launch day (R4)

- [ ] Owner confirms app and both products approved, support staffed and no unresolved blockers. Release manually. Verify the real App Store URL, download, first launch and displayed prices on a non-beta phone in a target storefront.
- [ ] Web lead replaces prelaunch copy with the verified Apple badge link, retaining **Try on web**. Update prelaunch assertions in `scripts/check_website.py` with the link change. Check Pages preview then production on iPhone Safari and desktop, including `/try`, offline reload, `/support` and `/privacy`.
- [ ] Send to beta testers and participating bars first. After a clean install check, post a short stock-to-recipe demo to bartender groups that permit promotion. Suggested copy: “What can you make with the bottles you have? PourSTL is now on iPhone. Stock My Bar, find a recipe and scale it for service. Try it free: [verified store link].”

### First 24 hours, day 3 and day 7 · Engineering and owner (R5)

- [ ] Check crashes, purchase complaints and support inbox daily. For a confirmed critical issue, pause promotion, revert the website download callout, notify affected users and consider removing the app from sale. Ship a tested higher build; removing availability does not roll back installed copies.
- [ ] Record App Store Connect product page views, first-time downloads, paid starts, refunds and crashes as reports become available. Compare consistent periods and territories, flag incomplete data and keep web counts separate. Target zero unresolved critical issues and a first support response within one business day. At day 7 decide whether to expand outreach or address the biggest reported friction in 1.0.1.

## Upload to TestFlight

Codemagic workflow `pourstl-testflight` builds a signed App Store IPA for `bar.pourstl.app` on Xcode 26.2 and uploads it to TestFlight. Start it by hand. It does not submit the app for App Store review and does not assign external beta groups. Marketing version stays `1.0.0`. `CFBundleDisplayName` stays `PourSTL`. The build number is `CURRENT_PROJECT_VERSION`, set with `agvtool` from the latest TestFlight build plus one, or `3` if that lookup fails. TestFlight already has 1.0.0 builds 1 and 2.

Andrew creates the Codemagic App Store Connect API key before the first run. Do not invent or commit Issuer ID, Key ID, or `.p8` values.

1. In App Store Connect, open **Users and Access → Integrations → App Store Connect API**. Create a key with the **App Manager** role. Download the `.p8` once. Record the Issuer ID and Key ID.
2. In Codemagic, open **Teams → Integrations → Developer Portal → App Store Connect API key**. Name the key exactly `PourSTL ASC API key`. Enter the Issuer ID and Key ID, upload the `.p8`, and save.
3. Under **codemagic.yaml settings → Code signing identities**, add an Apple Distribution certificate and an App Store profile for `bar.pourstl.app`. The Apple team is the individual developer account `0e7cba2a-ca71-41b2-ab2c-ea17a102936d`. App Apple ID is `6840379276`.
4. In Codemagic, start **PourSTL signed App Store build and TestFlight upload** on the intended commit. After Apple finishes processing, assign the build to internal testers in App Store Connect.

## Open questions

- Owner: which territories and languages are supported at launch? Who covers support and release day?
- Owner: what are the monthly/yearly prices, introductory offer decision, Family Sharing choice and billing grace policy?
- Engineering: what is the last uploaded build, and which candidate passed device and sandbox checks?
