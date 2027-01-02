# PourSTL 1.0 App Store listing draft

- **Name** — Pour: Bartender's Assistant
- **Subtitle** — Cocktail recipes & bar prep
- **Primary category** — Food & Drink
- **Keywords** — cocktails, bartender, mixology, drinks, recipes, bar inventory, batch, costing, timer
- **Support URL** — https://pourstl.com/support
- **Support email** — aturnbough93-1djw53@mail.grokbot.com
- **Privacy policy URL** — https://pourstl.com/privacy
- **Marketing URL** — https://pourstl.com/
- **Terms of Use** — Apple’s standard end-user license agreement

## Description

Find a classic to make with the bottles you already have. Pour: Bartender's Assistant gives home bartenders and working bars cocktail recipes, a personal inventory, and tools to get drinks ready for service.

**Free** includes the recipe library, custom recipes and favorites, barcode and manual inventory entry, voice search, ingredient matching, shopping lists, haptic timers, and the offline Bar Assistant. Scale recipes up to 24 servings and switch between ounces and milliliters.

**PourSTL Pro** adds ingredient cost estimates per drink and per batch, batch scaling up to 200 servings, event planning, menu pricing, par-level tools, and CSV prep sheets. Enter package prices and measured yields to reuse them across your recipes. Export scaled quantities, optional ingredients, and ingredient notes when you’re planning an event or sharing prep with your crew.

PourSTL keeps recipes, bar inventory, and ingredient prices on your iPhone. An account is unnecessary. Pro subscriptions are purchased and managed through the App Store.

PourSTL Pro is available as an auto-renewing subscription at $4.99 per month or $39.99 per year (USD). Payment is charged to your Apple Account at confirmation of purchase. The subscription automatically renews unless it is canceled at least 24 hours before the end of the current period. Your account is charged for renewal within 24 hours prior to the end of the current period. You can manage or turn off auto-renewal in your App Store account settings after purchase.

Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy Policy: https://pourstl.com/privacy

Please drink responsibly.

## App Store Connect answers for 1.0

Version 1.0 ships without accounts, as Andrew decided on December 27, 2026. These answers are for that version. They were checked that day against the code and Apple's [list of required fields](https://developer.apple.com/help/app-store-connect/reference/app-information/required-localizable-and-editable-properties/). The update that adds accounts will need new privacy answers.

**Owner** marks an answer only Andrew can give.

### App information

