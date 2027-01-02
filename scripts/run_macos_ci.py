#!/usr/bin/env python3
"""Run the repository's existing unsigned simulator checks on a Mac.

Only Python's standard library is required. There are no network, publishing,
credential-management or repository-mutation commands in this wrapper.
"""

import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import zipfile


# Supported Xcode version: (simulator SDK, QA device). 26.2 stands in for the App
# Store build, because Apple has required Xcode 26 or later since April 28, 2026.
# Xcode 26.4 to 26.6 are left out: on iOS 26.3 to 26.5 simulators Apple's
# SKTestSession fails under xcodebuild (SKInternalErrorDomain Code=3), so the ten
# purchase tests cannot pass. https://developer.apple.com/forums/thread/826971
TOOLCHAINS = {
    "16.4": ("18.5", "iPhone 16 Pro Max"),
    "26.2": ("26.2", "iPhone 17 Pro Max"),
}
# Codemagic may start these tests by itself only for pushes to these branches.
PUSH_BRANCH = "claude/bold-cori-w5gfc6"
PUSH_BRANCHES = (
    PUSH_BRANCH,
    "cursor/pourstl-1.0-launch-candidate-4625",
    "claude/confident-albattani-apdkyt",
    "cursor/pourstl-1.0-verified-launch-a5f2",
    "cursor/pourstl-appstore-screenshots",
)
# The first Xcode or simulator query on a new cloud Mac can take minutes while
# macOS starts its services. Both Codemagic runs on December 27, 2026 stopped at
# the old 30-second limit before any test ran.
GIT_QUERY_SECONDS = 30
XCODE_QUERY_SECONDS = 180
MODES = {
    "unit": ("scripts/test_ios.sh", 40 * 60, "PourSTLTests.xcresult"),
    "qa": ("scripts/qa_simulator_pass.sh", 45 * 60, "PourSTLQA.xcresult"),
}
SOURCE_FILES = (
    "scripts/test_ios.sh",
    "scripts/qa_simulator_pass.sh",
    "scripts/qa_results.py",
    "PourSTL.xcodeproj/project.pbxproj",
    "PourSTL.xcodeproj/xcshareddata/xcschemes/PourSTL.xcscheme",
    "PourSTL.xcodeproj/xcshareddata/xcschemes/PourSTLQA.xcscheme",
    "PourSTL.storekit",
)
SAFE_ENV_NAMES = (
    "PATH", "HOME", "USER", "LOGNAME", "TMPDIR", "DEVELOPER_DIR",
    "LANG", "LC_ALL", "LC_CTYPE",
)
EXPECTED_SHOTS = (
    "01-home.png", "02-what-can-i-make.png", "03-recipe-detail.png",
    "04-my-bar.png", "05-barcode-confirm.png", "06-shopping-list.png",
    "07-timer.png", "08-settings.png",
)


class PreflightError(RuntimeError):
    pass


class InterruptedRun(Exception):
    def __init__(self, signum):
        self.signum = signum


def utc_now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def child_environment():
    # Forward only OS/Xcode settings. Do not forward CI tokens, signing keys,
    # SSH agents, service credentials, GitHub outputs or the full environment.
    env = {name: os.environ[name] for name in SAFE_ENV_NAMES if name in os.environ}
    env.setdefault("PATH", "/usr/bin:/bin:/usr/sbin:/sbin")
    return env


def capture(argv, repo, env, timings):
    query = " ".join(argv)
    limit = GIT_QUERY_SECONDS if argv[0] == "git" else XCODE_QUERY_SECONDS
    started = time.monotonic()
    try:
        return subprocess.check_output(
            argv, cwd=repo, env=env, text=True,
            stderr=subprocess.PIPE, timeout=limit,
        ).strip()
    except subprocess.TimeoutExpired as exc:
        raise PreflightError(f"Preflight query timed out after {limit} seconds: {query}") from exc
    except subprocess.CalledProcessError as exc:
        detail = (exc.stderr or "").strip()[-500:]
        raise PreflightError(f"Preflight query exited {exc.returncode}: {query}\n{detail}".rstrip()) from exc
    except OSError as exc:
        raise PreflightError(f"Preflight query could not start: {query} ({type(exc).__name__})") from exc
    finally:
        timings[query] = round(time.monotonic() - started, 1)


