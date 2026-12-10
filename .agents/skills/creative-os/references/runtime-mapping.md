# Runtime mapping

Runtime-specific transport stays thin; repository layers, role boundaries, and project decisions
remain canonical. Model names below describe the current adapters, not Creative OS policy.

## Shared role contract

- **Clippy:** owns the conversation, synthesis, final recommendation, and controlled writes.
- **Scout:** isolated read-only retrieval. Give it a bounded question, explicit sources, and an output
  budget. Require a cited Context Packet; it never chooses the final direction or writes durable state.

Use native session and subagent tools with isolated context unless the transcript is genuinely required.
Do not use shell emulation for delegation or grant write tools to the read-only role.

## Codex

- **Clippy:** the model and reasoning effort selected for the main Codex session.
- **Scout:** repo agent `.codex/agents/scout.toml` on native `gpt-6-luna` (`Luna`), read-only.

## Claude Code

- **Clippy:** the model selected for the main Claude Code session.
- **Scout:** `.claude/agents/scout.md` on the native `haiku` alias (current Haiku), read-only.

## Antigravity

- **Clippy:** the reasoning model selected for the main Antigravity project conversation.
- **Scout:** `.agents/agents/scout.md` on the native `flash` tier (resolves to the current flash model,
  Gemini 3.8 Flash), with read/search tools only.

Antigravity discovers project skills under `.agents/skills/` and custom agents under `.agents/agents/`.
The main project contract remains `AGENTS.md`; do not create a divergent copy of it.

Antigravity hooks live in `.agents/hooks.json` (scripts in `scripts/agy-hooks/`): PreToolUse asks
(`force_ask`) before curated writes through `write_file`/`edit_file`/`replace_file_content`/`run_command`,
and Stop re-enters the loop once while `check.ps1` reports an ERROR. Hook contract verified with
`agy -p` on 2026-10-29: empty stdout means "no opinion", but an empty JSON object `{}` denies the
call — hook scripts must print nothing when they pass.

## Claude Code hooks

`.claude/settings.json` runs `protect-curated-dirs.ps1` (ask before curated writes), `session-scope.ps1`
(warns when one session spans several task folders), and `verify-repo.ps1` (Stop blocks on a failing
`check.ps1`).

## ZCode

- **Clippy:** the model selected for the main ZCode session.
- **Scout:** the native Agent tool with a read-only subagent type (e.g. `Explore`), seeded with the
  body of `.agents/agents/scout.md` plus a bounded question, explicit sources, and an output budget.
  Read-only by prompt contract; returns a cited Context Packet. ZCode has no per-project subagent
  model pinning, so Scout runs on the session model unless a workflow pins one explicitly — say so
  when it matters.
- **Curated-write guard:** `.zcode/config.json` registers PreToolUse hooks that return an `ask`
  decision for writes into `context/`, `memory/`, `knowledge/`, `processes/`, and a Stop hook that
  blocks while `check.ps1` reports an ERROR. The scripts are shared with Claude Code
  (`.claude/hooks/*.ps1`): they are payload/env driven and runtime-neutral, so the rule exists in
  one copy. Config-file hooks need `hooks.enabled: true`; `check.ps1` verifies both the file and
  that flag. Hooks load at session start — after editing the config, restart the session.

ZCode auto-loads the workspace `AGENTS.md` as project instructions and discovers project skills from
`.agents/skills/` and personal skills from the Windows global skill directory natively — no mirror or
junction step. It does not interpret `@path` imports, so the `@context/preferences.md` line at the
end of `AGENTS.md` does not auto-load: read
[context/preferences.md](../../../../context/preferences.md) manually at session start, as the
contract requires of every non-Claude runtime. ZCode's own auto-memory and plugin layers are
machine-local retrieval hints, never a private copy of durable Creative OS memory. One precedence
note: ZCode ranks user-scope skills above workspace skills — the opposite of the contract's
"project skills win" wording. No current name collisions exist; rename instead of relying on
precedence if one appears.

## DeepSeek Harness (DSH)

- **Clippy:** the model selected in the DSH picker for the main desktop session (`agent-default-model`
  in `~/.dsh/settings.yaml` only seeds new sessions).
