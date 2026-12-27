"""Preflight checks for run_macos_ci.py. Runs anywhere; no Mac is needed."""

import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest import mock

import run_macos_ci as ci

DEVICES = json.dumps({"devices": {
    "com.apple.CoreSimulator.SimRuntime.iOS-18-5": [{"isAvailable": True, "name": ci.QA_DEVICE}],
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
        self.tool("xcodebuild", f"echo 'Xcode {ci.XCODE_VERSION}'")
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

    def xcrun(self, before_simctl=":"):
        self.tool("xcrun", f"""case "$1" in
  simctl) {before_simctl}; echo '{DEVICES}' ;;
  *) echo {ci.SIMULATOR_SDK} ;;
esac""")

    def run_wrapper(self, mode="unit"):
        with mock.patch.object(ci, "run_script", return_value=1) as script, mock.patch("builtins.print"):
            code = ci.run(mode, self.repo)
        status, = (self.repo / ".ci-artifacts/mac-testing").glob("*/run-status.json")
        return code, json.loads(status.read_text()), script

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
