<p align="center"><img src="assets/logo.svg" width="480" alt="[( gh-ops )]"></p>

# gh-ops

[![build](https://github.com/krm-demo/gh-ops/actions/workflows/build.yml/badge.svg)](https://github.com/krm-demo/gh-ops/actions/workflows/build.yml)
[![License: Apache 2.0](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

Part of the projects of [krm-demo.org](https://krm-demo.org), next to
[core-utils](https://github.com/krm-demo/core-utils) (th-tool and the core-utils libraries), whose releases these
scripts keep in order. Scripts and agent skills for keeping GitHub accounts and releases tidy: `gh`, GitHub Packages, Maven Central,
Actions storage. Each script shows what it would change and asks before it changes anything. They run with the
bash 3.2 of macOS and on Linux, and need only [`gh`](https://cli.github.com) (with its built-in `--jq`) and `curl`.

| Script | What it does |
| --- | --- |
| [`delete-package-version.sh`](scripts/delete-package-version.sh) `<version> [--owner O] [--type maven]` | deletes one version of every package that has it: what a release that stopped half-way left in GitHub Packages |
| [`delete-merged-branches.sh`](scripts/delete-merged-branches.sh) `[--owner O] [repo …]` | deletes the branches whose pull requests are all merged or closed; lists the ones that never had a pull request |
| [`delete-old-artifacts.sh`](scripts/delete-old-artifacts.sh) `[--owner O] [--days N] [--all] [repo …]` | deletes old Actions artifacts of private repositories, which fill the storage quota ("Artifact storage quota has been hit") |
| [`upload-maven-to-github-packages.sh`](scripts/upload-maven-to-github-packages.sh) `<staging dir>` | uploads a Maven release to GitHub Packages file by file, retrying 429, 5xx and timeouts; a 409 is fine when the file there has the same bytes |

## Running them

Without a clone, straight from GitHub (the questions still go to your terminal):

```bash
bash <(gh api -H "Accept: application/vnd.github.raw" repos/krm-demo/gh-ops/contents/scripts/delete-merged-branches.sh)
bash <(gh api -H "Accept: application/vnd.github.raw" repos/krm-demo/gh-ops/contents/scripts/delete-package-version.sh) 1.2.3
```

From a clone:

```bash
gh repo clone krm-demo/gh-ops && cd gh-ops
scripts/delete-old-artifacts.sh --days 7
```

`delete-package-version.sh` needs two more scopes for `gh`; it asks for them once (`gh auth refresh -s read:packages,delete:packages`).

The uploader runs in a release workflow, after the build has put the signed release into a local Maven layout:

```yaml
      - name: Upload to GitHub Packages
        env:
          GITHUB_PACKAGES_TOKEN: ${{ github.token }}      # permissions: packages: write
        run: scripts/upload-maven-to-github-packages.sh build/staging-deploy
```

## Why these exist

Each one answers something that went wrong in a real release: an upload to GitHub Packages that stopped half-way with
409 Conflict (a retried PUT of a file that had already landed), the cleanup that then needed a user token, merged
branches piling up, and a full Actions storage quota that failed every build. [`tests/upload-test.sh`](tests/upload-test.sh)
replays the upload failures against a fake GitHub Packages.

## Building

`tests/upload-test.sh` and [ShellCheck](https://www.shellcheck.net) are the check `build` (.github/workflows/build.yml):

```bash
shellcheck -S style scripts/*.sh tests/*.sh && tests/upload-test.sh
```

## Logo and license

The logo is the wordmark of krm-demo.org, `[( gh-ops )]`, drawn as paths by [`assets/make-logo.py`](assets/make-logo.py)
from JetBrains Mono (SIL Open Font License 1.1): `logo.svg` for this page, `logo-mark.svg` square, and
`social-preview.png` (1280×640) for the repository's social preview. The code is under the
[Apache License 2.0](LICENSE).
