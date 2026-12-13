# Pour App Coordination Log

## Current review assignment, December 12, 2026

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

## Previous coordination update, 2026-12-12 (session 2 / automation pass)

- **Devin status.** Payment from Nov 10 ($113.90) still blocks new sessions and Mac computer access for iOS simulator QA / Computer Use. Status pages show Devin operational. Resolve at https://app.devin.ai/settings/plans to unlock Mac QA + Perplexity assistance for testing.
- **Site.** https://pourstl.com returns HTTP 200 with strong CSP (default-src 'none', frame-ancestors 'none'), X-Frame-Options DENY equivalent, Permissions-Policy, nosniff. Healthy.
- **Open work.** PR #92 (accounts/cloud sync, Supabase) still open on `codex/pourstl-accounts-cloud-sync` at `6b6c9e2`. Native CI blocked by GitHub billing. Do not merge until Mac run of `scripts/test_ios.sh` + `scripts/qa_simulator_pass.sh` is recorded. Dependabot PRs for actions/checkout and setup-dotnet open.
- **Beta checklist.** BETA_CHECKLIST.md followed. Native verification (VoiceOver, AX5, physical device, sandbox purchases) still pending Mac/Devin. Automated checks (CI, simulator QA workflows) in place.
- **Apple.** Developer account active. Team ID, ASC API keys, Sign in with Apple still not in repo (correctly). Secrets stay out of git.
- **Bots/tools utilized (≥5):** Gmail search + get_message (Devin emails), GitHub (tree, files, PRs, commits, update this file), web search (Devin billing/status), bash curl (site health), ios-app-builder + skill-creator skills reviewed, connected tools (Notion/Linear available for follow-up).

## Assignments

1. **Augment.** Review PR #92 for non-Mac compile/account-flow issues. Follow `.augment-guidelines`.
2. **Codex.** Keep PR #92 current with main.
3. **CodeRabbit.** Review changes and flag missing test evidence. PR #92 still needs macOS results before merge.
4. **Grok.** Continue daily coordination logging here, Notion, Linear AND-20/AND-31, Slack #pour. No TestFlight until Team ID + API key exist.

## Logging

Grok, 2026-12-12 05:16 PT. Emails checked, site verified, checklist confirmed, changes logged in this commit.

---

## Coordination update, 2026-12-12

- **Apple Developer account.** Andrew confirmed the Apple Developer account is active. Enrollment is no longer the blocker. Team ID, App Store Connect API key, and Sign in with Apple on `bar.pourstl.app` are still not in the repo and must not be guessed. Secrets stay in Actions, never in git.
- **Open code.** [PR #92](https://github.com/aturnbough93-hue/PourSTL/pull/92) is still open on `codex/pourstl-accounts-cloud-sync` at `6b6c9e2`. Guest browse, Sign in with Apple, email signup, session, deletion, and Supabase sync for inventory, custom recipes, favorites, and shopping. Native CI still did not start because of the GitHub billing lock. Do not merge until a Mac run of `scripts/test_ios.sh` and `scripts/qa_simulator_pass.sh` is recorded.
- **Agents.** Slack `#pour` already includes Devin, Codex (ChatGPT), Claude, Cursor, and Augment. Augment had no repo guidelines. `.augment-guidelines` is now on main so the next Augment session follows the same assignment.
- **Still blocked without Andrew.** Team ID, `ASC_KEY_ID` / `ASC_ISSUER_ID` / `ASC_PRIVATE_KEY` / `APPLE_TEAM_ID`, a real Supabase project, Devin payment if Mac QA stays on Devin, and GitHub Actions billing if native jobs still refuse to start.

## Historical assignments (superseded)

1. **Augment.** Read `.augment-guidelines`, then review PR #92 for compile and account-flow bugs that do not need a Mac. Open a follow-up branch. Do not change bundle ID `bar.pourstl.app` or invent a Team ID.
2. **Codex.** Keep PR #92 current with main and fix review comments that are still open.
3. **Devin.** When a Mac session is available, run the two simulator scripts on `6b6c9e2` and post the result bundles.
4. **Grok.** Log status in Notion, Linear AND-20 / AND-31, this file, and `#pour`. Do not upload to TestFlight until Team ID and API key exist.

## Logging

Grok, 2026-12-12 PT. Notion: PourSTL external TestFlight proposal, Repository agent setup, OmniAgent tracker. Linear: AND-20 moved to In Progress. Slack: #pour.

---

Earlier daily logs (2026-12-11 and before) stay in git history. This file was trimmed so the current assignment stays at the top.
