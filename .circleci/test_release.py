"""Fixed, offline cases. All HTTP and deployment operations are simulated."""
from email.message import Message
from unittest import TestCase, mock
import json
import os
import sys

import ios_qa
import monitor
import pages

OLD = "12345678-1234-1234-1234-123456789abc"
NEW = "23456789-2345-2345-2345-23456789abcd"
HEAD = "1" * 40


def deployment(version=NEW):
    return {
        "id": version, "project_name": "pourstl", "environment": "production",
        "source": {"type": "github", "config": {"owner": "aturnbough93-hue", "repo_name": "PourSTL"}},
        "deployment_trigger": {"metadata": {"branch": "main", "commit_hash": HEAD}},
        "created_on": "2026-12-01T12:00:00Z" if version == OLD else "2026-12-03T12:00:00Z",
        "latest_stage": {"name": "deploy", "status": "success"},
        "url": "https://abcd1234.pourstl.pages.dev",
    }


def settings(**changes):
    return dict({"CIRCLECI": "true", "CIRCLE_BRANCH": "main", "CIRCLE_SHA1": HEAD,
                 "CIRCLE_PROJECT_USERNAME": "aturnbough93-hue", "CIRCLE_PROJECT_REPONAME": "PourSTL",
                 "CONFIG_SHA": HEAD, "COMPONENT_NAME": "pourstl-web", "ENVIRONMENT_NAME": "production",
                 "NAMESPACE": "default", "TARGET_VERSION": NEW, "CURRENT_VERSION": OLD,
                 "POURSTL_VALIDATION_READY": pages.SIGNAL, "POURSTL_PAGES_SWITCH": "approved"}, **changes)


def project(version):
    current = deployment(version)
    return {"name": "pourstl", "production_branch": "main", "domains": ["pourstl.com"],
            "source": current["source"], "canonical_deployment": current}


class Deployment(TestCase):
    def setUp(self):
        patcher = mock.patch.object(pages, "api")
        self.api = patcher.start()
        self.addCleanup(patcher.stop)

    def test_valid_ci(self):
        pages.guard_ci("deploy", settings(), HEAD)

    def test_reject_malformed_values_and_wrong_repository(self):
        for key, value in {
            "CIRCLE_BRANCH": "fork", "CIRCLE_TAG": "v1", "CIRCLE_PROJECT_USERNAME": "unknown",
            "CIRCLE_PROJECT_REPONAME": "other", "CIRCLE_SHA1": "a"*40, "CONFIG_SHA": "b"*40,
            "TARGET_VERSION": "../other", "CURRENT_VERSION": "<nil>", "COMPONENT_NAME": "ios",
            "ENVIRONMENT_NAME": "test", "NAMESPACE": "other", "POURSTL_PAGES_SWITCH": "",
            "POURSTL_VALIDATION_READY": "", "CIRCLECI": "",
        }.items():
            with self.subTest(key=key), self.assertRaises(pages.Refuse):
                pages.guard_ci("deploy", settings(**{key: value}), HEAD)
        self.api.assert_not_called()

    def test_current_and_target_must_differ(self):
        with self.assertRaises(pages.Refuse):
            pages.guard_ci("deploy", settings(CURRENT_VERSION=NEW), HEAD)

    def test_monitor_outage_cannot_block_rollback(self):
        pages.guard_ci("rollback", settings(POURSTL_VALIDATION_READY=""), HEAD)

    def test_record_is_read_only(self):
        self.api.side_effect = [deployment(), project(NEW)]
        pages.activate("record", settings())
        self.assertEqual(self.api.call_args_list, [mock.call("/deployments/" + NEW), mock.call()])

    def test_record_rejects_different_revision(self):
        self.api.side_effect = [deployment(), project(NEW)]
        with self.assertRaises(pages.Refuse):
            pages.activate("record", settings(CIRCLE_SHA1="a"*40))

    def test_deploy_newer_version_once(self):
        self.api.side_effect = [deployment(), project(OLD), deployment()]
        pages.activate("deploy", settings())
        self.assertEqual(self.api.call_args_list, [mock.call("/deployments/" + NEW), mock.call(),
                                                  mock.call("/deployments/" + NEW + "/rollback", "POST")])

    def test_rollback_exact_uuid(self):
        self.api.side_effect = [deployment(OLD), project(NEW), deployment(OLD)]
        pages.activate("rollback", settings(CURRENT_VERSION=NEW, TARGET_VERSION=OLD))
        self.api.assert_called_with("/deployments/" + OLD + "/rollback", "POST")
        self.assertEqual(self.api.call_count, 3)

    def test_bad_switch_response_never_retries_post(self):
        self.api.side_effect = [deployment(), project(OLD), deployment(OLD)]
        with self.assertRaises(pages.Refuse):
            pages.activate("deploy", settings())
        self.assertEqual(self.api.call_count, 3)

    def test_stale_current_blocks_switch(self):
        self.api.side_effect = [deployment(), project(NEW)]
        with self.assertRaises(pages.Refuse):
            pages.activate("deploy", settings())
        self.assertEqual(self.api.call_count, 2)

    def test_recheck_between_plan_and_activation(self):
        self.api.side_effect = [deployment(), project(OLD), deployment(), project(NEW)]
        pages.preflight("deploy", settings())
        with self.assertRaises(pages.Refuse):
            pages.activate("deploy", settings())
        self.assertEqual(self.api.call_count, 4)

    def test_wrong_direction(self):
        self.api.side_effect = [deployment(), project(OLD)]
        with self.assertRaises(pages.Refuse):
            pages.activate("rollback", settings())

    def test_bad_origin(self):
        details = project(OLD)
        details["domains"] = ["example.org"]
        self.api.side_effect = [deployment(), details]
        with self.assertRaises(pages.Refuse):
            pages.activate("deploy", settings())

    def test_reject_preview_failed_fork_or_mismatched_uuid(self):
        for key, value in [("environment", "preview"), ("project_name", "other"), ("id", OLD),
                           ("latest_stage", {"name": "deploy", "status": "failed"}),
                           ("source", {"type": "github", "config": {"owner": "other", "repo_name": "PourSTL"}}),
                           ("deployment_trigger", {"metadata": {"branch": "dev", "commit_hash": HEAD}})]:
            with self.subTest(key=key), self.assertRaises(pages.Refuse):
                pages.check_deployment(dict(deployment(), **{key: value}), NEW)

    def test_host_for_immutable_worker_is_restricted(self):
        self.api.return_value = dict(deployment(), url="https://example.org")
        with mock.patch.object(pages, "request") as http, self.assertRaises(pages.Refuse):
            pages.verify(NEW)
        http.assert_not_called()

    def test_public_version_must_match_selected(self):
        self.api.side_effect = [deployment()] + [project(NEW)] * 6
        with mock.patch.object(pages, "request", return_value=(200, {}, b"new")), \
             mock.patch.object(pages, "health", return_value=b"stale"), \
             mock.patch.object(pages.time, "sleep"), self.assertRaises(pages.Refuse):
            pages.verify(NEW)

    def test_public_version_matches_selected(self):
        self.api.side_effect = [deployment(), project(NEW), project(NEW)]
        with mock.patch.object(pages, "request", return_value=(200, {}, b"new")), \
             mock.patch.object(pages, "health", return_value=b"new"):
            pages.verify(NEW)


