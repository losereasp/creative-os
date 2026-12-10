# Intent gate — <short operation name>

> **Project:** <project or `none`>  
> **Date:** YYYY-MM-DD  
> **Actor:** <Clippy or a bounded implementation subagent>  
> **Gate:** proposed / approved / revised / stopped

## Intended change

<One sentence describing the change and why it is needed.>

## Files, tools, and commands

- **Read:** <files or sources>
- **Change:** <explicit files or modules>
- **Run:** <commands, if any>
- **External actions:** <none, or name the action and authorization>

## Invariants to preserve

- <locked behavior, source of truth, unrelated dirty work, or forbidden directory>

## Verification after the change

- <test, build, render, diff, log, or review>

## Stop / ask conditions

- Stop if the change requires files outside the assigned scope.
- Ask before reopening a lock, widening the task, or touching curated or external state.
- Stop and report if verification fails or evidence is unavailable.

## Gate result

- **Decision:** approved / revised / stopped
- **Reason:** <one sentence>
- **Next action:** <single bounded action>
