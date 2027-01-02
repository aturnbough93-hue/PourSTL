# Move PourSTL from GitHub to GitLab

Status, December 27, 2026: Andrew chose GitLab as the new home. The move has not
started, so GitHub is still the live host.

Xcode Cloud works with [GitHub, GitLab and Bitbucket](https://developer.apple.com/documentation/xcode/setting-up-your-project-to-use-xcode-cloud).
GitLab can also [import issues and pull requests](https://docs.gitlab.com/user/project/import/github/)
from GitHub. Do the steps in order. GitHub keeps working until step 5.

## 1. Import the repository

Import after the release branch (#126) is tested and merged. On GitLab's Free plan
the import is a one-time copy. Keeping it
[in sync with GitHub](https://docs.gitlab.com/user/project/import/github/#mirror-a-repository-and-share-pipeline-status)
needs a paid plan, so work pushed to GitHub later would be missing.

1. In GitLab, select **Create new (+) → New project/repository → Import project → GitHub → Connect with GitHub**.
2. Import `PourSTL`.
3. Check that `main`, the open pull requests (now merge requests) and the issues arrived.

GitLab may ask you to [verify a phone number or card](https://docs.gitlab.com/security/identity_verification/)
before it runs pipelines.

## 2. Check the pipeline

[`.gitlab-ci.yml`](../.gitlab-ci.yml) runs the website, release metadata and Bar
Assistant Worker checks on merge requests and on `main`. It needs no secrets.
Open a small merge request and confirm that all three jobs pass.

## 3. Move the website deploy

The site stays in the Cloudflare Pages project `pourstl`, so the domain, DNS and
analytics binding do not change. Cloudflare supports
[deploying to an existing project this way](https://developers.cloudflare.com/pages/configuration/git-integration/).

1. In Cloudflare, open **pourstl → Settings → Build → Branch control**. Turn off
   **Enable automatic production branch deployments** and set the preview branch
   to **None**. Branch previews stop at this point.
2. Create a Cloudflare API token that has only the **Cloudflare Pages: Edit** permission.
3. In GitLab, open **Settings → CI/CD → Variables**. Add `CLOUDFLARE_API_TOKEN`
   (masked and protected) and `CLOUDFLARE_ACCOUNT_ID` (protected).
4. Run the pipeline on `main`. The `deploy-website` job appears only when both variables exist.
5. Check https://pourstl.com, `/try`, `/privacy`, `/support`, and that an unknown URL returns 404.

To go back, turn automatic deployments on again and delete the two variables.

The Bar Assistant Worker is deployed separately and is not affected.

## 4. Set up Xcode Cloud

Apple requires the [first workflow](https://developer.apple.com/documentation/xcode/configuring-your-first-xcode-cloud-workflow)
to be created in Xcode on a Mac. After the first build, everything can be managed in App Store Connect.

1. On the Mac, sign in to Xcode with the Apple Developer account. Clone the GitLab
   project and open `PourSTL.xcodeproj`.
2. In the Report navigator, select **Cloud → Get Started** and choose PourSTL.
3. Select **Grant Access** and authorize GitLab. This needs the
   [Maintainer role](https://developer.apple.com/documentation/xcode/connecting-xcode-cloud-to-gitlab) on the project.
4. Start the first build.
5. In App Store Connect, open **PourSTL → Xcode Cloud → Settings → Build Number**
   and set the next number above the highest existing build. Xcode Cloud starts
   at 1, and version 1.0.0 already has builds.
6. Create two workflows and start both by hand:

| Workflow | Action | Scheme |
| --- | --- | --- |
| Check | Test on an iPhone 17 Pro Max or 16 Pro Max simulator | `PourSTLQA` |
| Release | Archive for TestFlight and the App Store | `PourSTL` |

Remove the default start condition that builds every change to `main`. The daily
log commits would use up the included compute hours.

Do not choose internal testing only for Release. Apple
[does not let those builds go to customers](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/).
`scripts/testflight_upload.sh` on `main` uploads that kind, so its builds cannot
be submitted to the App Store.

Choose Xcode 26 or later for both. Apple has
[rejected uploads from older versions](https://developer.apple.com/news/upcoming-requirements/)
since April 28, 2026. For Check, choose Xcode 26.2 if it is offered. The purchase
tests fail on iOS 26.3 to 26.5 simulators because of
[a fault in Apple's test tool](https://developer.apple.com/forums/thread/826971).

Both schemes are shared, signing is automatic, and the app has no package
dependencies. It should need no project changes or `ci_scripts`, but no Xcode
Cloud build has been tried yet.

Without a Mac, use Codemagic or CircleCI. Both compile and test the app, and
neither signs or uploads anything. Both also work with GitLab, so connect them to
the GitLab project after the import.

- **Codemagic** already has PourSTL set up and uses Xcode 26.2. The two workflows in
  [`codemagic.yaml`](../codemagic.yaml) run on each push to the 1.0 release branch.
  For any other branch, start them by hand or through the API.
- **CircleCI** has to be connected first. [`.circleci/config.yml`](../.circleci/config.yml)
  then runs on each push to a branch it lists. It uses Xcode 16.4, so its results
  do not cover the Xcode that App Store builds need.

## 5. Retire GitHub

Do this only after steps 1 to 4 work.

- Reconnect the tools that sign in through GitHub, such as Cursor, Codex,
  CodeRabbit and Linear. Check first that each one supports GitLab. Claude Code
  on the web [has no built-in GitLab connection](https://code.claude.com/docs/en/claude-code-on-the-web).
- Change the private reporting link in `SECURITY.md` to a GitLab confidential issue.
- Update the GitHub links and steps in `README.md`, `BETA_CHECKLIST.md`,
  `website/README.md`, `.augment-guidelines`, and `docs/` (`HANDOFF.md`,
  `TESTFLIGHT.md`, `DOMAIN_SETUP.md`, `PERSONAL_TESTING.md`).
- Remove `.github/`. First update `test_testflight_upload_automation` in
  `scripts/check_release.py`, which reads one of its workflows.
- CodeQL, Codacy and Defender scans stop. Nothing here replaces them yet.
- Archive the GitHub repository. Do not delete it.
