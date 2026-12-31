"""Data contracts: check one, compare two versions, compare with the live table, create a new one."""
import re

import yaml

TYPES = {"STRING", "INT64", "FLOAT64", "NUMERIC", "BOOL", "DATE", "TIMESTAMP", "JSON"}
CLASSES = {"public", "internal", "personal"}
FREQUENCIES = {"Hourly", "Daily", "Weekly", "Monthly"}
ID = re.compile(r"^[a-z][a-z0-9-]{2,40}$")
NAME = re.compile(r"^[a-z][a-z0-9_]{0,60}$")
VERSION = re.compile(r"^\d+\.\d+\.\d+$")
SUSPICIOUS = re.compile(r"(^|_)(e?mail|phone|full_name|first_name|last_name|birth|address|iban|ssn|passport)(_|$)")
LIVE_TYPES = {"INTEGER": "INT64", "FLOAT": "FLOAT64", "BOOLEAN": "BOOL"}     # what "bq show" calls them


def load(text):
    data = yaml.safe_load(text)
    if not isinstance(data, dict):
        raise ValueError("the file is not a mapping")
    return data


def validate(c, stem=None):
    """Every problem as one readable line. An empty list means the contract is fine."""
    out = []
    for key in ("id", "name", "domain", "version", "owner_email", "description", "refresh", "access", "tables"):
        if not c.get(key):
            out.append(f"{key} is missing")
    if out:
        return out
    if not ID.match(str(c["id"])):
        out.append("id: 3 to 41 lowercase letters, digits and hyphens")
    if stem and stem != c["id"]:
        out.append(f"id is {c['id']} but the file is called {stem}.yaml")
    if not VERSION.match(str(c["version"])):
        out.append("version must look like 1.2.0")
    if "@" not in str(c["owner_email"]):
        out.append("owner_email is not an address")
    r = c["refresh"]
    if not isinstance(r, dict) or r.get("frequency") not in FREQUENCIES or not isinstance(r.get("max_age_hours"), int):
        out.append(f"refresh needs frequency ({', '.join(sorted(FREQUENCIES))}) and max_age_hours")
    for a in c["access"]:
        if a.get("role") != "roles/bigquery.dataViewer":
            out.append(f"access {a.get('id')}: consumers may only read (roles/bigquery.dataViewer)")
    seen = set()
    for t in c["tables"]:
        name = t.get("name", "?")
        if not NAME.match(str(name)):
            out.append(f"table {name}: lowercase letters, digits and underscores")
        if name in seen:
            out.append(f"table {name} appears twice")
        seen.add(name)
        if not t.get("description"):
            out.append(f"table {name} has no description")
        cols = t.get("columns") or []
        names = [x.get("name") for x in cols]
        if not cols:
            out.append(f"table {name} has no columns")
        out += [f"{name}.{n} appears twice" for n in sorted({str(n) for n in names if names.count(n) > 1})]
        if t.get("fresh_by") and t["fresh_by"] not in [x.get("name") for x in cols if x.get("type") == "TIMESTAMP"]:
            out.append(f"{name}: fresh_by must be a TIMESTAMP column of the table")
        for col in cols:
            where = f"{name}.{col.get('name')}"
            if not NAME.match(str(col.get("name"))):
                out.append(f"{where}: lowercase letters, digits and underscores")
            if col.get("type") not in TYPES:
                out.append(f"{where}: unknown type {col.get('type')}")
            if not col.get("description"):
                out.append(f"{where} has no description")
            kind = col.get("classification", "internal")
            if kind not in CLASSES:
                out.append(f"{where}: classification must be one of {', '.join(sorted(CLASSES))}")
            if kind == "personal":
                out.append(f"{where}: a data product must not publish personal data")
            elif SUSPICIOUS.search(str(col.get("name"))) and kind != "public":
                out.append(f"{where} sounds like personal data; rename it, remove it, or mark it public with a reason in the description")
    return out


def _tables(c):
    return {t["name"]: {x["name"]: x for x in t["columns"]} for t in c["tables"]}


