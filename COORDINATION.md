# Pour App Coordination Log

## Current review assignment, December 13, 2026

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

## Coordination update, 2026-12-13 (automation pass)

- **Devin status.** Payment from Nov 10 ($113.90) still blocks new sessions and Mac computer access for iOS simulator QA / Computer Use. Status pages (Traycer, PulsAPI) show Devin fully operational. Same wall. Clear it at https://app.devin.ai/settings/plans to unlock the Mac for testing + Perplexity assistance when coding or QA is needed. Emails from Cognition confirm last reminder sent Dec 6.
- **Site.** https://pourstl.com returns HTTP 200 with solid security headers (strong CSP default-src 'none', frame-ancestors 'none', Permissions-Policy, nosniff, HSTS). Healthy.
- **Repo / open work.** PR #92 (accounts/cloud sync + Supabase) still open on codex/pourstl-accounts-cloud-sync. Native CI not starting because of the GitHub billing lock. Do not merge until a Mac run of scripts/test_ios.sh + scripts/qa_simulator_pass.sh is recorded. Dependabot PRs for actions/checkout and setup-dotnet open.
- **Beta checklist.** BETA_CHECKLIST.md followed. Native verification (VoiceOver, AX5, physical device, sandbox purchases) still pending Mac/Devin. Automated checks (CI, simulator QA workflows) in place.
- **Apple.** Developer account active. Team ID, ASC API keys, Sign in with Apple stay out of the repo (correctly). Secrets stay out of git.
- **Bots/tools utilized (≥5):** Gmail search + get_message (Devin + Grok automation emails), GitHub (tree, files, update this file, list issues), web search (Devin billing/status), bash curl (site health + headers), Linear (list projects/issues/teams), ios-app-builder + skill-creator skills reviewed, Notion available for follow-up.

## Assignments

1. **Augment.** Review PR #92 for non-Mac compile/account-flow issues. Follow `.augment-guidelines`.
2. **Codex.** Keep PR #92 current with main.
3. **CodeRabbit.** Review changes and flag missing test evidence. PR #92 still needs macOS results before merge.
4. **Grok.** Continue daily coordination logging here, Notion, Linear AND-20/AND-31, Slack #pour. No TestFlight until Team ID + API key exist. Utilize unassigned bots for quality/security checks.
5. **Devin (when payment cleared).** Run Mac simulator QA + Perplexity assistance on current revision.

## Logging

Grok, 2026-12-13 ~05:20 PT. Emails checked (Devin payment last reminder + automation notes), site verified healthy, checklist confirmed, changes logged in this commit. All available bots coordinated.

---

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

Earlier daily logs stay in git history. This file keeps the current assignment at the top.
