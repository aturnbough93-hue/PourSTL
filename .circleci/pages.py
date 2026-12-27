"""Operate the existing PourSTL Pages project. No code upload or Git changes."""
from __future__ import annotations

import argparse
from datetime import datetime
import json
import os
import re
import subprocess
import sys
import time
from urllib.error import HTTPError, URLError
from urllib.request import build_opener, HTTPRedirectHandler, Request


ORIGIN = "https://pourstl.com"
PROJECT = "pourstl"
OWNER = "aturnbough93-hue"
REPO = "PourSTL"
COMPONENT = "pourstl-web"
ENVIRONMENT = "production"
SIGNAL = "pourstl_web_health"
UUID = re.compile(r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}")
SHA = re.compile(r"[0-9a-f]{40}")


class Refuse(RuntimeError):
    """A precondition failed. Messages never include HTTP bodies or credentials."""


def require(condition, message):
    if not condition:
        raise Refuse(message)


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def request(url, token=None, method="GET", payload=None):
    headers = {"User-Agent": "PourSTL-release-check/1.0", "Cache-Control": "no-cache"}
    if token:
        headers["Authorization"] = "Bearer " + token
    if payload is not None:
        headers["Content-Type"] = "application/json"
    req = Request(url, data=payload, method=method, headers=headers)
    try:
        with build_opener(NoRedirect).open(req, timeout=12) as response:
            body = response.read(2_000_001)
            require(len(body) <= 2_000_000, "Response exceeds size limit.")
            return response.status, response.headers, body
    except HTTPError as exc:
        return exc.code, {}, b""
    except (URLError, TimeoutError, OSError, ValueError):
        raise Refuse("Network error. Check the actual live version before any retry.") from None


def api(path="", method="GET"):
    account = os.environ.get("CLOUDFLARE_ACCOUNT_ID", "")
    token = os.environ.get("CLOUDFLARE_API_TOKEN", "")
    require(re.fullmatch("[a-f0-9]{32}", account) and token, "Missing Pages context.")
    base = f"https://api.cloudflare.com/client/v4/accounts/{account}/pages/projects/{PROJECT}"
    status, _, body = request(base + path, token, method)
    require(status == 200, f"Cloudflare returned HTTP {status}. Inspect production before retrying.")
    data = json.loads(body)
    require(data.get("success") is True and isinstance(data.get("result"), dict),
            "Unconfirmed Cloudflare response.")
    return data["result"]


def check_source(obj):
    source = obj["source"]
    settings = source["config"]
    require(source["type"] == "github" and settings["owner"] == OWNER
            and settings["repo_name"] == REPO, "Wrong Git source.")


def check_deployment(d, version):
    require(UUID.fullmatch(version) and d["id"] == version, "Unexpected deployment ID.")
    check_source(d)
    info = d["deployment_trigger"]["metadata"]
    require(d["project_name"] == PROJECT and d["environment"] == ENVIRONMENT
            and info["branch"] == "main" and SHA.fullmatch(info["commit_hash"]),
            "Not a PourSTL main production build.")
    require(d["latest_stage"]["name"] == "deploy" and d["latest_stage"]["status"] == "success",
            "The selected deployment has not succeeded.")
    return info["commit_hash"]


def live():
    project = api()
    check_source(project)
    require(project["name"] == PROJECT and project["production_branch"] == "main"
            and "pourstl.com" in project["domains"], "Unexpected production binding.")
    current = project["canonical_deployment"]
    check_deployment(current, current["id"])
    return current


def guard_ci(action, env, head):
    require(env.get("CIRCLECI") == "true" and env.get("CIRCLE_BRANCH") == "main"
            and not env.get("CIRCLE_TAG") and env.get("CIRCLE_PROJECT_USERNAME") == OWNER
            and env.get("CIRCLE_PROJECT_REPONAME") == REPO, "Requires the PourSTL main branch.")
    require(SHA.fullmatch(head) and head == env.get("CIRCLE_SHA1") == env.get("CONFIG_SHA"),
            "Checkout and CircleCI config must be the same reviewed commit.")
    require(env.get("COMPONENT_NAME") == COMPONENT and env.get("ENVIRONMENT_NAME") == ENVIRONMENT
            and env.get("NAMESPACE") in ("default", "", "<nil>"), "Wrong release destination.")
    target = env.get("TARGET_VERSION", "")
    require(UUID.fullmatch(target), "Choose an exact Cloudflare Pages deployment UUID.")
    if action != "record":
        current = env.get("CURRENT_VERSION", "")
        require(UUID.fullmatch(current) and target != current, "Missing current ID or unchanged target.")
        require(env.get("POURSTL_PAGES_SWITCH") == "approved", "Pages switching is disabled.")
    if action != "rollback":
        require(env.get("POURSTL_VALIDATION_READY") == SIGNAL, "Connect the release monitor first.")


