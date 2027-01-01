# Building and releasing Duplicati

## Local

From the repository root, build the selected version for both architectures with Python 3.11+:

```sh
python scripts/build-package.py
```

On Windows, `py scripts/build-package.py` works too. Nothing is installed. `dist/` receives the two APKs and `SHA256SUMS` for this build. Upstream ZIPs and intermediate archives are removed when the command finishes.

To select another stable release, prepare the metadata first:

```sh
python scripts/prepare-release.py 2.4.1.2
python scripts/build-package.py
```

Preparation updates the version, manifest, README, changelog and upstream digests in your working tree. It only accepts official stable releases with both Linux CLI assets and SHA-256 values supplied by GitHub. No manual digest entry, commit, tag or push is needed. Use `--revision r02` for a packaging-only revision. For upgrade testing, keep the old APK and install the new APK over it on the test NAS.

If you already use Docker, the equivalent build from PowerShell or a POSIX shell is:

```sh
docker run --rm -v "${PWD}:/src" -w /src python:3.12-slim python scripts/build-package.py
```

Docker may pull the Python image the first time; the native Python command does not need Docker. Docker packages built with the default container user may be owned by root on Linux.

## GitHub

1. **Prepare release** (`workflow_dispatch`): select a stable version and ADM revision. The same preparation script opens a release PR against `master`. Review it, test the APKs and merge. The weekly check can propose the next stable release once the currently selected package has been published; it does not merge or publish. Enable GitHub Actions' permission to create pull requests in the repository settings.
2. **Publish release** (`workflow_dispatch`): after validation, EndMove runs this workflow on `master`. It builds both APKs, tests the packaged lifecycle hooks, checks `SHA256SUMS`, and publishes a GitHub Release for that commit. It refuses to overwrite an existing version tag. The version in the manifest is the GitHub release tag, e.g. `2.4.1.0.r01`.

In **Publish release -> Run workflow**, check **Publish as a GitHub pre-release** to label the release for testing. Leave it unchecked for a normal release. Both use the same APKs and tag. To promote a pre-release without changing the APKs, edit that release on GitHub and clear its pre-release status.

Publishing on GitHub does not submit the package to ASUSTOR App Central.
