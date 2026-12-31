"""Read a Terraform plan (terraform show -json) and stop the changes that nobody should approve by accident."""
import hashlib
import json

HOLDS_DATA = {
    "google_bigquery_dataset", "google_bigquery_table", "google_storage_bucket", "google_sql_database_instance", "google_sql_database",
    "google_secret_manager_secret", "google_pubsub_topic", "google_pubsub_subscription", "google_kms_crypto_key", "google_project",
    "google_datastream_stream", "azurerm_key_vault",
}
BILLS_BY_THE_HOUR = {
    "google_composer_environment": "managed Airflow, about $0.70 an hour",
    "google_dataflow_flex_template_job": "a streaming job, day and night",
    "google_sql_database_instance": "a database instance",
    "google_container_node_pool": "Kubernetes nodes",
    "google_container_cluster": "a Kubernetes cluster",
    "azurerm_kubernetes_cluster": "a Kubernetes cluster",
    "azurerm_kubernetes_cluster_node_pool": "Kubernetes nodes",
}
PUBLIC = {"allUsers", "allAuthenticatedUsers"}
TOO_WIDE = {"roles/owner", "roles/editor"}


def _members(after):
    return {after.get("member")} | set(after.get("members") or [])


def check(plan, allowed=()):
    """{"block": [...], "warn": [...], "counts": {...}}. Addresses in allowed may be deleted or replaced."""
    block, warn, counts = [], [], {"create": 0, "update": 0, "delete": 0, "replace": 0}
    for rc in plan.get("resource_changes", []):
        if rc.get("mode") == "data":
            continue
        actions, kind, where = rc["change"]["actions"], rc["type"], rc["address"]
        after = rc["change"].get("after") or {}
        action = "replace" if set(actions) == {"create", "delete"} else actions[0]
        if action in counts:
            counts[action] += 1
        if action in ("delete", "replace") and kind in HOLDS_DATA and where not in allowed:
            why = ", ".join(".".join(map(str, p)) for p in rc["change"].get("replace_paths", []))
            block.append(f"{action} of {where}, which holds data" + (f" (because of {why})" if why else ""))
        if action not in ("create", "update", "replace"):
            continue
        if kind == "google_service_account_key":
            block.append(f"{where}: no service account keys; use workload identity")
        if PUBLIC & _members(after):
            block.append(f"{where}: grants access to everyone on the internet")
        if after.get("role") in TOO_WIDE:
            block.append(f"{where}: {after['role']} is too wide")
        if kind.startswith("google_compute_") and "firewall" in kind and after.get("direction", "INGRESS") == "INGRESS":
            match = (after.get("match") or [{}])[0]
            ranges = set(after.get("source_ranges") or []) | set(match.get("src_ip_ranges") or [])
            if ranges & {"0.0.0.0/0", "::/0"} and (after.get("action") == "allow" or after.get("allow")):
                block.append(f"{where}: opens the network to the whole internet")
        if action == "create" and kind in BILLS_BY_THE_HOUR:
            warn.append(f"{where}: starts {BILLS_BY_THE_HOUR[kind]}")
    return {"block": block, "warn": warn, "counts": counts}


def fingerprint(plan):
    """One short code for what a plan will do. The apply job stops when it differs from the plan that was approved."""
    todo = sorted(
        json.dumps([rc["address"], rc["change"]["actions"], rc["change"].get("after"), rc["change"].get("after_unknown")], sort_keys=True)
        for rc in plan.get("resource_changes", []) if rc["change"]["actions"] not in (["no-op"], ["read"])
    )
    return "none" if not todo else hashlib.sha256("\n".join(todo).encode()).hexdigest()[:16]


def markdown(result, title="Terraform plan"):
    c = result["counts"]
    lines = [f"### {title}", "", f"{c['create']} to create, {c['update']} to change, {c['replace']} to replace, {c['delete']} to delete.", ""]
    lines += [f"- **Blocked:** {x}" for x in result["block"]] + [f"- Costs money: {x}" for x in result["warn"]]
    if not result["block"]:
        lines.append("- No blocked changes. A person still reads the plan.")
    return "\n".join(lines) + "\n"
