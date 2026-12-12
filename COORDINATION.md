# Pour App Coordination Log

## Coordination update, 2026-12-12

- **Apple Developer account.** Andrew confirmed the Apple Developer account is active. Enrollment is no longer the blocker. Team ID, App Store Connect API key, and Sign in with Apple on `bar.pourstl.app` are still not in the repo and must not be guessed. Secrets stay in Actions, never in git.
- **Open code.** [PR #92](https://github.com/aturnbough93-hue/PourSTL/pull/92) is still open on `codex/pourstl-accounts-cloud-sync` at `6b6c9e2`. Guest browse, Sign in with Apple, email signup, session, deletion, and Supabase sync for inventory, custom recipes, favorites, and shopping. Native CI still did not start because of the GitHub billing lock. Do not merge until a Mac run of `scripts/test_ios.sh` and `scripts/qa_simulator_pass.sh` is recorded.
- **Agents.** Slack `#pour` already includes Devin, Codex (ChatGPT), Claude, Cursor, and Augment. Augment had no repo guidelines. `.augment-guidelines` is now on main so the next Augment session follows the same assignment.
- **Still blocked without Andrew.** Team ID, `ASC_KEY_ID` / `ASC_ISSUER_ID` / `ASC_PRIVATE_KEY` / `APPLE_TEAM_ID`, a real Supabase project, Devin payment if Mac QA stays on Devin, and GitHub Actions billing if native jobs still refuse to start.

## Assignments

1. **Augment.** Read `.augment-guidelines`, then review PR #92 for compile and account-flow bugs that do not need a Mac. Open a follow-up branch. Do not change bundle ID `bar.pourstl.app` or invent a Team ID.
2. **Codex.** Keep PR #92 current with main and fix review comments that are still open.
3. **Devin.** When a Mac session is available, run the two simulator scripts on `6b6c9e2` and post the result bundles.
4. **Grok.** Log status in Notion, Linear AND-20 / AND-31, this file, and `#pour`. Do not upload to TestFlight until Team ID and API key exist.

## Logging

Grok, 2026-12-12 PT. Notion: PourSTL external TestFlight proposal, Repository agent setup, OmniAgent tracker. Linear: AND-20 moved to In Progress. Slack: #pour.

---

Earlier daily logs (2026-12-11 and before) stay in git history. This file was trimmed so the current assignment stays at the top.
