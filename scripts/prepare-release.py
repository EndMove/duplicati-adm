"""Select a stable Duplicati release and record the official Linux asset digests"""

import argparse
import json
import os
from pathlib import Path
import re
import urllib.request


ROOT = Path(__file__).resolve().parents[1]
API = "https://api.github.com/repos/duplicati/duplicati/releases"
RELEASE = "https://github.com/duplicati/duplicati/releases/tag/v"


def fetch(path):
  headers = {"Accept": "application/vnd.github+json"}
  if token := os.environ.get("GH_TOKEN"):
    headers["Authorization"] = f"Bearer {token}"
  request = urllib.request.Request(API + path, headers=headers)
  with urllib.request.urlopen(request, timeout=60) as response:
    return json.load(response)


def find_stable(version):
  """GitHub tags include the release date; callers need only the version number"""
  page = 1
  while releases := fetch(f"?per_page=100&page={page}"):
    for release in releases:
      match = re.fullmatch(r"v(\d+\.\d+\.\d+\.\d+)_stable_\d{4}-\d{2}-\d{2}", release["tag_name"])
      if match and not release["draft"] and not release["prerelease"]:
        if version == "latest" or match[1] == version:
          return release
    page += 1
  raise ValueError(f"No stable release found for {version}")


def prepare(version, revision):
  if version != "latest" and not re.fullmatch(r"\d+\.\d+\.\d+\.\d+", version):
    raise ValueError("Expected a four-part version or latest")
  if not re.fullmatch(r"r\d{2,}", revision):
    raise ValueError("Expected an ADM revision such as r01")
  release = find_stable(version)
  tag = release["tag_name"].removeprefix("v")
  upstream = tag.split("_")[0]
  assets = {asset["name"]: asset for asset in release["assets"]}
  digests = {}
  for architecture, rid in (("x86-64", "x64"), ("arm64", "arm64")):
    name = f"duplicati-{tag}-linux-{rid}-cli.zip"
    digest = assets.get(name, {}).get("digest") or ""
    if not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
      raise ValueError(f"GitHub has no SHA-256 for {name}")
    digests[architecture] = digest.removeprefix("sha256:")

  manifest_path = ROOT / "CONTROL/config.json"
  manifest = json.loads(manifest_path.read_bytes())
  old_version = manifest["general"]["version"]
  new_version = f"{upstream}.{revision}"
  manifest["general"]["version"] = new_version
  readme = ROOT / "README.md"
  text, count = re.subn(
    r"(?m)^__Duplicati version__: _`[^`]+`_$",
    f"__Duplicati version__: _`{upstream}`_",
    readme.read_text(encoding="utf-8"),
  )
  if count != 1:
    raise ValueError("Cannot locate the Duplicati version in README.md")

  files = {
    manifest_path: json.dumps(manifest, indent=2, separators=(",", ":")) + "\n",
    ROOT / "duplicati_version": tag + "\n",
    ROOT / "scripts/upstream-sha256.json": json.dumps(digests, indent=2) + "\n",
    readme: text,
  }

  if old_version != new_version:
    changelog = ROOT / "CONTROL/changelog.txt"
    release_url = f"{RELEASE}{tag}"
    entry = (
      f"Version {new_version}\n"
      f"- Update Duplicati to {upstream}, release notes ({release_url}).\n\n"
    )
    files[changelog] = entry + changelog.read_text(encoding="utf-8")
  for path, content in files.items():
    path.write_text(content, encoding="utf-8", newline="\n")
  return new_version


if __name__ == "__main__":
  parser = argparse.ArgumentParser(description=__doc__)
  parser.add_argument("version", help="e.g. 2.4.1.2, or latest")
  parser.add_argument("--revision", default="r01")
  args = parser.parse_args()
  print(prepare(args.version, args.revision))