def compare(old, new):
    """(breaking, additions) between two versions of one contract, seen by a consumer."""
    breaking, added = [], []
    a, b = _tables(old), _tables(new)
    breaking += [f"table {t} was removed" for t in a.keys() - b.keys()]
    added += [f"table {t} is new" for t in b.keys() - a.keys()]
    for t in a.keys() & b.keys():
        breaking += [f"{t}.{n} was removed" for n in a[t].keys() - b[t].keys()]
        added += [f"{t}.{n} is new" for n in b[t].keys() - a[t].keys()]
        for n in a[t].keys() & b[t].keys():
            x, y = a[t][n], b[t][n]
            if x["type"] != y["type"]:
                breaking.append(f"{t}.{n} changed from {x['type']} to {y['type']}")
            if x.get("required") and not y.get("required"):
                breaking.append(f"{t}.{n} may now be empty")
            if x.get("unique") and not y.get("unique"):
                breaking.append(f"{t}.{n} is no longer unique")
            if x.get("values") and set(y.get("values") or ["(anything)"]) - set(x["values"]):
                breaking.append(f"{t}.{n} may hold new values")
    if new["refresh"]["max_age_hours"] > old["refresh"]["max_age_hours"]:
        breaking.append("data may now be older than before")
    return sorted(breaking), sorted(added)


def check_version(old, new):
    """Problems with the version number, given what changed."""
    breaking, added = compare(old, new)
    was, now = ([int(x) for x in str(c["version"]).split(".")] for c in (old, new))
    if breaking and now[0] <= was[0]:
        return [f"needs version {was[0] + 1}.0.0: {b}" for b in breaking]
    if added and now <= was:
        return [f"needs version {was[0]}.{was[1] + 1}.0: {x}" for x in added]
    return []


def compare_live(contract, table, fields):
    """Differences between the promise and "bq show --schema --format=json"."""
    cols = _tables(contract).get(table)
    if cols is None:
        return [f"table {table} is not in the contract"]
    live = {f["name"]: LIVE_TYPES.get(f["type"], f["type"]) for f in fields}
    out = [f"{table}.{n} is promised but does not exist" for n in cols.keys() - live.keys()]
    out += [f"{table}.{n} exists but is not in the contract" for n in live.keys() - cols.keys()]
    out += [f"{table}.{n} is {live[n]}, promised {cols[n]['type']}" for n in cols.keys() & live.keys() if live[n] != cols[n]["type"]]
    return sorted(out)


def catalog_aspect(c):
    """The contract as Knowledge Catalog stores it, for "gcloud dataplex entries update --update-aspects". The number is Google's own project for built-in aspects."""
    return {"655216118709.global.data-contract": {"data": {
        "version": str(c["version"]),
        "description": c["description"].strip(),
        "dataQuality": {"overallScoreThreshold": 95},
        "refreshCadence": {"frequency": c["refresh"]["frequency"]},
    }}}


def scaffold(product_id, domain, owner):
    """A first contract and its SQL. It passes validation, so the first pull request can be about the data."""
    dataset = "dp_" + product_id.replace("-", "_")
    contract = f"""id: {product_id}
name: {product_id.replace("-", " ").capitalize()}
domain: {domain}
version: 0.1.0
owner_email: {owner}
description: Say in two sentences what one row is, and which question it answers.
refresh: {{frequency: Daily, max_age_hours: 26}}
access:
  - {{id: analyst, name: Analysts, role: roles/bigquery.dataViewer}}
tables:
  - name: main
    description: One row per something
    fresh_by: refreshed_at
    columns:
      - {{name: id, type: INT64, required: true, unique: true, description: Identifier of the row}}
      - {{name: refreshed_at, type: TIMESTAMP, required: true, description: When this row was built}}
"""
    sql = f"""config {{
  type: "table",
  schema: "{dataset}",
  name: "main",
  tags: ["product"],
  description: "The promise is in data-products/{product_id}.yaml",
  assertions: {{ uniqueKey: ["id"] }}
}}

SELECT
  1 AS id,
  CURRENT_TIMESTAMP() AS refreshed_at
"""
    return {f"data-products/{product_id}.yaml": contract, f"data/dataform/definitions/products/{dataset}_main.sqlx": sql}
