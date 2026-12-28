<p align="center"><img src="assets/icon.svg" width="128" alt="[( gh )]"></p>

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
| [`set-auto-delete-branches.sh`](scripts/set-auto-delete-branches.sh) `[--owner O] [--off] [repo …]` | makes GitHub delete a branch by itself when its pull request is merged |
| [`delete-old-artifacts.sh`](scripts/delete-old-artifacts.sh) `[--owner O] [--days N] [--all] [repo …]` | deletes old Actions artifacts of private repositories, which fill the storage quota ("Artifact storage quota has been hit") |
| [`set-repo-look.sh`](scripts/set-repo-look.sh) `<repo> [--description T] [--homepage U] [--topics a,b] [--preview F]` | sets the description, homepage and topics, saves the social preview to `~/Downloads` and opens the settings page to upload it (GitHub has no API for that) |
| [`set-repo-variables.sh`](scripts/set-repo-variables.sh) `<repo> [--owner O] [--file F] [--last NAME] [NAME=value …]` | sets variables of GitHub Actions from lines `NAME  value` that another script printed: paste them, no clicking in the settings. `GCP_PROJECT_ID` (or the `--last` one) goes last, so that a workflow that waits for it finds the others |
| [`upload-maven-to-github-packages.sh`](scripts/upload-maven-to-github-packages.sh) `<staging dir>` | uploads a Maven release to GitHub Packages file by file, retrying 429, 5xx and timeouts; a 409 is fine when the file there has the same bytes |

## Running them

Without a clone, straight from GitHub (the questions still go to your terminal):

```bash
bash <(gh api -H "Accept: application/vnd.github.raw" repos/krm-demo/gh-ops/contents/scripts/delete-merged-branches.sh)
bash <(gh api -H "Accept: application/vnd.github.raw" repos/krm-demo/gh-ops/contents/scripts/delete-package-version.sh) 1.2.3
bash <(gh api -H "Accept: application/vnd.github.raw" repos/krm-demo/gh-ops/contents/scripts/set-repo-look.sh) gh-ops \
  --description "Scripts and agent skills for keeping GitHub accounts and releases tidy" \
  --homepage https://krm-demo.org --topics gh,github,github-cli,github-packages,maven-central,bash
bash <(gh api -H "Accept: application/vnd.github.raw" repos/krm-demo/gh-ops/contents/scripts/set-repo-variables.sh) my-repo
```

### How `bash <(gh api …)` works

It downloads a script and runs it, without saving it to a file:

| Part | What it does |
| --- | --- |
| `gh api repos/…/contents/scripts/x.sh` | asks GitHub for the file, with your `gh` login, so it works for private repositories too |
| `-H "Accept: application/vnd.github.raw"` | asks for the plain text; without it the answer is JSON with the text encoded inside |
| `<( … )` | *process substitution* of bash and zsh: runs the command and gives its output a file name, such as `/dev/fd/63` |
| `bash /dev/fd/63 …` | runs that "file"; everything after the closing `)` goes to the script as its arguments |

Why not `gh api … | bash`? There the script itself arrives through the keyboard's place (standard input), so a plain
`read` would swallow the next line of the script instead of your answer.

Keep in mind:

- It runs whatever is in `main` now, unseen. Use it only with repositories you trust. To read the script first, run
  only the `gh api …` part.
- To run exactly the version you have read, add its commit and quote the address:
  `"repos/krm-demo/gh-ops/contents/scripts/x.sh?ref=<commit>"`.
- When the download fails, bash gets GitHub's error message instead of a script and says `command not found`. Nothing
  is changed; look at the line of `gh` above it.
- It needs bash or zsh. A plain `sh` may not know `<( … )`.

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

## For AI agents

[`skills/gh-ops`](skills/gh-ops/SKILL.md) is an [Agent Skill](https://agentskills.io): which script fits which task, how
to run it without a clone, and what to show the owner before answering `y`. An agent that reads skills gets it with
`npx skills add krm-demo/gh-ops --skill gh-ops`.

## Why these exist

Each one answers something that went wrong in a real release: an upload to GitHub Packages that stopped half-way with
409 Conflict (a retried PUT of a file that had already landed), the cleanup that then needed a user token, merged
branches piling up, and a full Actions storage quota that failed every build. [`tests/upload-test.sh`](tests/upload-test.sh)
replays the upload failures against a fake GitHub Packages, and [`tests/variables-test.sh`](tests/variables-test.sh) sets
variables with a fake `gh`.

## Building

The two tests and [ShellCheck](https://www.shellcheck.net) are the check `build` (.github/workflows/build.yml):

```bash
shellcheck -S style scripts/*.sh tests/*.sh && tests/upload-test.sh && tests/variables-test.sh
```

## Logo and license

The logo `[( gh )]` comes from the logos of krm-demo.org ([krm-demo.org/brand](https://krm-demo.org/brand/index.html)):
[`assets/icon.svg`](assets/icon.svg) is `icon-gh-rounded.svg` there, and
[`assets/social-preview.png`](assets/social-preview.png) (1280×640) is `icon-gh-ops-rounded-1280x640.png`, the
repository's social preview, set with `set-repo-look.sh` (above). The code is under the
[Apache License 2.0](LICENSE).
