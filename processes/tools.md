# Tools & Guardrails

- **Curated directories (`context/`, `memory/`, `knowledge/`, `processes/`):** Protected by runtime hooks (`.claude/settings.json`, `.agents/hooks.json`, `.zcode/config.json`, `.devin/hooks.v1.json`). Never edit silently; always ask for explicit approval first.
- **External actions:** Never publish, send messages, push git remotes, or spend paid API credits without explicit permission covering that action.
- **Repo health check:** Run `powershell -NoProfile -ExecutionPolicy Bypass -File ./check.ps1` (Windows) or `./check.sh` (Linux/macOS/WSL) after changing structure, links, skills, or indexes.
