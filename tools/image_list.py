#!/usr/bin/env python3
"""List every container image the platform needs, for mirroring to an isolated site.

  python3 tools/image_list.py --env rke2 > airgap/images.txt
  python3 tools/image_list.py --env rke2 --hauler > airgap/hauler-images.yaml

It renders each chart in gitops/platform/components.json with helm and reads image
references from three places: normal `image:` lines, operator custom resources that
split an image into repository/image/version, and airgap/extra-images.txt for images
that only appear at runtime. Needs helm and access to the chart repositories.
"""
import argparse
import json
import pathlib
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

ROOT = pathlib.Path(__file__).resolve().parent.parent
IMAGE = re.compile(r'^\s*(?:-\s+)?"?image"?:\s*["\']?([^\s"\'#{}]+)["\']?\s*,?\s*$')
ANY_REF = re.compile(r'\b((?:[a-z0-9-]+\.)+[a-z]{2,}(?::\d+)?/[a-z0-9._/-]+(?::[A-Za-z0-9._-]+|@sha256:[0-9a-f]{64}))')


def normalize(ref):
    """Give Docker Hub short names their full form, as containerd does."""
    first, _, rest = ref.partition("/")
    if not rest:
        return "docker.io/library/" + ref
    if "." not in first and ":" not in first and first != "localhost":
        return "docker.io/" + ref
    return ref


def is_pinned(ref):
    return "@sha256:" in ref or ":" in ref.rsplit("/", 1)[-1]


def extract(text):
    """Image references in rendered YAML."""
    found, block = set(), {}

    def flush():
        if {"repository", "image", "version"} <= block.keys() and "/" in block["repository"]:
            sep = "@" if block["version"].startswith("sha256:") else ":"
            found.add(f'{block["repository"]}/{block["image"]}{sep}{block["version"]}')
        block.clear()

    indent = None
    for line in text.splitlines():
        m = IMAGE.match(line)
        if m and is_pinned(m[1]):
            found.add(normalize(m[1]))
        kv = re.match(r'^(\s*)(repository|image|version):\s*"?([^\s"]+)"?\s*$', line)
        if kv:
            if indent is not None and len(kv[1]) != indent:
                flush()
            indent = len(kv[1])
            if kv[2] in block:
                flush()
            block[kv[2]] = kv[3]
        elif line.strip() and indent is not None and len(line) - len(line.lstrip()) < indent:
            flush()
            indent = None
        if re.search(r'image|IMAGE|value:|--', line):      # operator arguments and env vars
            found.update(normalize(r) for r in ANY_REF.findall(line) if "://" + r not in line)
    flush()
    return {r for r in found if is_pinned(r)}


def collisions(refs):
    """Images that would land on the same mirror path once the registry name is dropped."""
    seen = {}
    for r in refs:
        seen.setdefault(r.split("/", 1)[1], set()).add(r)
    return [sorted(v) for v in seen.values() if len(v) > 1]


def render(component, env):
    cmd = ["helm", "template", component["name"], "--namespace", component["namespace"]]
    if "path" in component:
        if not component["path"].startswith("charts/"):
            return ""
        cmd.insert(3, str(ROOT / component["path"]))
        base = ROOT / component["path"]
    else:
        repo = component["repo"]
        if repo.startswith("oci://"):
            cmd.insert(3, f'{repo}/{component["chart"]}')
        else:
            cmd[3:3] = [component["chart"], "--repo", repo]
        cmd += ["--version", component["version"]]
        base = ROOT / "platform" / component["name"]
    for f in ("values.yaml", f"values-{env}.yaml"):
        if (base / f).exists():
            cmd += ["-f", str(base / f)]
    p = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8")
    if p.returncode:
        raise RuntimeError(f'{component["name"]}: {p.stderr.strip()[:400]}')
    return p.stdout


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--env", default="rke2")
    p.add_argument("--hauler", action="store_true", help="print a Hauler manifest instead of a plain list")
    a = p.parse_args(argv)
    components = json.loads((ROOT / "gitops/platform/components.json").read_text("utf-8"))["components"]
    refs = set()
    with ThreadPoolExecutor(6) as pool:
        for c, text in zip(components, pool.map(lambda c: render(c, a.env), components), strict=True):
            images = extract(text)
            print(f'{c["name"]}: {len(images)} images', file=sys.stderr)
            refs |= images
    extra = ROOT / "airgap/extra-images.txt"
    refs |= {normalize(x.split("#")[0].strip()) for x in extra.read_text("utf-8").splitlines() if x.split("#")[0].strip()}
    for group in collisions(refs):
        print("WARNING same path on the mirror:", ", ".join(group), file=sys.stderr)
    if a.hauler:
        print("apiVersion: content.hauler.cattle.io/v1\nkind: Images\nmetadata:\n  name: platform\nspec:\n  images:")
        for r in sorted(refs):
            print(f"    - name: {r}\n      platform: linux/amd64")
    else:
        print("\n".join(sorted(refs)))


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as e:
        raise SystemExit(f"error: {e}") from None
