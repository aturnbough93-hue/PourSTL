#!/usr/bin/env python3
"""Print failing XCTest names from a simulator QA or unit-test console log.

Codemagic keeps the full log behind a login. This summary is short enough to
read from the failed step output when that output is available.
"""

import argparse
import re
import sys
from pathlib import Path

CASE = re.compile(
    r"Test Case '-\[(?P<cls>[^\]]+?) (?P<name>test[A-Za-z0-9_]+)\]' (?P<result>passed|failed|skipped)"
)
ASSERTION = re.compile(r"error:|XCTAssert|failed:")


def summarize(log_text: str) -> str:
    failed = []
    seen = set()
    for match in CASE.finditer(log_text):
        if match.group("result") != "failed":
            continue
        label = f"{match.group('cls')}.{match.group('name')}"
        if label not in seen:
            seen.add(label)
            failed.append(label)
    lines = ["PourSTL test failure summary"]
    if failed:
        lines.append("Failed tests:")
        lines.extend(f"- {name}" for name in failed)
    else:
        lines.append("No failed XCTest case names were found in the log.")
    details = []
    for line in log_text.splitlines():
        stripped = line.strip()
        if ASSERTION.search(stripped) and stripped not in details:
            details.append(stripped)
        if len(details) == 20:
            break
    if details:
        lines.append("Assertions:")
        lines.extend(f"- {line}" for line in details)
    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("logs", nargs="*", help="Console log paths. Reads stdin when omitted.")
    args = parser.parse_args()
    if args.logs:
        text = "\n".join(Path(path).read_text(errors="replace") for path in args.logs)
    else:
        text = sys.stdin.read()
    sys.stdout.write(summarize(text))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
