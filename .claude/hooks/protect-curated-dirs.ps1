# PreToolUse hook - enforces the repo rule from AGENTS.md:
#   "do not write context/, memory/, knowledge/, or processes/ without explicit approval"
# memory/ was missing here until 2026-10-29 although the contract has always listed it.
# Same rule in other runtimes: DSH scripts/dsh-clippy-guard, Antigravity .agents/hooks.json.
#
# Prose in AGENTS.md is advisory; an agent can deprioritise it. This makes it deterministic.
# Decision is "ask", not "deny", because the rule permits these writes *with* approval -
# promoting a lesson into knowledge/ is a legitimate workflow, it just must never be silent.
#
# Known gap: only covers the file-editing tools. A write performed through Bash
# (redirects, Set-Content, mv) is not intercepted.
#
# NOTE: keep this file ASCII-only. Windows PowerShell 5.1 reads .ps1 as ANSI unless
# there is a BOM, so smart dashes and Cyrillic silently corrupt the parse.

$ErrorActionPreference = 'Stop'

$protected = @('knowledge', 'context', 'memory', 'processes')

try {
    $raw = [Console]::In.ReadToEnd()
    if ([string]::IsNullOrWhiteSpace($raw)) { exit 0 }
    $payload = $raw | ConvertFrom-Json
} catch {
    # Unparseable payload: stay out of the way rather than blocking real work.
    exit 0
}

$target = $payload.tool_input.file_path
if ([string]::IsNullOrWhiteSpace($target)) { exit 0 }

$root = if ($env:CLAUDE_PROJECT_DIR) { $env:CLAUDE_PROJECT_DIR } elseif ($env:DEVIN_PROJECT_DIR) { $env:DEVIN_PROJECT_DIR } else { $payload.cwd }
if ([string]::IsNullOrWhiteSpace($root)) { exit 0 }

$targetNorm = ($target -replace '\\', '/')
$rootNorm = ($root -replace '\\', '/').TrimEnd('/')

# Resolve to a repo-relative path so only the TOP-LEVEL curated dirs match.
# workspace/foo/context/notes.md is ordinary working output and must stay unguarded.
if ($targetNorm.StartsWith($rootNorm, [System.StringComparison]::OrdinalIgnoreCase)) {
    $rel = $targetNorm.Substring($rootNorm.Length).TrimStart('/')
} else {
    exit 0
}

$topSegment = ($rel -split '/')[0]
if ($protected -notcontains $topSegment) { exit 0 }

$reason = "AGENTS.md rule: '$topSegment/' is curated context and must not be written " +
          "without the owner's explicit approval. If he approved this edit, confirm and continue. " +
          "If not, stop and ask first - say what you want to add and why it belongs in " +
          "'$topSegment/' rather than workspace/."

$decision = [ordered]@{
    hookSpecificOutput = [ordered]@{
        hookEventName            = 'PreToolUse'
        permissionDecision       = 'ask'
        permissionDecisionReason = $reason
    }
}

$decision | ConvertTo-Json -Depth 5 -Compress
exit 0
