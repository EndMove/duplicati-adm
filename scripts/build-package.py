"""Build an ASUSTOR APK from the official Duplicati Linux ZIP"""

import argparse
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
import re
import shutil
import tarfile
import tempfile
import urllib.request
import zipfile


ROOT = Path(__file__).resolve().parents[1]
# ADM architecture: upstream RID suffix and ELF machine number
TARGETS = {
  "x86-64": ("x64", 62),
  "arm64": ("arm64", 183),
}


def add_file(archive, name, stream, size, mode):
  """Set Unix permissions explicitly, even when building on Windows"""
  entry = tarfile.TarInfo("./" + name)
  entry.size = size
  entry.mode = mode
  archive.addfile(entry, stream)


LIB_IMPORT = re.compile(r'\. "\$\(dirname "\$0"\)/\.\./lib/([A-Za-z0-9_-]+\.sh)"')


def standalone_hook(path, parents=()):
  """Inline lib/ imports at the point where the source hook would execute them"""
  if path in parents:
    chain = " -> ".join(item.name for item in (*parents, path))
    raise ValueError(f"Circular shell library import: {chain}")
  lines = []
  for index, line in enumerate(path.read_text(encoding="utf-8").splitlines()):
    if parents and index == 0 and line.startswith("#!"):
      continue
    match = LIB_IMPORT.fullmatch(line.strip())
    if match:
      library = ROOT / "lib" / match[1]
      if not library.is_file():
        raise ValueError(f"{path.name}: missing shell library lib/{match[1]}")
      # Preserve the library verbatim (in particular, shell heredoc delimiters).
      lines.append(standalone_hook(library, (*parents, path)).rstrip("\n"))
    else:
      lines.append(line)
  return "\n".join(lines) + "\n"


def build(architecture, source, output):
  """Stage both APKG components privately; replace the output only on success"""
  rid, machine = TARGETS[architecture]
  release = (ROOT / "duplicati_version").read_text().strip()
  digest = json.loads((ROOT / "scripts/upstream-sha256.json").read_bytes())[architecture]
  manifest = json.loads((ROOT / "CONTROL/config.json").read_bytes())
  manifest["general"]["architecture"] = architecture
  version = manifest["general"]["version"]
  if version.rpartition(".r")[0] != release.split("_")[0]:
    raise ValueError("CONTROL/config.json version does not match duplicati_version")
  stem = f"duplicati-{release}-linux-{rid}-cli"
  output.mkdir(parents=True, exist_ok=True)
  with tempfile.TemporaryDirectory(dir=output) as temp:
    work = Path(temp)
    if source is None:
      source = work / (stem + ".zip")
      url = f"https://github.com/duplicati/duplicati/releases/download/v{release}/{source.name}"
      with urllib.request.urlopen(url, timeout=90) as response, source.open("wb") as file:
        shutil.copyfileobj(response, file)
    with source.open("rb") as file:
      if hashlib.file_digest(file, "sha256").hexdigest() != digest:
        raise ValueError(f"Unexpected SHA-256 for {source}")

    with zipfile.ZipFile(source) as payload:
      # The CLI edition includes the web UI. The ELF header identifies the
      # Linux executable's architecture independently of the ZIP filename
      payload.getinfo(stem + "/webroot/index.html")
      with payload.open(stem + "/duplicati-server") as file:
        header = file.read(20)
      if header[:6] != b"\x7fELF\x02\x01" or int.from_bytes(header[18:20], "little") != machine:
        raise ValueError("Unexpected server architecture")
      with tarfile.open(work / "data.tar.gz", "w:gz", compresslevel=6) as archive:
        for entry in payload.infolist():
          if entry.is_dir():
            continue
          relative = PurePosixPath(entry.filename).relative_to(stem)
          if ".." in relative.parts:
            raise ValueError(f"Invalid archive path: {relative}")
          unix_mode = entry.external_attr >> 16
          mode = 0o755 if unix_mode & 0o111 else 0o644
          with payload.open(entry) as file:
            add_file(archive, "bin/" + str(relative), file, entry.file_size, mode)

    with tarfile.open(work / "control.tar.gz", "w:gz") as archive:
      for path in sorted((ROOT / "CONTROL").iterdir()):
        data = path.read_bytes()
        if path.name == "config.json":
          data = (json.dumps(manifest, indent=2, separators=(",", ":")) + "\n").encode()
        elif path.suffix == ".sh":
          data = standalone_hook(path).encode()
        mode = 0o755 if path.suffix == ".sh" else 0o644
        add_file(archive, path.name, io.BytesIO(data), len(data), mode)
    name = f"{manifest['general']['package']}_{version}_{architecture}.apk"
    with zipfile.ZipFile(work / name, "w") as apk:
      apk.writestr("apkg-version", "2.0\n")
      for component in ("control.tar.gz", "data.tar.gz"):
        apk.write(work / component, component)
    (work / name).replace(output / name)
    return output / name


if __name__ == "__main__":
  parser = argparse.ArgumentParser(description=__doc__)
  parser.add_argument("--architecture", choices=TARGETS, help="default: build both APKs and SHA256SUMS")
  parser.add_argument("--source", type=Path, help="use a local copy of the official ZIP")
  parser.add_argument("--output", type=Path, default=ROOT / "dist")
  args = parser.parse_args()
  if args.architecture:
    print(build(args.architecture, args.source, args.output))
  else:
    if args.source:
      parser.error("--source needs --architecture")
    # List only artifacts from this run, even if dist/ holds older test APKs.
    checksums = []
    for architecture in TARGETS:
      apk = build(architecture, None, args.output)
      with apk.open("rb") as file:
        digest = hashlib.file_digest(file, "sha256").hexdigest()
      checksums.append(f"{digest}  {apk.name}\n")
      print(apk)
    (args.output / "SHA256SUMS").write_text("".join(checksums), encoding="ascii", newline="\n")
