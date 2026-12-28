---
name: gh-ops
description: >-
  Keep GitHub repositories and releases tidy with the scripts of krm-demo/gh-ops, run straight from GitHub with
  bash <(gh api ...). Use it to delete merged branches, make GitHub delete them by itself after a merge, delete old
  Actions artifacts or one version of a package, or set a repository's description, homepage, topics, social
  preview and variables of GitHub Actions. Also use it to run or explain any script with bash <(gh api ...).
license: Apache-2.0
metadata:
  author: krm-demo
  homepage: https://github.com/krm-demo/gh-ops
---

# gh-ops

| Task | Script and arguments |
| --- | --- |
| GitHub deletes a branch by itself after its merge | `set-auto-delete-branches.sh [--owner O] [--off] [repo …]` |
| Delete branches that were merged or closed earlier | `delete-merged-branches.sh [--owner O] [repo …]` |
| Description, homepage, topics, social preview | `set-repo-look.sh [--owner O] <repo> [--description T] [--homepage U] [--topics a,b] [--preview F]` |
| Variables of GitHub Actions, also from lines that another script printed | `set-repo-variables.sh <repo> [--owner O] [--file F] [--last NAME] [NAME=value …]` |
| Free the Actions storage | `delete-old-artifacts.sh [--owner O] [--days N] [--all] [repo …]` |
| Delete one version of the packages | `delete-package-version.sh <version> [--owner O] [--type maven]` |

**Without repository names, the scripts that take `[repo …]` work on every repository of the owner.** Name the
repositories unless the owner asked for all of them.

## Run a script without a clone

```bash
bash <(gh api -H "Accept: application/vnd.github.raw" repos/krm-demo/gh-ops/contents/scripts/<script>) <arguments>
```

`gh api` downloads the text of the script, `<( … )` gives that output a file name such as `/dev/fd/63`, and `bash` runs
it with the arguments after the `)`. Standard input stays free, so the script can ask its question; with
`gh api … | bash` it would not be. It needs bash or zsh, and a `gh` login with rights to the repositories.

`command not found` right after the start usually means that the download failed and bash got GitHub's error message:
look at the line of `gh` above it.

## Rules for an agent

1. Read the script before you run it: run only the `gh api …` part. Then run that same version, with its commit in
   quotes: `"repos/krm-demo/gh-ops/contents/scripts/<script>?ref=<commit>"`.
2. Every script shows what it would change and asks `[y/N]`. First answer `n` and show the owner the list. Answer `y`
   only after the owner has approved exactly that list. A deleted package version or artifact may be gone for good.
3. Without a terminal, the `set-*` scripts read the answer from standard input
   (`echo n | bash <(…) …`). The `delete-*` scripts want a terminal: give the owner the command to run.
4. Afterwards read the setting or the list again, and report what really changed.
5. Never print tokens.
