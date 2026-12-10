# Creative OS

A **runtime-neutral, multi-agent operating system** for creative and technical work — built so **Claude Code, Codex, Antigravity, Grok Build, ZCode, and Devin** all share the same durable context, skills, role boundaries, and deterministic safety guards.

Instead of locking your workflow into one AI tool's proprietary memory or prompts, Creative OS treats your repository as the single source of truth.

## Key Ideas

1. **One Contract, Many Runtimes (`AGENTS.md` + `CLAUDE.md`):**
   - `AGENTS.md` holds the canonical operating contract. `CLAUDE.md` is a thin `@AGENTS.md` pointer so rules never drift.
2. **Deterministic Curated-State Guards (Hooks, not just prose):**
   - Prose rules get forgotten; hooks do not. Pre-tool hooks across **Claude Code** (`.claude/settings.json` + `.claude/hooks/`), **Antigravity** (`.agents/hooks.json` + `scripts/agy-hooks/`), **ZCode** (`.zcode/config.json`), **Devin** (`.devin/hooks.v1.json`), and **DSH** (`scripts/dsh-clippy-guard/`) intercept writes to `context/`, `memory/`, `knowledge/`, and `processes/` and force explicit human approval.
3. **Bounded Roles (`Main` + `Scout`):**
   - Broad read-only retrieval across memory, knowledge, and prior workspaces is delegated to a read-only **Scout** subagent (`.agents/agents/scout.md` / `.claude/agents/scout.md`) that returns a compact Context Pack with `path:line` evidence — never a decision.
4. **Knowledge Is Applied, Not Filed (`knowledge/index.md`):**
   - Every knowledge file must be routed to a skill or process (or explicitly marked `reference-only`). The repo verifier fails on orphaned notes.
5. **Resumable Workspaces & Verified Outcomes (`workspace/YYYY-MM-DD_slug/`):**
   - Non-trivial tasks use a `task-packet.md` (Scope, Definition of Done, Verification) and close with an `outcome.md` carrying an explicit status (`VERIFIED`, `VERIFIED WITH CAVEATS`, `PARTIAL`, `BLOCKED`, or `REJECTED`).
6. **Deterministic Repo Health Check (`check.ps1` / `check.sh`):**
   - Verifies dead Markdown links, `CLAUDE.md` ↔ `AGENTS.md` sync, `.agents/skills/` ↔ `.claude/skills/` mirror parity, and `knowledge/index.md` routing. Stop hooks automatically block an agent from ending a turn while `check.ps1` reports an `ERROR`.

## Repository Layout

| Path | Purpose |
|---|---|
| `AGENTS.md` / `CLAUDE.md` | Canonical operating contract and thin Claude pointer |
| `context/` | Curated goals, working preferences, and profile (guarded) |
| `memory/` | Durable cross-runtime decisions and facts (guarded) |
| `knowledge/` | Routed craft/process notes indexed in `knowledge/index.md` (guarded) |
| `processes/` | Reusable workflows and tool rules (guarded) |
| `workspace/` | Resumable per-task folders (`task-packet.md` + `outcome.md`) |
| `.agents/skills/` | Canonical skills (`creative-os` + simplified starter templates: `art-director`, `motion-director`, `shot-prep`) |
| `.claude/skills/` | Junction mirror of `.agents/skills/` for Claude Code (rebuilt via `.claude/rebuild-skill-links.ps1`) |
| `.agents/hooks.json`, `.claude/hooks/`, `scripts/` | Cross-runtime deterministic PreToolUse & Stop guards |
| `check.ps1` / `check.sh` | Repo integrity verifier (links, skill mirrors, knowledge routing) |

## Customizing Starter Skills

The bundled creative skills (`art-director`, `motion-director`, `shot-prep`) are intentionally **simplified starter templates**. Treat them as a clean baseline and customize their checklists, taste criteria, and domain-specific references to match your own workflow and tools.

## Quick Start

1. Clone or use this repo as a template.
2. Customize `context/goals.md`, `context/preferences.md`, and `context/profile.md`.
3. Run the repo health check:

```powershell
# Windows (PowerShell 5.1+)
powershell -NoProfile -ExecutionPolicy Bypass -File ./check.ps1
```

```bash
# Linux / macOS / WSL
./check.sh
```

4. Open the folder in Claude Code, Codex, Antigravity, Grok Build, ZCode, or Devin — your runtime automatically loads `AGENTS.md` (or `CLAUDE.md`), skills, and guards.

## License

MIT
