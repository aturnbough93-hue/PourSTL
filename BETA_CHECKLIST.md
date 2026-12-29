# PourSTL Beta / TestFlight Checklist

Follow before an iPhone/TestFlight beta release. See
REVIEW.md and docs/PERSONAL_TESTING.md for current review evidence, simulator
artifacts and installation instructions. Mark items only with evidence from the
specific build being distributed; an unchecked item is not established by a
source review or a historical simulator run.

## Automated release checks

- Pull requests run [Quality checks](.github/workflows/ci.yml) and
  [Simulator QA](.github/workflows/qa-simulator-pass.yml): iOS unit/UI tests and a
  Release simulator build, website and Worker regression checks (including
  `/try` startup on desktop and mobile layouts), and static checks for the
  bundle ID, version/build consistency, app icon and launch screen, privacy
  manifest inclusion, Settings support/privacy pages, and common secret
  patterns in tracked files.
- Before publishing, run [Release checks](.github/workflows/release-checks.yml)
  on the exact candidate ref and wait for all jobs to pass. A `v*` tag push
  and a published GitHub Release also rerun the checks; publication itself
  does not wait for Actions. The build number must be higher than every
  reachable `v*` tag's build number, excluding tags on the candidate commit.
  Supplying `base_ref` compares against only that ref.
  Without either baseline, only build-number consistency is checked; provide
  `base_ref` to compare a first tagged release with an earlier distributed build.
- A person still verifies distribution signing and provisioning, the
  signed archive and App Store Connect/TestFlight settings (including privacy
  labels), physical-device and Apple sandbox behavior, VoiceOver and other
  accessibility checks, screenshots, and deployed site behavior.

## Build & Quality
- [ ] Unit and UI tests pass on an available iOS 17+ iPhone simulator; record workflow and commit
- [ ] Clean build (no warnings treated as errors)
- [ ] Bundle ID and signing team match the owner’s Apple provisioning (current development ID: bar.pourstl.app)
- [ ] Version/Build incremented
- [ ] Icons and launch screen present

