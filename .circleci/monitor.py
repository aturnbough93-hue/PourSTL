"""One read-only public probe. It posts a signal only with explicit --send."""
import argparse
import json
import os
import sys
import pages


def probe(version):
    pages.require(pages.UUID.fullmatch(version), "Use the deployment UUID under validation.")
    status = "resolved"
    try:
        pages.health()
    except (pages.Refuse, OSError, ValueError):
        status = "firing"
    return {"version": version, "component_name": pages.COMPONENT, "env": pages.ENVIRONMENT,
            "signal_name": pages.SIGNAL, "status": status}


def submit(report):
    org = os.environ.get("CIRCLECI_VALIDATION_ORG_ID", "")
    secret = os.environ.get("CIRCLECI_VALIDATION_SECRET", "")
    pages.require(pages.UUID.fullmatch(org) and secret, "Missing monitor configuration.")
    code, _, _ = pages.request(
        f"https://circleci.com/api/v3/deploy/hooks/{org}/validate", secret,
        "POST", json.dumps(report).encode())
    pages.require(200 <= code < 300, f"Signal was not accepted (HTTP {code}).")
    print("Signal delivered. Verify the match in CircleCI Release Validation.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("version")
    parser.add_argument("--send", action="store_true")
    args = parser.parse_args()
    report = probe(args.version)
    print(json.dumps(report))
    if args.send:
        submit(report)
    return int(report["status"] == "firing")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except pages.Refuse as error:
        sys.exit(str(error))
    except (ValueError, OSError, TypeError):
        sys.exit("Could not run the monitor.")
