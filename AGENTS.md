# BallHammer

<!-- workflow:begin (written by luinbytes/workflow sync.py) -->
## Workflow

Work with pstack, as `~/.agents/AGENTS.md` says. If `~/.local/share/pstack` is missing, as in a cloud session, first run `git clone --depth 1 https://github.com/luinbytes/workflow /tmp/workflow && /tmp/workflow/install.sh`. Stop at a verified pull request: only Lu merges. This repo's values:

- Release and integration branch: `main`. Open PRs against `main`.
- Required CI checks: none.
- Local gate: `for test in tests/*_smoke.lua; do lua "$test" || exit 1; done`, `bash tests/runtime_compile_smoke.sh`, and `find scripts -name '*.lua' -print0 | xargs -0 -n1 luac -p`. This is the bar until CI exists.
- Changelog: `CHANGELOG.md`.
<!-- workflow:end -->