def preflight(action, env):
    target = env["TARGET_VERSION"]
    candidate = api("/deployments/" + target)
    commit = check_deployment(candidate, target)
    current = live()
    if action == "record":
        require(current["id"] == target and commit == env["CIRCLE_SHA1"],
                "Only the live production build of this exact revision can be recorded.")
    else:
        require(current["id"] == env["CURRENT_VERSION"], "Production moved. Start a new review.")
        old, new = [datetime.fromisoformat(d["created_on"].replace("Z", "+00:00"))
                    for d in (current, candidate)]
        require((action == "deploy" and new > old) or (action == "rollback" and new < old),
                "Use deploy for a newer production artifact and rollback for an older one.")
    print(f'{action} {current["id"]} -> {target} (source {commit})')


def activate(action, env):
    # Repeat the comparison after approval and immediately before the only write.
    preflight(action, env)
    if action == "record":
        return
    target = env["TARGET_VERSION"]
    # The Pages rollback operation can also restore a newer retained deployment.
    result = api(f"/deployments/{target}/rollback", "POST")
    require(result.get("id") == target, "Unexpected switch response. Check Pages manually.")
    # Never retry a POST after an ambiguous response.


def health():
    for route in ("/", "/try", "/privacy", "/support"):
        status, headers, body = request(ORIGIN + route)
        canonical = f'<link rel="canonical" href="{ORIGIN}{route}"'.encode()
        require(status == 200 and "text/html" in headers.get("Content-Type", "").lower()
                and b"PourSTL" in body and canonical in body,
                "Unexpected content at " + route)
        require(headers.get("X-Content-Type-Options", "").lower() == "nosniff"
                and headers.get("X-Frame-Options", "").upper() == "DENY"
                and "frame-ancestors 'none'" in headers.get("Content-Security-Policy", "")
                and "camera=()" in headers.get("Permissions-Policy", ""),
                "Missing security headers at " + route)
    status, _, worker = request(ORIGIN + "/web-app-worker.js")
    require(status == 200 and b"pourstl-web-" in worker and b"__POURSTL_BUILD__" not in worker
            and re.search(rb"cachePrefix\s*\+\s*'[a-f0-9]{16}'", worker), "Invalid web app cache version.")
    require(request(ORIGIN + "/__pourstl_missing_release_probe__")[0] == 404,
            "Missing paths must return 404.")
    require(request(ORIGIN + "/api/analytics")[0] == 405, "Analytics GET must return 405.")
    return worker


def verify(version):
    # Compare the immutable deployment and the public origin, including the web app cache.
    d = api("/deployments/" + version)
    check_deployment(d, version)
    url = d["url"].rstrip("/")
    require(re.fullmatch(r"https://[a-z0-9-]+\.pourstl\.pages\.dev", url), "Unexpected deployment origin.")
    code, _, expected = request(url + "/web-app-worker.js")
    require(code == 200 and expected, "Could not fetch the immutable worker.")
    for attempt in range(6):
        if live()["id"] == version and health() == expected and live()["id"] == version:
            print("Canonical deployment and public checks passed.")
            return
        if attempt < 5:
            time.sleep(5)
    raise Refuse("Public origin does not match the chosen deployment. Inspect Pages before retrying.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["record", "deploy", "rollback"])
    parser.add_argument("phase", choices=["preflight", "activate", "verify"])
    args = parser.parse_args()
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    guard_ci(args.action, os.environ, head)
    if args.phase == "verify":
        verify(os.environ["TARGET_VERSION"])
    elif args.phase == "activate":
        activate(args.action, os.environ)
    else:
        preflight(args.action, os.environ)


if __name__ == "__main__":
    try:
        main()
    except Refuse as exc:
        sys.exit(str(exc))
    except (KeyError, ValueError, TypeError, AttributeError, OSError, subprocess.SubprocessError):
        sys.exit("Unexpected checkout, network or API data. No automatic retry. Inspect deployment state.")
