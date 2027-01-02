"""Preflight checks for run_macos_ci.py. Runs anywhere; no Mac is needed."""

import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest import mock

import run_macos_ci as ci

# What each supported Mac image reports for its newest simulators.
DEVICES = json.dumps({"devices": {
    "com.apple.CoreSimulator.SimRuntime.iOS-18-5": [{"isAvailable": True, "name": "iPhone 16 Pro Max"}],
    "com.apple.CoreSimulator.SimRuntime.iOS-26-2": [{"isAvailable": True, "name": "iPhone 17 Pro Max"}],
    "com.apple.CoreSimulator.SimRuntime.iOS-26-5": [{"isAvailable": True, "name": "iPhone 17 Pro Max"}],
}})


class MacPreflightTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.repo = self.root / "repo"
        for relative in ci.SOURCE_FILES:
            path = self.repo / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("fixture\n")
        git = ["git", "-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false"]
        for command in (["init", "-q"], ["add", "."], ["commit", "-qm", "fixture"]):
            subprocess.run(git + command, cwd=self.repo, check=True)
        self.tools = self.root / "bin"
        self.tools.mkdir()
        self.xcode("16.4")
        self.xcrun()
        environment = {"PATH": f"{self.tools}{os.pathsep}{os.environ['PATH']}", "CM_TRIGGER_SOURCE": ""}
        for patch in (
            mock.patch.dict(os.environ, environment),
            mock.patch.object(ci.platform, "system", return_value="Darwin"),
        ):
            patch.start()
            self.addCleanup(patch.stop)

    def tool(self, name, body):
        path = self.tools / name
        path.write_text(f"#!/bin/sh\n{body}\n")
        path.chmod(0o755)

    def xcode(self, version):
        self.tool("xcodebuild", f"echo 'Xcode {version}'; echo 'Build version TEST'")

    def xcrun(self, before_simctl=":", sdk="18.5"):
        self.tool("xcrun", f"""case "$1" in
  simctl) {before_simctl}; echo '{DEVICES}' ;;
  *) echo {sdk} ;;
esac""")

    def run_wrapper(self, mode="unit"):
        with mock.patch.object(ci, "run_script", return_value=1) as script, mock.patch("builtins.print"):
            code = ci.run(mode, self.repo)
        status, = (self.repo / ".ci-artifacts/mac-testing").glob("*/run-status.json")
        return code, json.loads(status.read_text()), script

    def test_the_app_store_xcode_is_supported(self):
        # Apple rejects uploads built with anything older than Xcode 26.
        self.assertTrue(any(int(version.split(".")[0]) >= 26 for version in ci.TOOLCHAINS))
        self.xcode("26.2")
        self.xcrun(sdk="26.2")
        for mode in ci.MODES:
            with self.subTest(mode):
                _, status, script = self.run_wrapper(mode)
                script.assert_called_once()
                self.assertEqual(status["xcode"], "Xcode 26.2\nBuild version TEST")
                self.assertEqual(status["documentedQADevice"], "iPhone 17 Pro Max")
            for path in (self.repo / ".ci-artifacts/mac-testing").glob("*/run-status.json"):
                path.unlink()

    def test_an_unexpected_xcode_or_sdk_never_starts_the_tests(self):
        for version, sdk, message in (
            ("26.3", "26.2", "Expected Xcode 16.4 or 26.2, found 26.3"),
            ("26.2", "18.5", "Expected iOS Simulator SDK 26.2"),
        ):
            with self.subTest(version=version, sdk=sdk):
                self.xcode(version)
                self.xcrun(sdk=sdk)
                code, status, script = self.run_wrapper()
                self.assertEqual(code, 2)
                script.assert_not_called()
                self.assertIn(message, status["error"])
            for path in (self.repo / ".ci-artifacts/mac-testing").glob("*/run-status.json"):
                path.unlink()

    def test_simulators_that_break_the_purchase_tests_are_refused(self):
        # SKTestSession fails on iOS 26.3 to 26.5 simulators under xcodebuild.
        for sdk, _ in ci.TOOLCHAINS.values():
            self.assertNotIn(sdk, ("26.3", "26.4", "26.5"))
        self.xcode("26.6")
        self.xcrun(sdk="26.5")
        code, status, script = self.run_wrapper()
        self.assertEqual(code, 2)
        script.assert_not_called()
        self.assertIn("found 26.6", status["error"])

    def test_only_pushes_to_the_release_branch_start_by_themselves(self):
        for source, branch, allowed in (
            ("", "main", True),  # Not Codemagic
            ("api", "main", True),  # Started by a person or through the API
            ("webhook", ci.PUSH_BRANCH, True),
            ("webhook", "cursor/pourstl-1.0-launch-candidate-4625", True),
            ("webhook", "claude/confident-albattani-apdkyt", True),
            ("webhook", "cursor/pourstl-1.0-verified-launch-a5f2", True),
            ("webhook", "cursor/pourstl-appstore-screenshots", True),
            ("webhook", "main", False),
            ("schedule", ci.PUSH_BRANCH, False),
            ("schedule", "cursor/pourstl-1.0-launch-candidate-4625", False),
            ("schedule", "claude/confident-albattani-apdkyt", False),
            ("schedule", "cursor/pourstl-1.0-verified-launch-a5f2", False),
            ("schedule", "cursor/pourstl-appstore-screenshots", False),
        ):
            trigger = {"CM_TRIGGER_SOURCE": source, "CM_BRANCH": branch}
            with self.subTest(**trigger), mock.patch.dict(os.environ, trigger):
                _, status, script = self.run_wrapper()
                self.assertEqual(script.called, allowed)
                self.assertEqual("automatic trigger rejected" in status.get("error", ""), not allowed)
            for path in (self.repo / ".ci-artifacts/mac-testing").glob("*/run-status.json"):
                path.unlink()

    def test_a_slow_first_simulator_query_still_reaches_the_tests(self):
        self.assertGreaterEqual(ci.XCODE_QUERY_SECONDS, 90)
        self.xcrun("sleep 1")
        _, status, script = self.run_wrapper()
        script.assert_called_once()
        self.assertEqual(status["nativeExecution"], "finished")
        simctl, = (seconds for query, seconds in status["preflightSeconds"].items() if "simctl" in query)
        self.assertGreaterEqual(simctl, 1)

    def test_preflight_time_comes_out_of_the_test_budget(self):
        for mode in ci.MODES:
            with self.subTest(mode), mock.patch.object(ci.time, "monotonic", side_effect=range(0, 10_000, 10)):
                _, status, script = self.run_wrapper(mode)
                self.assertEqual(script.call_args.args[-1], status["scriptTimeoutSeconds"])
                self.assertLess(status["scriptTimeoutSeconds"], ci.MODES[mode][1] - 60)
            for path in (self.repo / ".ci-artifacts/mac-testing").glob("*/run-status.json"):
                path.unlink()

    def test_a_timeout_names_the_query_and_never_starts_the_tests(self):
        self.xcrun("exec sleep 20")
        with mock.patch.object(ci, "XCODE_QUERY_SECONDS", 1):
            code, status, script = self.run_wrapper()
        self.assertEqual(code, 2)
        script.assert_not_called()
        self.assertEqual(status["nativeExecution"], "not-started")
        self.assertIn("timed out after 1 seconds: xcrun simctl list", status["error"])
        self.assertTrue(any("--show-sdk-version" in query for query in status["preflightSeconds"]))

    def test_a_failed_query_keeps_its_error_text(self):
        self.xcrun("echo 'CoreSimulator is unavailable' >&2; exit 72")
        code, status, script = self.run_wrapper()
        self.assertEqual(code, 2)
        script.assert_not_called()
        self.assertIn("exited 72: xcrun simctl list", status["error"])
        self.assertIn("CoreSimulator is unavailable", status["error"])


if __name__ == "__main__":
    unittest.main()
