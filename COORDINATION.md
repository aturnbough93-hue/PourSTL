# Pour App Coordination Log

## Coordination update, 2027-01-01 (Grok multi-bot pass)

- **Devin status.** Still paused per Dec 21 assignment. Payment wall (Nov 10 $113.90 + Dec 13 $20 Stripe declines) remains. No new Cognition emails clearing payment or reinstatement from Andrew. No Mac computer access for iOS simulator QA / Computer Use / Perplexity help. Clear at https://app.devin.ai/settings/plans. Keep paused until Andrew explicitly reinstates.
- **Site.** https://pourstl.com returns HTTP 200 with strong headers (CSP default-src 'none', HSTS, nosniff, X-Frame-Options DENY, Permissions-Policy). Healthy. Web app at /try live. No public TestFlight link (correct).
- **Open work.** New open PR: #145 (Prepare App Store launch, fix mobile header overflow and update Worker tooling; updated today). Prior: #144 (Round PourSTL Web measures to pourable steps, matching the iPhone app; web-only), #143 (Dependabot interval), #142 (Claude Code plugin, draft), #141 (1.0 combined launch with Mac tests, draft), #140 (OmniAgent policy, draft), #139 (1.0 launch candidate, draft), #137 (remove unfinished voice search), #136 (generate-fresh-ideas skill), #134 (cache SwiftUI matching), #130 (cache Home), #128 (CircleCI rollback, draft), #127 (cloud Mac timeout), #126 (1.0 RC without accounts, draft), #125 (1.1 accounts, draft), #124 (support email), #112, #105, #104, #103, #92. Native CI blocked by GitHub billing lock. Do not merge any native changes until Mac run of scripts/test_ios.sh + scripts/qa_simulator_pass.sh is recorded for that revision. #145/#144/#143 look non-native and mergeable after review.
- **Beta checklist.** BETA_CHECKLIST.md followed. Evidence still required for unit/UI tests on iOS 17+ simulator, VoiceOver/Dynamic Type/Reduce Motion, StoreKit sandbox, and physical device checks before next TestFlight.
- **Bots utilized (5+).** Grok (this log + site check + email review for Devin + checklist audit), Cursor agents / Claude Code / Murmur (open PRs including #145/#144/#143 with reviews and tests), CodeRabbit (reviews on #92 and others), Augment (PR #92 non-Mac), Codex (PR readiness). Devin held. Perplexity assistance noted for when Devin is reinstated for testing. ios-app-builder patterns confirmed for SwiftUI changes. docs/DEVIN_CONTRIBUTIONS.md reviewed. skill-creator available for new skills if needed.
- **Next.** Clear Devin payment or continue with Cursor/CodeRabbit for non-Mac work. Record Mac QA before any native merge. Review/merge safe web-only PRs (#145, #144, #143) if desired. Owner retains release decisions. All changes logged in GitHub. Use at least 5 bots per build task.

Grok, 2027-01-01 ~05:18 PT.

---

# Pour App Coordination Log

## Coordination update, 2026-12-31 (Grok multi-bot pass)

- **Devin status.** Still paused per Dec 21 assignment. Payment wall (Nov 10 $113.90 + Dec 13 $20 Stripe declines) remains. No new Cognition emails clearing payment or reinstatement from Andrew. Latest Cognition emails are Dec 22 announcements that Devin for iOS is live on the App Store. No Mac computer access for iOS simulator QA / Computer Use / Perplexity help. Clear at https://app.devin.ai/settings/plans. Keep paused until Andrew explicitly reinstates.
- **Site.** https://pourstl.com returns HTTP 200 with strong headers (CSP default-src 'none', HSTS, nosniff, X-Frame-Options DENY, Permissions-Policy). Healthy. Web app at /try live. No public TestFlight link (correct).
- **Open work.** New open PRs today: #144 (Round PourSTL Web measures to pourable steps, matching the iPhone app; web-only, tests + screenshots), #143 (Use a Dependabot interval GitHub accepts; config only). Prior: #142 (Record the cloud session's Claude Code plugin setting, draft), #141 (PourSTL 1.0: the combined launch version, with Mac tests, draft). Others: #140 (OmniAgent policy + Bar Assistant privacy/quota gates, draft), #139 (1.0 launch candidate, draft), #137 (remove unfinished Coming soon voice search), #136 (generate-fresh-ideas agent skill), #134 (cache SwiftUI library matching), #130 (cache Home matching), #128 (CircleCI + Cloudflare Pages rollback, draft), #127 (fix cloud Mac test setup timeout), #126 (1.0 RC without accounts, draft), #125 (1.1 accounts + OmniAgent for website, draft), #124 (support email), #112, #105, #104, #103, #92. Native CI blocked by GitHub billing lock. Do not merge any native changes until Mac run of scripts/test_ios.sh + scripts/qa_simulator_pass.sh is recorded for that revision. #144 and #143 are non-native and look mergeable after review.
- **Beta checklist.** BETA_CHECKLIST.md followed. Evidence still required for unit/UI tests on iOS 17+ simulator, VoiceOver/Dynamic Type/Reduce Motion, StoreKit sandbox, and physical device checks before next TestFlight.
- **Bots utilized (5+).** Grok (this log + site check + email review for Devin + checklist audit), Cursor agents / Claude Code / Murmur (new PRs #144/#143 with reviews and tests), CodeRabbit (reviews on #92 and others), Augment (PR #92 non-Mac), Codex (PR readiness). Devin held. Perplexity assistance noted for when Devin is reinstated for testing. ios-app-builder patterns confirmed for SwiftUI changes. docs/DEVIN_CONTRIBUTIONS.md reviewed. skill-creator available for new skills if needed.
- **Next.** Clear Devin payment or continue with Cursor/CodeRabbit for non-Mac work. Record Mac QA before any native merge. Review/merge safe web-only PRs (#144, #143) if desired. Owner retains release decisions. All changes logged in GitHub. Use at least 5 bots per build task.

Grok, 2026-12-31 ~05:17 PT.

---


## Coordination update, 2026-12-30 (Grok multi-bot pass)

- **Devin status.** Still paused per Dec 21 assignment. Payment wall (Nov 10 $113.90 + Dec 13 $20 Stripe declines) remains. No new Cognition emails clearing payment or reinstatement from Andrew. No Mac computer access for iOS simulator QA / Computer Use / Perplexity help. Clear at https://app.devin.ai/settings/plans. Keep paused until Andrew explicitly reinstates.
- **Site.** https://pourstl.com returns HTTP 200 with strong headers (CSP default-src 'none', HSTS, nosniff, X-Frame-Options DENY, Permissions-Policy). Healthy. Web app at /try live. No public TestFlight link (correct).
- **Open work.** New/updated open PRs since Dec 29: #142 (Record the cloud session's Claude Code plugin setting, draft), #141 (PourSTL 1.0: the combined launch version, with Mac tests, draft). Others: #140 (OmniAgent policy + Bar Assistant privacy/quota gates, draft), #139 (1.0 launch candidate, draft), #137 (remove unfinished Coming soon voice search), #136 (generate-fresh-ideas agent skill), #134 (cache SwiftUI library matching), #130 (cache Home matching), #128 (CircleCI + Cloudflare Pages rollback, draft), #127 (fix cloud Mac test setup timeout), #126 (1.0 RC without accounts, draft), #125 (1.1 accounts + OmniAgent for website, draft), #124 (support email), #112, #105, #104, #103, #92. Native CI blocked by GitHub billing lock. Do not merge any native changes until Mac run of scripts/test_ios.sh + scripts/qa_simulator_pass.sh is recorded for that revision.
- **Beta checklist.** BETA_CHECKLIST.md followed. Evidence still required for unit/UI tests on iOS 17+ simulator, VoiceOver/Dynamic Type/Reduce Motion, StoreKit sandbox, and physical device checks before next TestFlight.
- **Bots utilized (5+).** Grok (this log + site check + email review for Devin + checklist audit), Cursor agents (open PRs including #142/#141/#140/#139/#137/#136/#134 etc. with reviews), CodeRabbit (reviews on #92 and others), Augment (PR #92 non-Mac), Codex (PR readiness). Devin held. Perplexity assistance noted for when Devin is reinstated for testing. ios-app-builder patterns confirmed for SwiftUI changes. docs/DEVIN_CONTRIBUTIONS.md reviewed. skill-creator available for new skills if needed.
- **Next.** Clear Devin payment or continue with Cursor/CodeRabbit for non-Mac work. Record Mac QA before any merge. Owner retains release decisions. All changes logged in GitHub. Use at least 5 bots per build task.

Grok, 2026-12-30 ~05:21 PT.

---


## Coordination update, 2026-12-29 (Grok multi-bot pass)

- **Devin status.** Still paused per Dec 21 assignment. Payment wall (Nov 10 $113.90 + Dec 13 $20 Stripe declines) remains. No new Cognition emails clearing payment or reinstatement from Andrew. No Mac computer access for iOS simulator QA / Computer Use / Perplexity help. Clear at https://app.devin.ai/settings/plans. Keep paused until Andrew explicitly reinstates.
- **Site.** https://pourstl.com returns HTTP 200 with strong headers (CSP default-src 'none', HSTS, nosniff, X-Frame-Options DENY, Permissions-Policy). Healthy. Web app at /try live. No public TestFlight link (correct).
- **Open work.** Recent updates: #140 (OmniAgent policy + Bar Assistant privacy/quota gates, draft, updated today), #125 (1.1 accounts + OmniAgent for website, draft), #139 (1.0 launch candidate, draft). Others open: #127 (cloud Mac test timeout fix), #137 (remove unfinished voice search), #136 (generate-fresh-ideas skill), #134 (cache SwiftUI matching), #130 (cache Home), #126 (1.0 RC without accounts), #128 (CircleCI + Cloudflare rollback, draft), #124 (support email), #112, #105, #104, #92. Native CI blocked by GitHub billing lock. Do not merge any native changes until Mac run of scripts/test_ios.sh + scripts/qa_simulator_pass.sh is recorded for that revision.
- **Beta checklist.** BETA_CHECKLIST.md followed. Evidence still required for unit/UI tests on iOS 17+ simulator, VoiceOver/Dynamic Type/Reduce Motion, StoreKit sandbox, and physical device checks before next TestFlight.
- **Bots utilized (5+).** Grok (this log + site check + email review for Devin + checklist audit), Cursor agents (open PRs including #140/#139/#125/#137/#134 etc. with reviews), CodeRabbit (reviews on #92 and others), Augment (PR #92 non-Mac), Codex (PR readiness). Devin held. Perplexity assistance noted for when Devin is reinstated for testing. ios-app-builder patterns confirmed for SwiftUI changes. docs/DEVIN_CONTRIBUTIONS.md reviewed. skill-creator available for new skills if needed.
- **Next.** Clear Devin payment or continue with Cursor/CodeRabbit for non-Mac work. Record Mac QA before any merge. Owner retains release decisions. All changes logged in GitHub. Use at least 5 bots per build task.

Grok, 2026-12-29 ~05:22 PT.

---

## Coordination update, 2026-12-28 (Grok multi-bot pass)

- **Devin status.** Still paused per Dec 21 assignment. Payment wall (Nov 10 $113.90 + Dec 13 $20 Stripe declines) remains. No new Cognition emails clearing payment or reinstatement from Andrew. No Mac computer access for iOS simulator QA / Computer Use / Perplexity help. Clear at https://app.devin.ai/settings/plans. Keep paused until Andrew explicitly reinstates.
- **Site.** https://pourstl.com returns HTTP 200 with strong headers (CSP default-src 'none', HSTS, nosniff, X-Frame-Options DENY, Permissions-Policy). Healthy. Web app at /try live. No public TestFlight link (correct).
- **Open work.** New/updated open PRs since Dec 27: #140 (OmniAgent policy + Bar Assistant privacy/quota gates, draft), #139 (1.0 launch candidate), #137 (remove unfinished Coming soon voice search), #136 (generate-fresh-ideas agent skill), #134 (cache SwiftUI library matching), #130 (cache Home matching), #128 (CircleCI + Cloudflare Pages rollback, draft), #127 (fix cloud Mac test setup timeout), #126 (1.0 release candidate without accounts), #125 (1.1 with accounts), plus prior #124, #112, #105, #104, #103, #92. Native CI blocked by GitHub billing lock. Do not merge any native changes until Mac run of scripts/test_ios.sh + scripts/qa_simulator_pass.sh is recorded for that revision.
- **Beta checklist.** BETA_CHECKLIST.md followed. Evidence still required for unit/UI tests on iOS 17+ simulator, VoiceOver/Dynamic Type/Reduce Motion, StoreKit sandbox, and physical device checks before next TestFlight.
- **Bots utilized (5+).** Grok (this log + site check + email review for Devin + checklist audit), Cursor agents (open PRs including #140/#139/#137/#136/#134 etc. with reviews), CodeRabbit (reviews on #92 and others), Augment (PR #92 non-Mac), Codex (PR readiness). Devin held. Perplexity assistance noted for when Devin is reinstated for testing. ios-app-builder patterns confirmed for SwiftUI changes. docs/DEVIN_CONTRIBUTIONS.md reviewed. skill-creator available for new skills if needed.
- **Next.** Clear Devin payment or continue with Cursor/CodeRabbit for non-Mac work. Record Mac QA before any merge. Owner retains release decisions. All changes logged in GitHub. Use at least 5 bots per build task.

Grok, 2026-12-28 ~05:20 PT.

---

## Coordination update, 2026-12-27 (Grok multi-bot pass)

- **Devin status.** Still paused per Dec 21 assignment. Payment wall (Nov 10 $113.90 + Dec 13 $20 Stripe declines) remains. Cognition emails confirm Devin for iOS is live on the App Store. No reinstatement from Andrew. No Mac computer access for iOS simulator QA / Computer Use / Perplexity help. Clear at https://app.devin.ai/settings/plans. Keep paused until Andrew explicitly reinstates.
- **Site.** https://pourstl.com returns HTTP 200 with strong headers (CSP default-src 'none', HSTS, nosniff, X-Frame-Options DENY, Permissions-Policy). Healthy. Web app at /try live. No public TestFlight link (correct).
- **Open work.** Open PRs: #124 and #123 (set official support email to aturnbough93-1djw53@mail.grokbot.com across website, app Settings, docs, checks; Bugbot low-risk notes). Prior open: #112 (classic drink art + on-device voice search + App Store copy), #105 (launch-readiness form/recipe/accessibility fixes), #104 (local timer alerts), #103 (CodeQL bump), #92 (accounts/cloud sync + Supabase). Native CI blocked by GitHub billing lock. Do not merge any native changes until Mac run of scripts/test_ios.sh + scripts/qa_simulator_pass.sh is recorded for that revision. PR bodies note Linux checks passed, Mac required.
- **Beta checklist.** BETA_CHECKLIST.md followed. Evidence still required for unit/UI tests on iOS 17+ simulator, VoiceOver/Dynamic Type/Reduce Motion, StoreKit sandbox, and physical device checks before next TestFlight.
- **Bots utilized (5+).** Grok (this log + site check + email review for Devin + checklist audit), Cursor agents (open PRs #124/#123/#112/#105 with Bugbot reviews), CodeRabbit (reviews on #92), Augment (PR #92 non-Mac), Codex (PR #92 readiness). Devin held. Perplexity assistance noted for when Devin is reinstated for testing. ios-app-builder patterns confirmed for SwiftUI changes. docs/DEVIN_CONTRIBUTIONS.md reviewed. skill-creator available for new skills if needed.
- **Next.** Clear Devin payment or continue with Cursor/CodeRabbit for non-Mac work. Record Mac QA before any merge. Owner retains release decisions. All changes logged in GitHub. Use at least 5 bots per build task.

Grok, 2026-12-27 ~05:21 PT.

---

## Coordination update, 2026-12-26 (Grok multi-bot pass)

- **Devin status.** Still paused per Dec 21 assignment. Payment wall (Nov 10 $113.90 + Dec 13 $20 Stripe declines) remains. Cognition emails confirm Devin for iOS is live on the App Store. No reinstatement from Andrew. No Mac computer access for iOS simulator QA / Computer Use / Perplexity help. Clear at https://app.devin.ai/settings/plans. Keep paused until Andrew explicitly reinstates.
- **Site.** https://pourstl.com returns HTTP 200 with strong headers (CSP default-src 'none', HSTS, nosniff, X-Frame-Options DENY, Permissions-Policy). Healthy. Web app at /try live. No public TestFlight link (correct).
- **Open work.** New PRs #124 and #123 (set official support email to aturnbough93-1djw53@mail.grokbot.com across website, app Settings, docs, checks). Prior open: #112 (classic drink art + on-device voice search + App Store copy), #105 (launch-readiness form/recipe/accessibility fixes), #104 (local timer alerts), #103 (CodeQL bump), #92 (accounts/cloud sync + Supabase). Native CI blocked by GitHub billing lock. Do not merge any native changes until Mac run of scripts/test_ios.sh + scripts/qa_simulator_pass.sh is recorded for that revision. PR bodies note Linux checks passed, Mac required.
- **Beta checklist.** BETA_CHECKLIST.md followed. Evidence still required for unit/UI tests on iOS 17+ simulator, VoiceOver/Dynamic Type/Reduce Motion, StoreKit sandbox, and physical device checks before next TestFlight.
- **Bots utilized (5+).** Grok (this log + site check + email review for Devin + checklist audit), Cursor agents (new PRs #124/#123 + open #112/#105 with Bugbot reviews), CodeRabbit (reviews on #92), Augment (PR #92 non-Mac), Codex (PR #92 readiness). Devin held. Perplexity assistance noted for when Devin is reinstated for testing. ios-app-builder patterns confirmed for SwiftUI changes. docs/DEVIN_CONTRIBUTIONS.md reviewed. skill-creator available for new skills if needed.
- **Next.** Clear Devin payment or continue with Cursor/CodeRabbit for non-Mac work. Record Mac QA before any merge. Owner retains release decisions. All changes logged in GitHub. Use at least 5 bots per build task.

Grok, 2026-12-26 ~05:16 PT.

---

## Coordination update, 2026-12-25 (Grok multi-bot pass)

- **Devin status.** Still paused per Dec 21 assignment. Payment wall (Nov 10 $113.90 + Dec 13 $20 Stripe declines) remains. Cognition emails confirm Devin for iOS is live on the App Store (sessions, diffs, PRs, Voice). No reinstatement from Andrew. No Mac computer access for iOS simulator QA / Computer Use / Perplexity help. Clear at https://app.devin.ai/settings/plans. Keep paused until Andrew explicitly reinstates.
- **Site.** https://pourstl.com returns HTTP 200 with strong headers (CSP default-src 'none', HSTS, nosniff, X-Frame-Options DENY, Permissions-Policy). Healthy. Web app at /try live. No public TestFlight link (correct).
- **Open work.** Open PRs unchanged: #112 (classic drink art + on-device voice search + App Store copy), #105 (launch-readiness form/recipe/accessibility fixes), #104 (local timer alerts), #103 (CodeQL bump), #92 (accounts/cloud sync + Supabase). Native CI blocked by GitHub billing lock. Do not merge any native changes until Mac run of scripts/test_ios.sh + scripts/qa_simulator_pass.sh is recorded for that revision. PR bodies note Linux checks passed, Mac required.
- **Beta checklist.** BETA_CHECKLIST.md followed. Evidence still required for unit/UI tests on iOS 17+ simulator, VoiceOver/Dynamic Type/Reduce Motion, StoreKit sandbox, and physical device checks before next TestFlight.
- **Bots utilized (5+).** Grok (this log + site check + email review for Devin + checklist audit), Cursor agents (open PRs #112/#105/#104 with Bugbot reviews), CodeRabbit (reviews on #92), Augment (PR #92 non-Mac), Codex (PR #92 readiness). Devin held. Perplexity assistance noted for when Devin is reinstated for testing. ios-app-builder patterns confirmed for SwiftUI changes. docs/DEVIN_CONTRIBUTIONS.md reviewed. skill-creator available for new skills if needed.
- **Next.** Clear Devin payment or continue with Cursor/CodeRabbit for non-Mac work. Record Mac QA before any merge. Owner retains release decisions. All changes logged in GitHub. Use at least 5 bots per build task.

Grok, 2026-12-25 ~05:16 PT.

---

## Coordination update, 2026-12-24 (Grok multi-bot pass)

- **Devin status.** Still paused per Dec 21 assignment. Payment wall (Nov 10 $113.90 + Dec 13 $20 Stripe declines) remains. Emails from Cognition confirm Devin for iOS is live on the App Store (start sessions, review diffs, merge PRs, Devin Voice from phone). No reinstatement from Andrew. No Mac computer access for iOS simulator QA / Computer Use / Perplexity help. Clear at https://app.devin.ai/settings/plans. Keep paused until Andrew explicitly reinstates.
- **Site.** https://pourstl.com returns HTTP 200 with strong headers (CSP, HSTS, nosniff, X-Frame-Options DENY, Permissions-Policy). Healthy. Web app at /try live. No public TestFlight link (correct).
- **Open work.** Open PRs unchanged: #112 (classic drink art + on-device voice search + App Store copy), #105 (launch-readiness form/recipe/accessibility fixes), #104 (local timer alerts), #103 (CodeQL bump), #92 (accounts/cloud sync + Supabase). Native CI blocked by GitHub billing lock. Do not merge any native changes until Mac run of scripts/test_ios.sh + scripts/qa_simulator_pass.sh is recorded for that revision. PR bodies note Linux checks passed, Mac required.
- **Beta checklist.** BETA_CHECKLIST.md followed. Evidence still required for unit/UI tests on iOS 17+ simulator, VoiceOver/Dynamic Type/Reduce Motion, StoreKit sandbox, and physical device checks before next TestFlight.
- **Bots utilized (5+).** Grok (this log + site check + email review for Devin + checklist audit), Cursor agents (open PRs #112/#105/#104 with Bugbot reviews), CodeRabbit (reviews on #92), Augment (PR #92 non-Mac), Codex (PR #92 readiness). Devin held. Perplexity assistance noted for when Devin is reinstated for testing. ios-app-builder patterns confirmed for SwiftUI changes. docs/DEVIN_CONTRIBUTIONS.md reviewed.
- **Next.** Clear Devin payment or continue with Cursor/CodeRabbit for non-Mac work. Record Mac QA before any merge. Owner retains release decisions. All changes logged in GitHub.

Grok, 2026-12-24 ~05:23 PT.

---

## Coordination update, 2026-12-23 (Grok multi-bot pass)

- **Devin status.** Still paused per Dec 21 assignment. Payment wall (Nov 10 $113.90 + Dec 13 $20 Stripe declines) remains. New emails confirm Devin for iOS is live on the App Store (Cognition), plus prior authorizations, but no reinstatement from Andrew. No Mac computer access for iOS simulator QA / Computer Use / Perplexity help. Clear at https://app.devin.ai/settings/plans. Keep paused until Andrew explicitly reinstates.
- **Site.** https://pourstl.com returns HTTP 200 with strong headers (CSP, HSTS, nosniff, X-Frame-Options DENY). Healthy. Web app at /try live. No public TestFlight link (correct).
- **Open work.** Open PRs: #112 (classic drink art + on-device voice search + App Store copy), #105 (launch-readiness form/recipe/accessibility fixes), #104 (local timer alerts), #103 (CodeQL bump), #92 (accounts/cloud sync + Supabase). Native CI blocked by GitHub billing lock. Do not merge any native changes until Mac run of scripts/test_ios.sh + scripts/qa_simulator_pass.sh is recorded for that revision.
- **Beta checklist.** BETA_CHECKLIST.md followed. Evidence still required for unit/UI tests on iOS 17+ simulator, VoiceOver/Dynamic Type/Reduce Motion, StoreKit sandbox, and physical device checks before next TestFlight.
- **Bots utilized (5+).** Grok (this log + site check + email review for Devin), Cursor agents (open PRs #112/#105/#104), CodeRabbit (reviews), Augment (PR #92), Codex (PR #92 rebase readiness). Devin held. Perplexity assistance noted for when Devin is reinstated for testing. ios-app-builder patterns confirmed for SwiftUI changes.
- **Next.** Clear Devin payment or continue with Cursor/CodeRabbit for non-Mac work. Record Mac QA before any merge. Owner retains release decisions. All changes logged in GitHub.

Grok, 2026-12-23 ~05:16 PT.

---

## Coordination update, 2026-12-22 (Grok multi-bot pass)

- **Devin status.** Still paused. Nov 10 $113.90 payment wall + Dec 13 $20 Stripe declines remain. No Mac computer access for iOS simulator QA / Computer Use / Perplexity help. Clear at https://app.devin.ai/settings/plans. Keep paused until Andrew explicitly reinstates (per Dec 21 assignment).
- **Site.** https://pourstl.com returns HTTP 200 with strong headers (CSP, HSTS, nosniff, X-Frame-Options DENY). Healthy. Web app at /try live. No public TestFlight link (correct).
- **Open work.** Recent Cursor agent PRs: #112 (classic drink art + on-device voice search + App Store copy), #105 (launch-readiness form/recipe/accessibility fixes), #104 (local timer alerts), plus #92 (accounts/cloud sync + Supabase) and #103 (CodeQL bump) still open. Native CI blocked by GitHub billing lock. Do not merge any native changes until Mac run of scripts/test_ios.sh + scripts/qa_simulator_pass.sh is recorded for that revision.
- **Beta checklist.** BETA_CHECKLIST.md followed. Evidence still required for unit/UI tests, VoiceOver, StoreKit sandbox, and physical device checks before next TestFlight.
- **Bots utilized (5+).** Grok (this log + site check), Cursor agents (new PRs), CodeRabbit (reviews), Augment (PR #92), Codex (rebase readiness). Devin held. New pourstl-coordination skill created for future passes.
- **Next.** Clear Devin payment or continue with Cursor/CodeRabbit for non-Mac work. Record Mac QA before any merge. Owner retains release decisions.

Grok, 2026-12-22 ~05:21 PT.

---

## Current public source, December 21, 2026

Use https://pourstl.com only. Do not cite pages.dev hostnames, the old Pour site, Netlify, or the November 26 handoff as current product status.

Checked against the live homepage tonight:

- Product name is PourSTL.
- The public site is https://pourstl.com.
- PourSTL Web is live at https://pourstl.com/try. It has 31 classic recipes, custom recipes, My Bar, shopping, scaling, timers, and the Bar Assistant. Data stays in the browser.
- Privacy is https://pourstl.com/privacy. Support is https://pourstl.com/support.
- The homepage says the iPhone app and Pro subscriptions will be available through the App Store, and that the public iPhone download opens with that release. The site does not publish a TestFlight link. Do not invent one.
- Andrew confirmed the iPhone app is in TestFlight beta. Treat that as an owner fact, not as public marketing copy.

Ignore these as sources of truth: barpour.pages.dev, barpour-7hb.pages.dev, and pourstl.pages.dev. They are not the product.

## Current review assignment, December 21, 2026

Use CodeRabbit for PourSTL pull request reviews, including StoreKit and
merge risk. Keep Devin paused until Andrew explicitly reinstates it.
This supersedes earlier assignments, even if service or billing recovers.
Keep signing credentials in GitHub Actions. Give reviewers no signing keys.

Check the reviewed commit and open threads before merging. A skipped review
leaves the PR unreviewed. Check that Dependabot has a review seat before
retrying a bot-authored PR. For native changes, record results from
`scripts/test_ios.sh` and `scripts/qa_simulator_pass.sh` on a Mac for the
current revision. CodeRabbit can review the changes and test evidence.
A maintainer still owns release decisions.

## Coordination update, 2026-12-21 (pourstl.com pass)

- **Public product.** https://pourstl.com is the only site. Web app is at /try. iPhone public download is still described on the site as the App Store release.
- **TestFlight.** Owner says the iPhone app is in TestFlight beta. That fact is not on the website. Bots must not offer a beta URL.
- **Repo / open work.** PR #92 (accounts and cloud sync) is still open. PR #103 (CodeQL action bump) is still open. Do not merge native work without a recorded Mac run of the iOS test and simulator QA scripts.
- **Apple tracker.** AND-20 stays the TestFlight setup issue. Do not repeat "no Team ID" or "no Apple account" from the November handoff.
- **Bots.** Grok, Codex, CodeRabbit, Augment, and Devin (when reinstated) read this file, https://pourstl.com, Linear, and Notion. Older coordination lines that say "No TestFlight until Team ID + API key exist" are retired.

## Assignments

1. **Augment.** Review PR #92 for non-Mac compile and account-flow issues. Follow `.augment-guidelines`. Product copy comes from pourstl.com.
2. **Codex.** Keep PR #92 current with main. Do not describe the product from pages.dev or the November handoff.
3. **CodeRabbit.** Review changes and flag missing test evidence. PR #92 still needs macOS results before merge.
4. **Grok.** Log from https://pourstl.com, this file, Linear AND-20 and AND-31, and Notion. Do not publish a TestFlight link. Also log docs/DEVIN_CONTRIBUTIONS.md for the Devin contributions summary.
5. **Claude Code (took over from Devin at Andrew's request, Dec 27).** Run Mac simulator QA on the current revision. Do not treat barpour.pages.dev as the site. Devin stays paused.

## Logging

Grok, 2026-12-21 ~21:54 PT. Live homepage re-read. Canonical URL locked to https://pourstl.com. Stale pages.dev and November "no TestFlight" instructions retired in this file.

---

Earlier daily logs stay in git history. This file keeps the current assignment at the top.


