"""platformctl: small tools for the platform team and its users.

  platformctl contract check                          check every file in data-products/
  platformctl contract version --base origin/main     does the version number match the change?
  platformctl contract live support-insights ticket_facts schema.json
  platformctl contract new orders-daily --domain sales --owner sales-data@example.com
  platformctl contract aspect support-insights        JSON for Knowledge Catalog
  platformctl plan check plan.json                    stop dangerous Terraform changes
  platformctl triage evidence/bundle-... "first token is slow"
"""
import argparse
import json
import os
import pathlib
import subprocess
import sys

from . import contracts, plan_gate, triage

PRODUCTS = pathlib.Path("data-products")


def _load(product):
    return contracts.load((PRODUCTS / f"{product}.yaml").read_text("utf-8"))


def _print(problems):
    for p in problems:
        print("FAIL ", p)
    return 1 if problems else 0


def contract_check(a):
    problems, files = [], sorted(PRODUCTS.glob("*.yaml"))
    for f in files:
        try:
            found = contracts.validate(contracts.load(f.read_text("utf-8")), f.stem)
        except Exception as e:      # noqa: BLE001 - a broken file is a finding, not a crash
            found = [f"cannot be read: {str(e).splitlines()[0]}"]
        problems += [f"{f.stem}: {p}" for p in found]
        if not found:
            print("ok   ", f.stem)
    return _print(problems or ([] if files else ["no contracts found; run this from the project folder"]))


def contract_version(a):
    problems = []
    for f in sorted(PRODUCTS.glob("*.yaml")):
        old = subprocess.run(["git", "show", f"{a.base}:{f.as_posix()}"], capture_output=True, text=True, encoding="utf-8")
        if old.returncode:
            print("new  ", f.stem)
            continue
        problems += [f"{f.stem} {p}" for p in contracts.check_version(contracts.load(old.stdout), contracts.load(f.read_text("utf-8")))]
    gone = subprocess.run(["git", "diff", "--name-only", "--diff-filter=D", a.base, "--", str(PRODUCTS)], capture_output=True, text=True, check=True)
    problems += [f"{x} was deleted: agree an end date with its consumers first" for x in gone.stdout.split()]
    return _print(problems)


def contract_live(a):
    problems = contracts.compare_live(_load(a.product), a.table, json.loads(pathlib.Path(a.schema).read_text("utf-8")))
    print("ok    table and contract agree" if not problems else "", end="\n" if not problems else "")
    return _print(problems)


def contract_new(a):
    for path, text in contracts.scaffold(a.id, a.domain, a.owner).items():
        p = pathlib.Path(path)
        if p.exists():
            return _print([f"{path} exists already"])
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text, "utf-8", newline="\n")
        print("wrote", path)
    return 0


def contract_aspect(a):
    print(json.dumps(contracts.catalog_aspect(_load(a.product)), indent=2))
    return 0


def plan_check(a):
    result = plan_gate.check(json.loads(pathlib.Path(a.plan).read_text("utf-8")), set(a.allow))
    text = plan_gate.markdown(result, a.title)
    print(text)
    if a.summary:
        with open(a.summary, "a", encoding="utf-8") as f:
            f.write(text)
    return 1 if result["block"] else 0


def plan_fingerprint(a):
    print(plan_gate.fingerprint(json.loads(pathlib.Path(a.plan).read_text("utf-8"))))
    return 0


def run_triage(a):
    files = triage.Files(a.evidence, a.playbooks)
    chat = triage.http_chat(a.url, a.model, os.environ.get("VLLM_API_KEY", ""), a.host)
    print(triage.markdown(triage.run(files, chat, a.symptom, log=lambda s: print("  ..", s, file=sys.stderr))))
    return 0


def main(argv=None):
    p = argparse.ArgumentParser(prog="platformctl", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    top = p.add_subparsers(required=True, metavar="command")

    c = top.add_parser("contract", help="data contracts").add_subparsers(required=True, metavar="action")
    c.add_parser("check").set_defaults(run=contract_check)
    x = c.add_parser("version")
    x.add_argument("--base", default="origin/main")
    x.set_defaults(run=contract_version)
    x = c.add_parser("live")
    for n in ("product", "table", "schema"):
        x.add_argument(n)
    x.set_defaults(run=contract_live)
    x = c.add_parser("new")
    x.add_argument("id")
    x.add_argument("--domain", required=True)
    x.add_argument("--owner", required=True)
    x.set_defaults(run=contract_new)
    x = c.add_parser("aspect")
    x.add_argument("product")
    x.set_defaults(run=contract_aspect)

    pl = top.add_parser("plan", help="Terraform plans").add_subparsers(required=True, metavar="action")
    x = pl.add_parser("fingerprint")
    x.add_argument("plan")
    x.set_defaults(run=plan_fingerprint)
    x = pl.add_parser("check")
    x.add_argument("plan")
    x.add_argument("--allow", action="append", default=[], help="address that may be deleted or replaced; repeat for more")
    x.add_argument("--summary", help="append the result to this file")
    x.add_argument("--title", default="Terraform plan")
    x.set_defaults(run=plan_check)

    x = top.add_parser("triage", help="suggest a cause for an incident")
    x.add_argument("evidence")
    x.add_argument("symptom")
    x.add_argument("--playbooks", default="docs/rca")
    x.add_argument("--url", default=os.environ.get("LLM_URL", "http://localhost:8080"))
    x.add_argument("--host", default="chat-llm.ai.lab.internal")
    x.add_argument("--model", default="chat")
    x.set_defaults(run=run_triage)

    a = p.parse_args(argv)
    return a.run(a)
