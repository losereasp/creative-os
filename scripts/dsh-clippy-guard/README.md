# dsh-clippy-guard

DeepSeek Harness adapter for the `AGENTS.md` rule "do not write `context/`, `memory/`, `knowledge/`,
or `processes/` without explicit approval". It hooks `tools/pre-execute` and turns a matching call into
an approval prompt (`ask`), never a hard deny.

- File tools (`write`, `edit`, …): exact check of the target path against the nearest repository root
  (found by `.agents/skills/creative-os/SKILL.md`).
- Shell tools (`pwsh`, `bash`): heuristic — a mutating verb plus a curated path in the command.
  Read-only commands pass silently; a false positive only costs one prompt.
- Guard errors fail open; unanswered approval fails closed (harness behaviour).

Install into the DSH `web` profile (once per machine):

```text
plugin_manager install_bundle  target = <repo>\scripts\dsh-clippy-guard
```

Remove: `plugin_manager remove_bundle dsh-clippy-guard`. Tests: `node --test tests/dsh-clippy-guard.test.mjs`.

Equivalents in other runtimes: Claude Code `.claude/hooks/protect-curated-dirs.ps1`, Antigravity
`.agents/hooks.json`.
