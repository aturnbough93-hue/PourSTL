"""Local structural review with PyYAML. CircleCI server compilation is a separate check."""
import re
import subprocess
from pathlib import Path

import yaml
import pages


class Unique(yaml.SafeLoader):
    def construct_mapping(self, node, deep=False):
        keys = [self.construct_object(k) for k, _ in node.value]
        if len(set(keys)) != len(keys):
            raise ValueError("Duplicate YAML key")
        return super().construct_mapping(node, deep)


def check(ok, message):
    if not ok:
        raise ValueError(message)


def check_config(path):
    source = path.read_text()
    doc = yaml.load(source, Loader=Unique)
    primary = path.stem == "pourstl"
    rollback = path.stem == "rollback"
    action = "record" if primary else path.stem
    name = {"record": "record-web", "deploy": "deploy-web", "rollback": "deploy-web-rollback"}[action]
    jobs = doc["jobs"]
    check(doc["version"] == 2.1 and "orbs" not in doc, "unexpected syntax or orb")
    check("deploys/plan" not in source and "deploys/log" not in source, "duplicate marker")
    if primary:
        check(doc["parameters"]["mode"]["default"] == "idle", "initial action must be idle")
        check(set(doc["workflows"]) == {"web-checks", "verify-ios", "record-production"}, "workflow change")
        check(jobs["ios-qa"]["resource_class"] == "m4pro.medium", "runner changed")
        check("ios_qa.py" in str(jobs["ios-qa"]) and "testflight_upload" not in source, "unsigned QA required")
        check("pipeline.deploy." not in source, "deploy data not available on normal pipelines")
    else:
        for field in ("component_name", "environment_name", "target_version", "current_version", "namespace"):
            check(jobs[name]["environment"][field.upper()] == "<< pipeline.deploy." + field + " >>", field)
        check(set(doc["workflows"]) == {action}, "dedicated pipeline scope")
    for wf, definition in doc["workflows"].items():
        check("triggers" not in definition, "unexpected trigger")
        filters = definition["when"]
        clauses = filters.get("and", [filters])
        check({"equal": ["main", "<< pipeline.git.branch >>"]} in clauses, "not restricted to main")
        if primary:
            mode = "ios-qa" if wf == "verify-ios" else wf
            check({"equal": [mode, "<< pipeline.parameters.mode >>"]} in clauses, "mode missing")
        graph = {}
        for item in definition["jobs"]:
            job, spec = (item, {}) if isinstance(item, str) else next(iter(item.items()))
            check(job not in graph, "duplicate job")
            check(job in jobs or spec.get("type") == "approval", "missing job")
            graph[job] = spec
        if wf == "verify-ios":
            check(graph["approve-free-mac"]["type"] == "approval"
                  and graph["ios-qa"]["requires"] == ["approve-free-mac"], "ungated Mac")
        if name not in graph:
            continue
        approval = "approve-" + action
        check(graph[approval]["type"] == "approval" and graph[name]["requires"] == [approval], "ungated action")
        if primary:
            check(graph[approval]["requires"] == ["web-checks"], "missing checks")
        check(graph[name]["context"] == "pourstl-pages-" + ("read" if primary else "switch"), "wrong context")
        check(graph[name]["serial-group"] == "pourstl/pages-production", "missing serialization")
        check(graph["cancel-" + name]["requires"] == [{name: ["canceled"]}], "no cancellation path")
        if not rollback:
            check(graph["validate-web"]["requires"] == [name], "validation not directly after deploy")
    workflow = doc["workflows"]["record-production" if primary else action]
    check(any(isinstance(j, dict) and name in j for j in workflow["jobs"]), "operation missing")
    steps = [s["run"] for s in jobs[name]["steps"] if isinstance(s, dict) and "run" in s]
    commands = [s["command"] for s in steps]
    check(re.findall(r"circleci run release plan (\S+)", source) == [name], "require exactly one plan")
    updates = re.findall(r"circleci run release update (\S+) --status=(\w+)", source)
    expected = ["RUNNING"] + (["SUCCESS"] if rollback else []) + ["FAILED", "CANCELED"]
    check(updates == [(name, status) for status in expected], "unmatched marker or terminal status")
    check("preflight" in commands[0] and "release plan " in commands[1]
          and "activate" in commands[2] and "--status=RUNNING" in commands[3]
          and "verify" in commands[4], "marker sequence incomplete")
    check(steps[-1]["when"] == "on_fail" and "--status=FAILED" in commands[-1], "failure path missing")
    check(("--rollback" in commands[1]) == rollback, "rollback flag misplaced")
    if rollback:
        check("validate-web" not in jobs and steps[-2]["when"] == "on_success"
              and "--status=SUCCESS" in commands[-2], "invalid rollback lifecycle")
    else:
        release = jobs["validate-web"]
        check(release["type"] == "release" and release["plan_name"] == name, "plan mismatch")
        v = release["validation"]
        check(v["enabled"] is True and v["auto_rollback_on_failure"] is False, "unsafe validation")
        check("--status=SUCCESS" not in source, "premature success")
        hook, = v["webhooks"]
        check(hook["name"] == pages.SIGNAL and hook["provider"] == "custom", "signal mismatch")
        check(hook["fail_when"] == 'criteria == "firing"' and hook["max_failures"] == 1, "criteria drift")
        check(hook["data_points"] == {k:"request."+("status" if k == "criteria" else k)
              for k in ("component_name", "env", "signal_name", "criteria", "version")}, "payload drift")
    for job in jobs.values():
        for step in job.get("steps", []):
            if isinstance(step, dict) and "run" in step:
                subprocess.run(["bash", "-n", "-c", step["run"]["command"]], check=True)
    print(f"{path.name} OK — {name}, approvals, marker lifecycle, job dependencies and shell syntax")


if __name__ == "__main__":
    for filename in ("pourstl.yml", "deploy.yml", "rollback.yml"):
        check_config(Path(__file__).parent / filename)