def preflight(repo, env, timings):
    if platform.system() != "Darwin":
        raise PreflightError("macOS with Xcode is required; no native tests were run.")
    source, branch = os.environ.get("CM_TRIGGER_SOURCE"), os.environ.get("CM_BRANCH")
    if source == "schedule" or (source == "webhook" and branch not in PUSH_BRANCHES):
        allowed = " or ".join(PUSH_BRANCHES)
        raise PreflightError(f"Only manual runs and pushes to {allowed} are accepted; automatic trigger rejected.")
    for relative in SOURCE_FILES:
        if not (repo / relative).is_file():
            raise PreflightError(f"Missing repository file: {relative}. Overlay this package onto a PourSTL clone.")

    commit = capture(["git", "rev-parse", "HEAD"], repo, env, timings)
    tree = capture(["git", "rev-parse", "HEAD^{tree}"], repo, env, timings)
    dirty = capture(["git", "status", "--porcelain", "--untracked-files=no"], repo, env, timings)
    if dirty:
        raise PreflightError("Tracked files have uncommitted changes; use a clean, reviewed source revision.")
    xcode = capture(["xcodebuild", "-version"], repo, env, timings)
    installed = xcode.partition("\n")[0].removeprefix("Xcode ")
    if installed not in TOOLCHAINS:
        raise PreflightError(f"Expected Xcode {' or '.join(TOOLCHAINS)}, found {installed}; select a documented image before retrying.")
    expected_sdk, qa_device = TOOLCHAINS[installed]
    sdk = capture(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"], repo, env, timings)
    if sdk != expected_sdk:
        raise PreflightError(f"Expected iOS Simulator SDK {expected_sdk}; no runtime download or fallback was attempted.")
    devices = json.loads(capture(
        ["xcrun", "simctl", "list", "devices", "available", "--json"], repo, env, timings,
    ))["devices"]
    runtime = "com.apple.CoreSimulator.SimRuntime.iOS-" + expected_sdk.replace(".", "-")
    if not any(d.get("isAvailable") and d.get("name") == qa_device for d in devices.get(runtime, [])):
        raise PreflightError(f"The documented {qa_device} / iOS {expected_sdk} simulator is unavailable.")
    return {
        "sourceCommit": commit,
        "sourceTree": tree,
        "trackedWorkingTreeDirty": False,
        "xcode": xcode,
        "simulatorSDK": sdk,
        "documentedQADevice": qa_device,
        "sourceFileSHA256": {
            relative: hashlib.sha256((repo / relative).read_bytes()).hexdigest()
            for relative in SOURCE_FILES
        },
    }


def stop_process_group(process):
    # A timeout stops xcodebuild and its descendants before evidence is copied.
    try:
        os.killpg(process.pid, signal.SIGTERM)
    except ProcessLookupError:
        return
    try:
        process.wait(timeout=10)
    except subprocess.TimeoutExpired:
        pass
    # Bash can exit before a descendant that ignores SIGTERM. Kill any remaining
    # members of this dedicated process group even when its leader has exited.
    try:
        os.killpg(process.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    process.wait(timeout=5)


def run_script(script, repo, env, log_path, timeout):
    with log_path.open("w") as log:
        process = subprocess.Popen(
            ["/bin/bash", script], cwd=repo, env=env,
            stdout=log, stderr=subprocess.STDOUT, start_new_session=True,
        )
        try:
            code = process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            stop_process_group(process)
            log.write("\nWrapper deadline reached; native result is not a pass.\n")
            return 124
        except (InterruptedRun, KeyboardInterrupt) as exc:
            stop_process_group(process)
            return 128 + (exc.signum if isinstance(exc, InterruptedRun) else signal.SIGINT)
    return code if code >= 0 else 128 - code


def result_root(mode, work):
    if mode == "unit":
        return work
    candidates = sorted(path for path in work.glob("pourstl-qa.*") if path.is_dir() and not path.is_symlink())
    if len(candidates) > 1:
        raise RuntimeError("Ambiguous QA result directories; refusing to combine different runs.")
    return candidates[0] if candidates else work


def copy_file(source, destination):
    if source.is_symlink():
        raise RuntimeError(f"Refusing a symlinked artifact: {source.name}")
    if source.is_file():
        shutil.copyfile(source, destination)


def archive_result(source, destination):
    if source.is_symlink():
        raise RuntimeError("Refusing a symlinked XCTest result bundle.")
    if not source.is_dir():
        return
    with zipfile.ZipFile(destination, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        for path in sorted(source.rglob("*")):
            if path.is_symlink():
                raise RuntimeError("Refusing a result bundle containing symlinks.")
            if path.is_file():
                archive.write(path, Path(source.name) / path.relative_to(source))


def collect_artifacts(mode, work, output):
    source = result_root(mode, work)
    for name in (
        "pourstl-xcodebuild.log", "pourstl-release-build.log",
        "pourstl-test-summary.json", "qa-results.md", "simulators.txt",
    ):
        copy_file(source / name, output / name)
    bundle_name = MODES[mode][2]
    archive_result(source / bundle_name, output / (bundle_name + ".zip"))
    if mode == "unit":
        if (source / "simulator-app").is_symlink():
            raise RuntimeError("Refusing a symlinked simulator artifact directory.")
        for name in ("PourSTL-Simulator.zip", "build-manifest.json"):
            copy_file(source / "simulator-app" / name, output / name)
        copy_file(source / "simulator-app" / "README.md", output / "simulator-README.md")
    elif (source / "screenshots").is_dir():
        shots = source / "screenshots"
        if shots.is_symlink():
            raise RuntimeError("Refusing a symlinked screenshot directory.")
        target = output / "screenshots"
        target.mkdir()
        for path in sorted(shots.glob("*.png")):
            copy_file(path, target / path.name)
        copy_file(shots / "observations.txt", target / "observations.txt")


def validate_evidence(mode, output):
    summary = json.loads((output / "pourstl-test-summary.json").read_text())
    counts = {key: summary[key] for key in ("totalTestCount", "passedTests", "failedTests", "skippedTests")}
    if not all(type(value) is int and value >= 0 for value in counts.values()):
        raise RuntimeError("XCTest summary has invalid test counts.")
    if counts["totalTestCount"] == 0 or counts["passedTests"] == 0 or counts["failedTests"] != 0 or summary.get("result") == "Failed":
        raise RuntimeError("XCTest must execute tests, pass at least one, and report zero failures.")
    required = [MODES[mode][2] + ".zip"]
    if mode == "unit":
        required += ["PourSTL-Simulator.zip", "build-manifest.json"]
    else:
        required += ["qa-results.md", *("screenshots/" + name for name in EXPECTED_SHOTS)]
    for relative in required:
        path = output / relative
        if not path.is_file() or path.stat().st_size == 0:
            raise RuntimeError(f"Required evidence missing or empty: {relative}")
    return counts


def run(mode, repo):
    artifact_base = repo / ".ci-artifacts" / "mac-testing"
    artifact_base.mkdir(parents=True, exist_ok=True)
    output = Path(tempfile.mkdtemp(prefix=mode + "-", dir=artifact_base))
    record = {
        "schemaVersion": 1,
        "startedAtUTC": utc_now(),
        "mode": mode,
        "nativeExecution": "not-started",
        "testEvidence": "not-validated",
        "wrapperSHA256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
        "physicalDeviceTested": False,
        "signedDistributionTested": False,
    }
    code = 2
    work = None
    started = time.monotonic()
    try:
        env = child_environment()
        # Filled in as each query ends, so a failed preflight still reports them.
        record["preflightSeconds"] = {}
        record.update(preflight(repo, env, record["preflightSeconds"]))
        work = Path(tempfile.mkdtemp(prefix="pourstl-" + mode + "-"))
        env["RUNNER_TEMP"] = str(work)
        script, budget, _ = MODES[mode]
        # Preflight spends the same budget, so the provider's job limit still
        # leaves time to save evidence.
        timeout = budget - round(time.monotonic() - started)
        record.update(nativeExecution="started", script=script, scriptTimeoutSeconds=timeout)
        print(f"Running {script}. Complete output will be retained in {output / 'console.log'}.", flush=True)
        code = run_script(script, repo, env, output / "console.log", timeout)
        execution = "timed-out" if code == 124 else "interrupted" if code in {130, 143} else "finished"
        record.update(scriptExitCode=code, nativeExecution=execution)
        collect_artifacts(mode, work, output)
        if code == 0:
            record["testCounts"] = validate_evidence(mode, output)
            record["testEvidence"] = "validated"
    except (InterruptedRun, KeyboardInterrupt) as exc:
        code = 128 + (exc.signum if isinstance(exc, InterruptedRun) else signal.SIGINT)
        record["error"] = "Run interrupted; incomplete evidence is not a pass."
    except (PreflightError, OSError, ValueError, KeyError, TypeError, RuntimeError, subprocess.SubprocessError) as exc:
        record["error"] = str(exc)
        print(str(exc), file=sys.stderr)
        if code == 0:
            code = 2
    finally:
        record.update(finishedAtUTC=utc_now(), exitCode=code)
        (output / "run-status.json").write_text(json.dumps(record, indent=2) + "\n")
        print(f"Evidence: {output}\nExit status: {code}", flush=True)
    return code


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=MODES)
    args = parser.parse_args()

    def interrupted(signum, _frame):
        raise InterruptedRun(signum)

    signal.signal(signal.SIGTERM, interrupted)
    return run(args.mode, Path(__file__).resolve().parents[1])


if __name__ == "__main__":
    sys.exit(main())
