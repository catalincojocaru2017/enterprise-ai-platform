"""Run: python3 -m unittest discover -s tests      (needs only PyYAML)"""
import copy
import json
import pathlib
import sys
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT), str(ROOT / "tools"), str(ROOT / "data/airflow/dags")]

import publish_events  # noqa: E402
from support import labels  # noqa: E402

from platformctl import contracts, plan_gate, triage  # noqa: E402

CONTRACT = contracts.load((ROOT / "data-products/support-insights.yaml").read_text("utf-8"))


def changed(edit):
    c = copy.deepcopy(CONTRACT)
    edit(c)
    return c


class Contracts(unittest.TestCase):
    def test_real_contract_is_valid(self):
        self.assertEqual(contracts.validate(CONTRACT, "support-insights"), [])

    def test_scaffold_is_valid(self):
        files = contracts.scaffold("orders-daily", "sales", "sales@example.com")
        self.assertEqual(contracts.validate(contracts.load(files["data-products/orders-daily.yaml"]), "orders-daily"), [])

    def test_personal_data_is_refused(self):
        def add(c):
            c["tables"][0]["columns"].append({"name": "customer_email", "type": "STRING", "description": "x"})
        self.assertIn("sounds like personal data", contracts.validate(changed(add))[0])

    def test_consumers_cannot_write(self):
        self.assertTrue(contracts.validate(changed(lambda c: c["access"][0].update(role="roles/bigquery.dataEditor"))))

    def test_removed_column_needs_major_version(self):
        new = changed(lambda c: (c["tables"][0]["columns"].pop(2), c.update(version="1.1.0")))
        self.assertEqual(contracts.check_version(CONTRACT, new), ["needs version 2.0.0: ticket_facts.country was removed"])
        new["version"] = "2.0.0"
        self.assertEqual(contracts.check_version(CONTRACT, new), [])

    def test_new_column_needs_minor_version(self):
        new = changed(lambda c: c["tables"][0]["columns"].append({"name": "x", "type": "INT64", "description": "x"}))
        self.assertEqual(contracts.check_version(CONTRACT, new), ["needs version 1.1.0: ticket_facts.x is new"])

    def test_new_status_value_is_breaking(self):
        new = changed(lambda c: c["tables"][0]["columns"][4]["values"].append("archived"))
        self.assertEqual(contracts.compare(CONTRACT, new)[0], ["ticket_facts.status may hold new values"])

    def test_live_table(self):
        fields = [{"name": c["name"], "type": {"INT64": "INTEGER", "FLOAT64": "FLOAT"}.get(c["type"], c["type"])}
                  for c in CONTRACT["tables"][1]["columns"]]
        self.assertEqual(contracts.compare_live(CONTRACT, "daily_volume", fields), [])
        fields[0]["type"] = "STRING"
        self.assertEqual(contracts.compare_live(CONTRACT, "daily_volume", fields), ["daily_volume.day is STRING, promised DATE"])


def change(kind, actions, after=None, address=None):
    return {"address": address or f"{kind}.x", "type": kind, "change": {"actions": actions, "after": after}}


class PlanGate(unittest.TestCase):
    def gate(self, *changes, **kw):
        return plan_gate.check({"resource_changes": list(changes)}, **kw)

    def test_replacing_a_database_is_blocked_unless_allowed(self):
        c = change("google_sql_database_instance", ["delete", "create"], {})
        self.assertEqual(len(self.gate(c)["block"]), 1)
        self.assertEqual(self.gate(c, allowed={"google_sql_database_instance.x"})["block"], [])

    def test_ordinary_changes_pass(self):
        r = self.gate(change("google_bigquery_dataset", ["update"], {"labels": {}}), change("google_project_iam_member", ["delete"]))
        self.assertEqual((r["block"], r["counts"]["update"], r["counts"]["delete"]), ([], 1, 1))

    def test_dangerous_access_is_blocked(self):
        for c in (change("google_storage_bucket_iam_member", ["create"], {"member": "allUsers", "role": "roles/storage.objectViewer"}),
                  change("google_project_iam_member", ["create"], {"member": "user:a@example.com", "role": "roles/editor"}),
                  change("google_service_account_key", ["create"], {}),
                  change("google_compute_firewall", ["create"], {"source_ranges": ["0.0.0.0/0"], "allow": [{}], "direction": "INGRESS"}),
                  change("google_compute_network_firewall_policy_rule", ["create"],
                         {"action": "allow", "direction": "INGRESS", "match": [{"src_ip_ranges": ["0.0.0.0/0"]}]})):
            self.assertEqual(len(self.gate(c)["block"]), 1, c["type"])

    def test_deny_rule_for_everyone_is_fine(self):
        self.assertEqual(self.gate(change("google_compute_network_firewall_policy_rule", ["create"],
                                          {"action": "deny", "direction": "INGRESS", "match": [{"src_ip_ranges": ["0.0.0.0/0"]}]}))["block"], [])

    def test_fingerprint_sees_only_real_changes(self):
        a = {"resource_changes": [change("google_project_iam_member", ["create"], {"role": "roles/viewer"}), change("google_storage_bucket", ["no-op"], {})]}
        b = copy.deepcopy(a)
        b["resource_changes"][1]["change"]["after"] = {"x": 1}
        self.assertEqual(plan_gate.fingerprint(a), plan_gate.fingerprint(b))
        b["resource_changes"][0]["change"]["after"]["role"] = "roles/bigquery.admin"
        self.assertNotEqual(plan_gate.fingerprint(a), plan_gate.fingerprint(b))
        self.assertEqual(plan_gate.fingerprint({"resource_changes": []}), "none")

    def test_hourly_costs_are_named(self):
        r = self.gate(change("google_composer_environment", ["create"], {}))
        self.assertEqual((r["block"], len(r["warn"])), ([], 1))
        self.assertIn("Costs money", plan_gate.markdown(r))


