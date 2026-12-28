# gh-ops: notes for AI sessions

Scripts and an agent skill (`skills/gh-ops`) for keeping GitHub accounts and releases tidy. Public: never name or link
private repositories, people's email addresses, or anything of a particular company; examples use `krm-demo` or placeholders.

## Rules

- Tasks are GitHub issues labelled `claude-code`; a pull request says `Closes #N` or `Part of #N`.
- Work on a branch; commit as `krm-demo <krm-demo@users.noreply.github.com>`. `main` changes only through a pull
  request, merged as a merge commit (never squash or rebase), when the check `build` is green, with the owner's
  approval for that pull request. Never force-push. Long texts of pull requests and issues go with `--body-file`.
- Every script that changes something shows the list first and asks (`ask` reads `/dev/tty`, so `bash <(...)` works),
  runs on the bash 3.2 of macOS (no `mapfile`, no associative arrays, `date -v` with a GNU fallback), needs only `gh`
  and `curl`, and takes the owner from `gh api user` when none is given.
- A script that runs in workflows retries what is safe to retry (reads; uploads whose outcome it can check) and never
  repeats a write blindly.
- A new or changed script also changes the table in `README.md` and the one in `skills/gh-ops/SKILL.md`.
- Before a pull request: `shellcheck -S style scripts/*.sh tests/*.sh && tests/upload-test.sh && tests/variables-test.sh`.
- Never print secrets (tokens, keys, passwords).
