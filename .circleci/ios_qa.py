"""Run the shared PourSTLQA scheme on a fresh, unsigned iPhone simulator."""
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import time

OUTPUT = Path("qa-evidence")
BUDGET = 20 * 60


def choose(runtimes, devices, sdk):
    def version(name):
        return tuple(int(v) for v in name.split("."))
    available = [runtime for runtime in runtimes if runtime.get("isAvailable")
                 and ".iOS-" in runtime["identifier"]
                 and (17,) <= version(runtime["version"]) <= version(sdk) + (99,)]
    for runtime in sorted(available, key=lambda r: version(r["version"]), reverse=True):
        ids = {d["deviceTypeIdentifier"] for d in devices.get(runtime["identifier"], [])
               if d.get("isAvailable") and d["name"].startswith("iPhone") and d.get("deviceTypeIdentifier")}
        for model in ("iPhone-17-Pro", "iPhone-16-Pro"):
            preferred = "com.apple.CoreSimulator.SimDeviceType." + model
            if preferred in ids:
                return preferred, runtime["identifier"]
        if ids:
            return sorted(ids)[0], runtime["identifier"]
    raise RuntimeError("No available iPhone compatible with the selected SDK.")


def run(deadline, *args, capture=True):
    remaining = deadline - time.monotonic()
    if remaining <= 0:
        raise RuntimeError("Job time budget reached.")
    proc = subprocess.Popen(args, text=True, start_new_session=True,
                            stdout=subprocess.PIPE if capture else None)
    try:
        output, _ = proc.communicate(timeout=min(remaining, 60 if capture else BUDGET))
    except subprocess.TimeoutExpired:
        os.killpg(proc.pid, signal.SIGKILL)
        proc.wait()
        raise RuntimeError("Native command timed out.") from None
    if proc.returncode:
        raise RuntimeError(f"{args[0]} stopped with exit {proc.returncode}.")
    return (output or "").strip()


def main():
    deadline = time.monotonic() + BUDGET
    def command(*args, **kw):
        return run(deadline, *args, **kw)
    revision = command("git", "rev-parse", "HEAD")
    if revision != os.environ.get("REVIEWED_SHA") or revision != os.environ.get("CIRCLE_SHA1"):
        sys.exit("Set reviewed_sha to the exact approved commit.")
    sdk = command("xcrun", "--sdk", "iphonesimulator", "--show-sdk-version")
    runtimes = json.loads(command("xcrun", "simctl", "list", "runtimes", "-j"))["runtimes"]
    devices = json.loads(command("xcrun", "simctl", "list", "devices", "available", "-j"))["devices"]
    model, runtime = choose(runtimes, devices, sdk)
    device = command("xcrun", "simctl", "create", "PourSTL QA " + revision[:8], model, runtime)
    if not re.fullmatch(r"[0-9a-fA-F-]{36}", device):
        sys.exit("Unexpected simulator ID.")
    OUTPUT.mkdir(exist_ok=True)
    print(f"Unsigned QA {revision} {model} {runtime}", flush=True)
    options = ["-project", "PourSTL.xcodeproj", "-scheme", "PourSTLQA",
               "-destination", "platform=iOS Simulator,id=" + device,
               "-destination-timeout", "120", "CODE_SIGNING_ALLOWED=NO"]
    command("xcodebuild", "test", *options, "-configuration", "Debug",
            "-parallel-testing-enabled", "NO", "-resultBundlePath", "QA.xcresult", capture=False)
    summary = json.loads(command("xcrun", "xcresulttool", "get", "test-results", "summary",
                                 "--path", "QA.xcresult"))
    if (summary.get("result") != "Passed" or summary["passedTests"] < 1
            or summary["failedTests"] or summary["skippedTests"]
            or summary["passedTests"] != summary["totalTestCount"]):
        sys.exit("No clean test pass. Check native results.")
    command("xcodebuild", "build", *options, "-configuration", "Release", capture=False)
    report = {key: summary[key] for key in ("passedTests", "totalTestCount", "failedTests", "skippedTests")}
    report.update(revision=revision, sdk=sdk, runtime=runtime, model=model,
                  xcode=command("xcodebuild", "-version"), unsignedReleaseSimulator=True)
    (OUTPUT / "native.json").write_text(json.dumps(report, indent=2) + "\n")


if __name__ == "__main__":
    main()