## Functionality
- [ ] Onboarding seeds classic recipes; new users start with an empty bar (demo stock is a Debug-only QA flag)
- [ ] A guest can browse, search and filter the recipe catalog
- [ ] What can I make matches correctly (normalized ingredients)
- [ ] Free scaling (1–24) + oz/ml conversion accurate
- [ ] Verified Pro access unlocks batches up to 200, ingredient costing and CSV prep sheets; Free opens the upgrade sheet instead
- [ ] On the signed candidate, use separate sandbox accounts to buy monthly and yearly. Verify each localized offer, cancellation, unlock, relaunch, restore and expiration. If billing grace is enabled, check access through the end of grace. Keep free tools available throughout.
- [ ] Timer haptics + Reduce Motion
- [ ] Timer local alerts fire when the phone is locked, and the timer still works if notifications are declined
- [ ] Shopping list add/delete/clear
- [ ] Custom recipe save/edit
- [ ] Deep links `pourstl://` (legacy `pour://` remains supported)
- [ ] Settings persist (appearance, units)
- [ ] Settings → Support links open the expected destinations: [Get support](https://pourstl.com/support), Email support (`mailto:aturnbough93-1djw53@mail.grokbot.com`), [Privacy policy](https://pourstl.com/privacy), and [PourSTL website](https://pourstl.com)

## Accounts and sync

- [ ] On a signed physical iPhone, confirm Sign in with Apple and return sign-in for the same account. Check the cancellation path and the developer capability/profile on the uploaded archive.
- [ ] Create an email account, confirm it using the email code, sign out, sign back in with email and password, and complete password reset. Test invalid or expired codes and a failed sign-in. Confirm UI state and clear recovery actions.
- [ ] Verify session restoration after relaunch. Check that an expired session or unavailable backend presents a clear path to recover.
- [ ] Update an existing TestFlight installation with sample local data. Import to an account once, interrupt and retry the import, and verify the original records remain safe until confirmation. Confirm a second successful import attempt creates no duplicates.
- [ ] On two physical iPhones, check that inventory, custom recipes, favorites, and shopping-list additions, edits, and removals sync through the same account. Interrupt connectivity during a change, reconnect, and check the end state on both devices.
- [ ] With one of the two iPhones offline, change the cost of a bottle on one and its low-stock flag on the other. Reconnect and confirm that both iPhones show both changes. Then change the cost on both while one is offline. Confirm that the change synced first wins and that Settings says “Updated from another device” on the other iPhone.
- [ ] Sign out, then sign in with a second account on the same phone. Confirm each account sees only its own data, including after relaunch or a pending sync. Use two test identities to verify backend account isolation.
- [ ] Use a separate test identity to delete an account from Settings. Verify the user is signed out, its synced records are removed, and its prior session is unusable. Verify Sign in with Apple token revocation and the active subscription management message with applicable test accounts.

- [ ] On a signed iPhone, sign in with Apple, then turn PourSTL off under Settings → your name → Sign in with Apple. Reopen PourSTL and confirm it signs out and says why. Sign in again and confirm the saved bar returns.
- [ ] Delete an Apple-based account and confirm only the deletion message appears, not the signed-out message.
- [ ] With a test account, turn on Airplane Mode right after confirming Delete Account. Go back online and confirm that PourSTL reports the deletion and removes the account's data, or keeps the account if the request never reached the server.
- [ ] Sign in with a wrong password, an unconfirmed email and an expired code. Confirm that each message gives the actual reason and that the unconfirmed email opens the code screen.
- [ ] With the website association file live, open a shared `https://pourstl.com/try?recipe=negroni` link from Messages. Confirm it opens Negroni in PourSTL, and opens the web page on a phone without the app.
- [ ] Create an email account and confirm iPhone offers to save the password for pourstl.com, then fills it at the next sign-in.

## Accessibility (required for App Store)
- [ ] VoiceOver full navigation, meaningful labels on all controls
- [ ] Dynamic Type scales without clipping (test AX5)
- [ ] Contrast ≥ AA (copper on dark, status colors)
- [ ] Touch targets ≥ 44pt
- [ ] Reduce Motion respected
- [ ] Status never color-only
- [ ] Decorative images accessibilityHidden

## TestFlight Specific
- [ ] Apple agreements, App ID `bar.pourstl.app`, and the manual App Store Connect app record exist (see docs/TESTFLIGHT.md)
- [ ] `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY`, and `APPLE_TEAM_ID` are stored as GitHub Actions secrets, never in the repository
- [ ] Archive + upload performed with the manual **TestFlight upload** workflow or `scripts/testflight_upload.sh`; record build number and commit
- [ ] Build reaches App Store Connect `VALID`. Internal mode assigns it to the intended internal group.
- [ ] Beta App Description + What to Test filled from `appstore/testflight/`
- [ ] TestFlight beta feedback email set in App Store Connect to `aturnbough93-1djw53@mail.grokbot.com` (the same official support mailbox as the website and app)
- [ ] Internal testers are App Store Connect users and members of the selected internal group
- [ ] External candidate has a fresh build number and is eligible for its external group, with export compliance complete
- [ ] External account-enabled build has a working reviewer account, private reviewer contact details and completed review notes
- [ ] First external build passes TestFlight App Review before testers receive it. Confirm delivery with a selected external tester installing the intended build.
- [ ] Screenshots match actual UI (no mockups) and are freshly captured from the candidate build

## Before releasing paid subscriptions

- [ ] Verify the Paid Apps Agreement, banking and tax status in App Store Connect.
- [ ] Attach both subscriptions and their review screenshots to the first submission. Keep release manual.
- [ ] After review, run the [live catalog check](appstore/subscriptions/README.md#check-the-live-catalog). Confirm US-only availability, no automatic expansion, $4.99 monthly and $39.99 yearly. Record the date and results alongside the sandbox evidence.

## Security / Privacy
- [ ] No API keys or secrets in source
- [ ] Signed-in accounts sync only the approved fields. The iPhone Bar Assistant continues to use its local rules.
- [ ] Privacy nutrition labels and the live policy match the signed candidate, including authenticated data and the backend’s operational data handling. See [account-enabled privacy release checks](docs/BETA_ACCOUNTS_PRIVACY.md).
- [ ] Archive includes PrivacyInfo.xcprivacy and its required-reason API declaration
- [ ] Privacy report reflects the distributed app; the website policy distinguishes local Bar Assistant questions on iPhone and PourSTL Web from traced Worker API turns
- [ ] Save failures preserve editor input and never show false success
- [ ] Store initialization failures preserve existing data, and **Get help** opens the [same support page](https://pourstl.com/support) as Settings

## Native verification
- Use the GitHub-hosted macOS workflows for repeatable unit/UI tests and screenshots
- Boot the simulator, complete the personal testing checklist, and record the tested commit
- Verify physical camera, lifecycle and accessibility behavior on an iPhone
- If another coding assistant is available, keep its review evidence separate from executed tests
- Push fixes and re-test the changed behavior

Log all completions in COORDINATION.md and GitHub commits.
