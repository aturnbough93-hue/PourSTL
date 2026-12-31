# PourSTL release controls

These files keep Cloudflare Pages as the publisher for new website changes on GitHub `main`. CircleCI can record a successful publication, switch between retained production versions, validate the website, and run separate unsigned iPhone checks. Installing the files alone does not connect the project or start a release.

## What each path does

| File and mode | Action | Gate |
| --- | --- | --- |
| `.circleci/pourstl.yml` with `idle` | Runs no jobs | Default |
| `web-checks` | Checks the website, builds production output locally, then runs offline tests | Reviewed full commit SHA |
| `ios-qa` | Checks release metadata, runs PourSTLQA unit and UI tests on a fresh iPhone simulator, builds unsigned Release for that simulator | Reviewed SHA, manual Mac approval |
| `record-production` | Runs website checks, confirms the exact GitHub commit is live, and creates a marker for the current Pages deployment | Reviewed SHA, Pages UUID, manual approval, read-only context |
| `.circleci/deploy.yml` | Re-activates a newer, previously successful production artifact, for example after rollback | Deploys UI selection, manual approval, switch context |
| `.circleci/rollback.yml` | Restores a specific older, successful production artifact | Deploys UI selection, manual approval, switch context |

The release component is `pourstl-web`, environment `production`, namespace `default`. The version is the **full Cloudflare Pages deployment UUID**. Git commits identify source. A deployment UUID selects one precise build, even if multiple builds share a commit. Only the existing `pourstl` Pages project and `pourstl.com` binding qualify. The separate Bar Assistant Worker, DNS, paid plans, Apple signing, TestFlight groups, and app distribution stay outside these workflows.

The existing GitHub integration still publishes changes to main. CircleCI approvals govern only these CircleCI workflows and cannot stop that integration. A branch push may also launch a Pages preview. Deploy and rollback use Cloudflare’s documented rollback operation to activate a selected existing production artifact in either direction. The switch never rebuilds a mutable branch. Preview or deleted artifacts cannot be used. The first rollout of new code still uses the existing reviewed GitHub release process.

## Before activation

1. Inspect the current project and GitHub App selection in the existing CircleCI organization. Reuse any PourSTL project already present. If access is missing, obtain authorization for this repository alone at `aturnbough93-hue/PourSTL`. Leave unrelated repository selections unchanged. Do not grant all repositories or share another project's credentials.
2. Review the diff and test it on a separate branch. Obtain approval before publishing a branch or PR, changing live permissions, merging, running hosted jobs or switching production. The project must use reviewed default-branch config and checkout from the same repository and revision. Confirm the Free plan, remaining credits, no paid overages and no conflicting work. Check feature availability on that plan. Leave a feature off if it would incur charges.
3. Run the local checks below. In an authorized environment, use the installed CircleCI CLI to compile each YAML file. Confirm the project supports GitHub App deployment pipelines and release validation. Compilation and registration are independent.
4. After review and merge, create or reuse a manual pipeline named `pourstl-checks` with configuration path `.circleci/pourstl.yml`. This keeps default-configuration work in other branches independent. Then create or reuse the `deploy` and `rollback` definitions at the paths above. Do not add push triggers, schedules or label triggers. In **Project Settings → Deploys**, designate each definition for its matching role. Confirm component and environment names match exactly. Leave automatic rollback off. Check `circleci pipeline list --json` and `circleci deploy settings --json` where supported.
5. Start with the read-only context and a verified monitor. Keep the switch context unavailable until a read-only rehearsal has demonstrated a correctly matched event in the Release Validation panel.

## Credentials and cost controls

Use project-restricted CircleCI contexts. Restrict access to trusted release maintainers and require a protected main branch for both config and checkout. Disable SSH reruns with secrets. An example context restriction is `pipeline.git.branch == "main" and pipeline.config.ref == "refs/heads/main" and not job.ssh.enabled`. Confirm the project's actual config refs before use. Stop if equivalent restrictions cannot be enforced. Never put credentials in project-wide variables, pipeline parameters, source code, chat or logs.

| Context | Required settings |
| --- | --- |
| `pourstl-pages-read` | `CLOUDFLARE_ACCOUNT_ID`, a Pages Read token under `CLOUDFLARE_API_TOKEN`, and `POURSTL_VALIDATION_READY=pourstl_web_health` only after connecting the monitor |
| `pourstl-pages-switch` | The same account and readiness setting, a distinct Pages Write token with read access for that account, and `POURSTL_PAGES_SWITCH=approved` only after explicit activation approval |

