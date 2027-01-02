#!/usr/bin/env python3
"""Post a short XCTest failure summary to the pull request when a token exists.

Codemagic's GitHub check only reports the step exit code. A comment is readable
without a Codemagic login. The script does nothing when no GitHub token is set.
"""

import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path


def token():
    for name in ("GITHUB_TOKEN", "GH_TOKEN", "GITHUB_PAT"):
        value = os.environ.get(name, "").strip()
        if value:
            return value
    return ""


def main() -> int:
    summary_path = Path(sys.argv[1]) if len(sys.argv) > 1 else None
    summary = summary_path.read_text(errors="replace").strip() if summary_path and summary_path.is_file() else ""
    if not summary:
        print("No failure summary to publish.")
        return 0
    auth = token()
    if not auth:
        print("No GitHub token is available, so the failure summary stayed in the build log.")
        return 0
    repo = os.environ.get("CM_REPO_SLUG") or os.environ.get("GITHUB_REPOSITORY") or ""
    sha = os.environ.get("CM_COMMIT") or ""
    pr = os.environ.get("CM_PULL_REQUEST_NUMBER") or os.environ.get("PR_NUMBER") or "148"
    workflow = os.environ.get("CM_WORKFLOW_NAME") or "Codemagic"
    build = os.environ.get("CM_BUILD_ID") or ""
    if "/" not in repo or not sha:
        print("Repository or commit is missing, so the failure summary was not published.")
        return 0
    body = (
        f"Codemagic `{workflow}` failed on `{sha}`"
        + (f" ([build](https://codemagic.io/app/{os.environ.get('CM_PROJECT_ID', '')}/build/{build}))" if build else "")
        + ".\n\n```\n"
        + summary[:6000]
        + "\n```\n"
    )
    request = urllib.request.Request(
        f"https://api.github.com/repos/{repo}/issues/{pr}/comments",
        data=json.dumps({"body": body}).encode(),
        headers={
            "Accept": "application/vnd.github+json",
            "Authorization": f"Bearer {auth}",
            "Content-Type": "application/json",
            "User-Agent": "pourstl-ci",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            print(f"Published failure summary to PR #{pr}: HTTP {response.status}")
    except urllib.error.HTTPError as exc:
        print(f"Could not publish the failure summary: HTTP {exc.code}")
    except urllib.error.URLError as exc:
        print(f"Could not publish the failure summary: {exc.reason}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