def fake_http(url, *_):
    route = url[len(pages.ORIGIN):]
    headers = Message()
    for name, value in [("Content-Type", "text/html"), ("X-Content-Type-Options", "nosniff"),
                        ("X-Frame-Options", "DENY"), ("Permissions-Policy", "camera=()"),
                        ("Content-Security-Policy", "frame-ancestors 'none'")]:
        headers[name] = value
    if route in ("/", "/try", "/privacy", "/support"):
        return 200, headers, f'<link rel="canonical" href="{url}">PourSTL'.encode()
    if route == "/web-app-worker.js":
        return 200, headers, b"pourstl-web- cachePrefix + '0123456789abcdef'"
    return (405 if route == "/api/analytics" else 404), headers, b""


class Monitoring(TestCase):
    def test_healthy_routes(self):
        with mock.patch.object(pages, "request", side_effect=fake_http) as http:
            self.assertEqual(monitor.probe(NEW)["status"], "resolved")
            self.assertEqual(http.call_count, 7)

    def test_header_failure(self):
        with mock.patch.object(pages, "request", return_value=(200, {"Content-Type":"text/html"},
                              b'<link rel="canonical" href="https://pourstl.com/">PourSTL')):
            self.assertEqual(monitor.probe(NEW)["status"], "firing")

    def test_a_link_back_home_is_not_a_canonical_tag(self):
        code, headers, _ = fake_http("https://pourstl.com/")
        with mock.patch.object(pages, "request", return_value=(code, headers,
                              b'<a href="https://pourstl.com/">PourSTL</a>')):
            with self.assertRaisesRegex(pages.Refuse, "Unexpected content"):
                pages.health()

    def test_webhook_failure_mapping(self):
        with mock.patch.object(pages, "health", side_effect=pages.Refuse("offline")):
            self.assertEqual(monitor.probe(NEW), {"component_name":"pourstl-web", "env":"production",
                "status":"firing", "signal_name":"pourstl_web_health", "version":NEW})

    def test_monitor_does_not_send_by_default(self):
        with mock.patch.object(sys, "argv", ["monitor.py", NEW]), mock.patch.object(pages, "health"), \
             mock.patch.object(monitor, "submit") as send:
            self.assertEqual(monitor.main(), 0)
            send.assert_not_called()

    def test_qualified_org_signal(self):
        with mock.patch.dict(os.environ, {"CIRCLECI_VALIDATION_ORG_ID":OLD, "CIRCLECI_VALIDATION_SECRET":"unit-test"}), \
             mock.patch.object(pages, "request", return_value=(202, {}, b"")) as http:
            monitor.submit({"status":"firing"})
            url, _, method, body = http.call_args.args
            self.assertEqual((url, method), ("https://circleci.com/api/v3/deploy/hooks/"+OLD+"/validate", "POST"))
            self.assertEqual(json.loads(body), {"status":"firing"})

    def test_no_redirects(self):
        self.assertIsNone(pages.NoRedirect().redirect_request(None, None, 302, "", {}, "https://example.org"))

    def test_fails_if_not_configured(self):
        with mock.patch.dict(os.environ, {}, clear=True), mock.patch.object(pages, "request") as http:
            with self.assertRaises(pages.Refuse):
                monitor.submit({"status":"firing"})
            with self.assertRaises(pages.Refuse):
                pages.api()
            http.assert_not_called()


class SimulatorSelection(TestCase):
    def test_compatible_only(self):
        def runtime(v):
            return {"version": v, "identifier":"com.apple.CoreSimulator.SimRuntime.iOS-"+v.replace(".", "-"),
                    "isAvailable":True}
        choices = [runtime(v) for v in ["16.0", "18.6", "26.5", "27.1"]]
        model = "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro"
        devices = {r["identifier"]:[{"isAvailable":True, "name":"iPhone 17 Pro",
                                     "deviceTypeIdentifier":model}] for r in choices}
        self.assertEqual(ios_qa.choose(choices, devices, "26.5"), (model, choices[2]["identifier"]))

    def test_no_device(self):
        with self.assertRaises(RuntimeError):
            ios_qa.choose([], {}, "26.5")