Account-scoped Pages Write can reach other projects in that account. The script fixes the project name and checks the Git source. Repository and context protections remain essential. The readiness settings are operator acknowledgements, not proof of connectivity. Recovery remains possible without a working monitor. Never expose the validation secret to the release jobs.

For the normal configuration use `reviewed_sha` equal to the full Git SHA. For `record-production` also set `pages_version` to the current Pages production UUID. Use identical main config and checkout. Start with `web-checks`. Mac QA is a separate opt-in job on Xcode 26.6 and M4 Pro Medium with a 20-minute internal budget for the native script. Checkout, metadata checks, and executor startup are additional. This budget does not enforce a billing limit. Verify credits before approval. Review the native JSON summary if it passes. It proves neither physical-device compatibility nor signed distribution.

## Validation and recovery

During record or deploy, the release job owns the final status. After deployment the job checks the canonical production ID, the homepage, browser app, privacy and support pages, expected headers, missing-route behavior, the read-only analytics method guard and the public cache version against the selected deployment. A failed check sets FAILED. A failure after switching traffic does **not** undo the switch. Rollback uses the same immediate checks, with no automatic rollback loop.

Connect a monitor capable of an authenticated JSON POST. Generate the validation webhook secret inside **CircleCI Organization Settings → Deploys** and store it directly in the monitor's secret store. Use the organization UUID, not its web slug. Send a bearer-authenticated POST to `https://circleci.com/api/v3/deploy/hooks/{ORG_UUID}/validate`. Use the actual release ID for every event.

```json
{
  "component_name": "pourstl-web",
  "env": "production",
  "signal_name": "pourstl_web_health",
  "version": "<current Pages deployment UUID>",
  "status": "firing"
}
```

One `firing` event fails the ten-minute window. A healthy probe reports `resolved`. The included `.circleci/monitor.py` performs one public probe when explicitly run. By default it prints the event locally. Only the optional `--send` flag posts it using `CIRCLECI_VALIDATION_ORG_ID` and `CIRCLECI_VALIDATION_SECRET` from the monitor environment. No monitoring schedule or third-party service is created. Feed probes from an authorized monitor for the entire window. Keep one version under validation at a time.

**Silence can pass the window.** A delivered webhook does not prove a match. With approval, first record the current live version without a Pages write. Verify an event with the exact signal, environment, component and version in that release’s validation panel. Prove the failure path in an isolated environment before enabling production switching. Do not send a synthetic failure to production.

Before any switch, compare the current and target IDs with live Pages history, inspect both source commits, and rule out pending main deployments. The script rechecks live state immediately before the one switch request. The external Git integration can race that check. After ambiguous responses or cancellations inspect Pages directly before retrying. If CircleCI is unavailable, an authorized operator can restore a retained healthy production version in Cloudflare Pages. Recover or revert the bad source in a separately approved PR to prevent the next main publication from bringing it back. To disable this setup, withhold approvals, disable the switch context and remove the pipeline designations after approval. Removing CI files does not revert an existing deployment.

## Local verification

Run from the repository root. The structural checker needs PyYAML. The website checks use Node and Python. The CircleCI CLI step needs the configured service and is separate from offline tests.

```bash
bash .circleci/web_checks.sh
python3 .circleci/check_config.py
python3 scripts/check_release.py -v
```

Where the CLI is available and authorized, run each compilation check before registering anything.

```bash
circleci config validate .circleci/pourstl.yml
circleci config validate .circleci/deploy.yml
circleci config validate .circleci/rollback.yml
```

## References

- [PourSTL GitHub and Pages publishing workflow](https://github.com/aturnbough93-hue/PourSTL/blob/d7f0f254d0f950efe8c233f22e12aae141ce3c10/website/README.md)
- [CircleCI deploy markers](https://circleci.com/docs/guides/deploy/configure-deploy-markers/), [deploy pipeline](https://circleci.com/docs/guides/deploy/set-up-deploys/) and [pipeline variables](https://circleci.com/docs/reference/variables/)
- [CircleCI release validation](https://circleci.com/docs/guides/deploy/smart-deployments-overview/) and [context restrictions](https://circleci.com/docs/guides/security/contexts/)
- [Cloudflare Pages rollback eligibility](https://developers.cloudflare.com/pages/configuration/rollbacks/) and [switch endpoint](https://developers.cloudflare.com/api/pages/deployments/methods/rollback/)