- **Scout:** a background native `subagent` call with `provider: configured-provider`, `model: provider/fast-model`,
  `reasoning_effort: high` (Gemini 3.8 Flash), seeded with the body of `.agents/agents/scout.md` plus a bounded question, explicit
  sources, and an output budget. Read-only by prompt contract; returns a cited Context Packet. Route
  selection works because the DSH `web` profile enables `subagent-model-selection-settings` with every
  profile chat model allowed; the policy is sampled when a session is created, so sessions opened
  before 2026-10-29 can only use the parent model. If `list_subagent_models` does not offer
  `configured-provider / provider/fast-model`, run Scout on the parent model and say so.
- **Curated-write guard:** local plugin `scripts/dsh-clippy-guard` installed into the `web` profile
  (`plugin_manager install_bundle <repo>\scripts\dsh-clippy-guard`); it turns writes into `context/`,
  `memory/`, `knowledge/`, `processes/` into approval prompts.

DSH auto-loads `AGENTS.md`, `CLAUDE.md`, and the `AGENTS.local.md` overlay from the project root; project
skills come from `.agents/skills/` and personal skills from the configured Windows global skill directory.
Subagents without explicit route fields run on the parent model. DSH does not interpret `@path` imports,
which is why the machine-local `AGENTS.local.md` overlay reminds every session to read
[context/preferences.md](../../../../context/preferences.md). The adapter stays thin: no private copy of
durable memory and no divergent contract.

## Devin (Devin Desktop / Devin CLI)

- **Clippy:** the model selected for the main Devin session.
- **Scout:** `.devin/agents/scout.md` (custom subagent profile, `read`/`grep`/`glob` only), no `model:`
  pin, so it runs on Devin's default subagent model. `.agents/agents/scout.md` is also discovered by
  Devin under the same name; the `.devin/` file carries Devin tool names and is the one meant to win.
  If the profile list shows the Antigravity description instead, fall back to `subagent_explore`
  seeded with the Scout body and say so.
- **Curated-write guard:** `.devin/config.json` `permissions.ask` on `Write(<curated>/**)` for context, memory, knowledge, processes
  raises Devin's native approval prompt for `edit`/`write`; `.devin/hooks.v1.json` PreToolUse on
  `exec` runs `scripts/devin-hooks/pre-tool.mjs` (shared `dsh-clippy-guard` logic) and blocks shell
  writes into those folders, because a Devin hook can approve or block but not ask. Bypass mode
  auto-approves everything, which also disables the `ask` rules; do not use it in this repository.
- **Other hooks** (`.devin/hooks.v1.json`): SessionStart injects `context/preferences.md` (Devin does
  not expand `@path` imports); UserPromptSubmit runs `skill-router.mjs`; PostToolUse runs
  `compact-hint.mjs` and `session-scope.ps1`; Stop runs `verify-repo.ps1`. The scripts are the shared
  `.claude/hooks/` copies; they detect Devin by `DEVIN_PROJECT_DIR` and answer with
  `hookSpecificOutput.additionalContext` instead of Claude's `systemMessage`.
- **Claude import off:** `.devin/config.json` sets `read_config_from.claude: false`. Otherwise Devin
  also loads `.claude/settings.json` hooks (whose `Write|Edit` matchers never match Devin's lowercase
  tool names), the `.claude/skills/` mirror, and the Haiku `.claude/agents/scout.md`.
- **MCP:** user-level `%APPDATA%\devin\mcp_config.json` registers `creative-router`
  (`D:\Tools\mcp\mcp-router\index.js`), the lazy router whose `config.json` is the single list of
  creative servers (Blender, After Effects, Houdini, Unreal, Nuke, Telegram, Cinema 4D, image
  generation, Ableton). Add a server there, not in Devin. Machine paths stay out of Git.

Devin auto-loads `AGENTS.md`, `AGENTS.local.md`, and project skills from `.agents/skills/`, plus personal
skills from `~/.agents/skills/` and `~/.codex/skills/`. The machine-local `AGENTS.local.md` overlay is
DSH-specific; Devin follows this section instead. Hooks and agent profiles load at session start:
after editing `.devin/`, start a new session.

## Invariant

Changing a provider or model updates this mapping and its thin adapter, not the Creative OS workflow.
No runtime gets a private copy of durable creative memory. Clippy synthesizes; the owner makes the final choice.