def call(name, **args):
    return {"content": "", "tool_calls": [{"id": "1", "type": "function", "function": {"name": name, "arguments": json.dumps(args)}}]}


class Triage(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = pathlib.Path(tmp.name)
        (root / "e").mkdir()
        (root / "p").mkdir()
        (root / "secret.txt").write_text("outside")
        (root / "e/events.txt").write_text("Warning FailedScheduling 0/3 nodes: Insufficient nvidia.com/gpu\npassword=abcdefghijklmnop1234\n")
        (root / "p/01.md").write_text("# GPU pod pending")
        self.files = triage.Files(root / "e", root / "p")

    def report(self, quote):
        return call("report", cause="no free GPU", confidence="high", next_check="kubectl get nodes", playbook="01",
                    evidence=[{"file": "evidence/events.txt", "quote": quote}])

    def test_invented_quote_is_rejected_then_true_quote_accepted(self):
        answers = [call("list_files"), call("search", pattern="Insufficient"), self.report("GPU exploded at 12:00"),
                   self.report("Insufficient nvidia.com/gpu")]
        seen = []
        r = triage.run(self.files, lambda m: (seen.append(m[-1]["content"]), answers.pop(0))[1], "pod pending")
        self.assertEqual(r["cause"], "no free GPU")
        self.assertTrue(seen[-1].startswith("Rejected"))
        self.assertIn("An engineer decides", triage.markdown(r))

    def test_cannot_leave_its_folders(self):
        for name in ("../secret.txt", "evidence/../../secret.txt", "C:/Windows/win.ini", "/etc/passwd"):
            self.assertIn("no such file", self.files.read(name))

    def test_masks_credentials(self):
        self.assertNotIn("abcdefghijklmnop1234", self.files.read("evidence/events.txt"))

    def test_gives_up_honestly(self):
        r = triage.run(self.files, lambda m: {"content": "I think it is DNS"}, "x", max_steps=3)
        self.assertIsNone(r["cause"])
        self.assertIn("No suggestion", triage.markdown(r))

    def test_http_client(self):
        got = {}

        class Fake(BaseHTTPRequestHandler):
            def do_POST(self):
                got.update(json.loads(self.rfile.read(int(self.headers["Content-Length"]))), host=self.headers["Host"])
                body = json.dumps({"choices": [{"message": call("list_files")}]}).encode()
                self.send_response(200)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def log_message(self, *a):
                pass

        srv = HTTPServer(("127.0.0.1", 0), Fake)
        threading.Thread(target=srv.handle_request, daemon=True).start()
        msg = triage.http_chat(f"http://127.0.0.1:{srv.server_port}", "chat", "k", "chat-llm.ai.lab.internal")([{"role": "user", "content": "x"}])
        srv.server_close()
        self.assertEqual(msg["tool_calls"][0]["function"]["name"], "list_files")
        self.assertEqual((got["host"], len(got["tools"])), ("chat-llm.ai.lab.internal", 4))


def answer(text):
    return {"choices": [{"message": {"content": text}}]}


class Labels(unittest.TestCase):
    T = [{"ticket_id": i, "message_redacted": "charged twice"} for i in range(10)]

    def test_only_known_topics(self):
        self.assertEqual(labels.topic_from(answer('{"topic":"billing"}')), "billing")
        for bad in ('{"topic":"refund now"}', "billing", "", "[]"):
            self.assertIsNone(labels.topic_from(answer(bad)))

    def test_one_bad_answer_is_skipped_many_stop_the_run(self):
        replies = [answer("nonsense")] + [answer('{"topic":"billing"}')] * 9
        self.assertEqual(len(labels.label(self.T, lambda b: replies.pop(), "chat")), 9)
        with self.assertRaises(RuntimeError):
            labels.label(self.T, lambda b: answer("nonsense"), "chat")

    def test_topics_match_the_contract(self):
        col = next(c for c in CONTRACT["tables"][0]["columns"] if c["name"] == "topic")
        self.assertEqual(tuple(col["values"]), labels.TOPICS)


class Events(unittest.TestCase):
    def test_same_seed_same_events_except_time(self):
        a, b = (publish_events.events(50, 0.2, seed=1) for _ in range(2))
        self.assertEqual([e["event_id"] for e in a], [e["event_id"] for e in b])


if __name__ == "__main__":
    unittest.main()
