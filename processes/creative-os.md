# Creative OS Workflow

This process defines how multi-step creative and technical work runs across any compatible AI runtime (Claude Code, Codex, Antigravity, Grok Build, ZCode, Devin).

## Core loop

1. **Retrieve:** Read [context/goals.md](../context/goals.md), [memory/MEMORY.md](../memory/MEMORY.md), and relevant [knowledge/index.md](../knowledge/index.md) entries. Delegate broad read-only lookups to `Scout` so the main context stays compact.
2. **Scope & Lock:** For ambiguous, structural, or multi-step tasks, write `workspace/YYYY-MM-DD_slug/task-packet.md` with Goal, Scope, Non-goals, Definition of Done, and Verification method.
3. **Execute:** Apply the matching skill from `.agents/skills/` (mirrored in `.claude/skills/`).
4. **Verify:** Run the concrete verification (tests, build, visual frame check, and `./check.ps1` or `./check.sh`).
5. **Close:** Write `workspace/YYYY-MM-DD_slug/outcome.md` with one explicit status (`VERIFIED`, `VERIFIED WITH CAVEATS`, `PARTIAL`, `BLOCKED`, or `REJECTED`) backed by evidence.

## Skill map by stage

| Stage | Skill |
|---|---|
| Workflow & handoff setup | `creative-os` |
| Static visual direction, meaning, hierarchy | `art-director` |
| Temporal direction, beats, rhythm, continuity | `motion-director` |
| Shot target & Definition of Done before DCC work | `shot-prep` (applies [knowledge/shot-readability-checklist.md](../knowledge/shot-readability-checklist.md)) |