| Field | Answer |
| --- | --- |
| Primary category | Food & Drink |
| Content rights | **Owner.** Confirm where the 31 drink photos came from and that the app may use them. Nothing in this repository says. |
| Age rating: alcohol, tobacco or drug use or references | **Frequent**. This gives an [18+ rating](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/). |
| Age rating: everything else | No or None. The app has no in-app browser, ads, chat between people, public content, contests or health advice. |
| Digital Services Act status | **Owner.** Apple [asks for this](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements/) even if the app is not sold in the EU. In the EU, Apple shows a trader's address, phone number and email on the product page. |
| Digital Goods and Services, if it appears | Customers can use digital goods: Yes. Apple In-App Purchase only: Yes. Apple [locks the EU answers for 12 months](https://developer.apple.com/help/app-store-connect/manage-app-information/complete-the-digital-goods-and-services-questionnaire/). |
| Regulated medical device, if it appears | No |

### App privacy

| Field | Answer |
| --- | --- |
| Data collection | **No, we do not collect data from this app** |
| Privacy policy URL | https://pourstl.com/privacy |

The app has no networking code of its own, no analytics and no third-party SDKs. Voice search only starts with on-device recognition, barcodes are matched on the iPhone, and the Bar Assistant follows fixed rules without a model or a server. Apple [does not count data that is processed only on the device](https://developer.apple.com/app-store/app-privacy-details/).

### Price and agreements

| Field | Answer |
| --- | --- |
| App price | Free |
| Free app availability | **Owner.** Include the United States for Pro. The Pro launch decision covers only the subscriptions. |
| Paid Apps Agreement, tax forms and bank account | **Owner.** Needed [before the app can offer In-App Purchases](https://developer.apple.com/help/app-store-connect/manage-agreements/sign-and-update-agreements/). |
| Small Business Program | **Owner**, optional. It [lowers Apple's commission to 15%](https://developer.apple.com/app-store/small-business-program/) for developers who qualify. |

### Version 1.0.0

| Field | Answer |
| --- | --- |
| Version number | `1.0.0`, the same as the build |
| Screenshots | 1 to 10 portrait images for the 6.9-inch iPhone (1320 × 2868), taken from the release build |
| Description, keywords, support and marketing URLs | Copy from `appstore/metadata/en-US/` |
| Copyright | **Owner.** The year and the legal name of the app's owner, such as `2026 Example, Inc.` |
| Build | From the Xcode Cloud **Release** workflow in [GITLAB_MIGRATION.md](GITLAB_MIGRATION.md). Use Xcode 26 or later, because Apple rejects older ones. A build uploaded for internal testing only cannot be submitted. |
| In-App Purchases and Subscriptions | Add both Pro subscriptions. The first subscription [must be submitted with an app version](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-in-app-purchase/). |
| App Review contact | **Owner.** Name, email, and phone number with its country code |
| Sign-in required | No |
| Notes | The [App Review notes](#app-review-notes) below |
| App Store Version Release | [Manually release this version](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/select-an-app-store-version-release-option/), so nothing goes public until Andrew releases it |

### PourSTL Pro subscriptions

| Field | Answer |
| --- | --- |
| Group reference name and display name | `PourSTL Pro` |
| App name display option | Use the app's name |
| Products, names and descriptions | [appstore/subscriptions/README.md](../appstore/subscriptions/README.md) |
| Level | Level 1 for both, because they unlock the same features |
| US subscription prices | $4.99 per month or $39.99 per year, billed upfront |
| Subscription availability | United States only. Disable automatic expansion into new storefronts. |
| Introductory offers, Family Sharing and grace period | Leave off pending a separate owner decision |
| App Review screenshot | The PourSTL Pro screen from the release build, for each product |

## App Review notes

Copy this into the **Notes** field:

```text
No account or sign-in is needed. Recipes and inventory stay on the iPhone and are not sent to a server. The Bar Assistant answers from them with fixed rules.

Main tools: after onboarding, open a classic recipe from Home to scale it, share it or start the timer. In My Bar, add bottles by typing or by scanning a barcode with the camera.

Voice search: open Home > More features > Voice search. It asks for microphone and speech recognition access, runs on the device, and fills in the recipe search. Typing works without that access.

Timer: it asks to send notifications so it can alert you while the phone is locked. It still works if you decline.

PourSTL Pro: open a recipe and scroll to Costing & Batch Prep to see the subscription screen. To restore a purchase, open Settings > PourSTL Pro > Restore purchases. With Pro active, open the recipe again to set a batch size, enter a package price and yield, and export the prep sheet as a CSV file.

Subscriptions: bar.pourstl.app.pro.monthly and bar.pourstl.app.pro.yearly.
```

## Editable metadata source

The copy above is mirrored into machine-checkable draft files under `appstore/metadata/en-US/`. TestFlight beta copy is under `appstore/testflight/`. The [Pro subscription settings](../appstore/subscriptions/README.md) include approved US prices and a read-only catalog check. Treat those files as the canonical text to paste into App Store Connect until metadata upload automation is added. TestFlight distribution steps and required secrets are documented in [TESTFLIGHT.md](TESTFLIGHT.md).

## Before submission

- Capture fresh screenshots of the exact release interface showing Home and My Bar, a scaled recipe, and Pro costing/event/menu/par tools. Follow [Apple’s screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications) for the selected devices. Do not reuse historical files in `qa/screenshots/`.
- Enter the answers above in App Store Connect. Check the support contact (`aturnbough93-1djw53@mail.grokbot.com`), the build number and the legal URLs there. `Info.plist` already answers export compliance.
- The store name and the name under the icon share only "Pour". Apple asks for names that are [similar enough to avoid confusion](https://developer.apple.com/app-store/review/guidelines/#accurate-metadata) (guideline 2.3.8). If review objects, `PourSTL: Bartender's Assistant` is exactly 30 characters, the longest name allowed.
- Verify purchase, restore and expiration on Apple’s sandbox using the configured products, plus billing grace if Billing Grace Period is on in App Store Connect. Xcode’s local StoreKit fixture does not count, because it is separate from the live products. Verify barcode scanning, haptics and accessibility on a physical iPhone.
- On an iPhone that has never had the app, confirm that voice search asks for microphone and speech recognition access.
- For Andrew’s direct install, use a registered iPhone and an ad hoc provisioning profile with the matching distribution signing identity. See [Apple’s ad hoc provisioning instructions](https://developer.apple.com/help/account/provisioning-profiles/create-an-ad-hoc-provisioning-profile/) and [the testing guide](PERSONAL_TESTING.md).
