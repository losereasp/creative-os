# PreToolUse hook - notices when one session starts spanning several task folders.
#
# AGENTS.md ("How I spend context") says one task per session. That rule is prose, and the
# session log of 2026-07-26 shows what prose is worth: one session ran session-registry repair,
# a course promotion, a portfolio inventory, an Upwork diagnosis, a voice calibration and a
# transcription job. This hook cannot stop that - nothing can decide from a file path that a
# topic changed - but it can count distinct workspace/<slug>/ folders written in one session
# and say so out loud once the count stops looking like one task.
#
# It never blocks. A warning that blocks would be worse than the drift it reports: the fix
# (/clear and a fresh prompt) is the owner's call, not the hook's.
#
# State lives in TEMP, keyed by session_id, and dies with the machine. Nothing here is repo data.
#
# NOTE: keep this file ASCII-only. Windows PowerShell 5.1 reads .ps1 as ANSI unless there is a
# BOM, so smart dashes and Cyrillic silently corrupt the parse.

$ErrorActionPreference = 'Stop'

$WARN_AT = 3      # distinct task folders that stop looking like one task
$REPEAT  = 3      # remind again after this many more

try {
    $raw = [Console]::In.ReadToEnd()
    if ([string]::IsNullOrWhiteSpace($raw)) { exit 0 }
    $payload = $raw | ConvertFrom-Json
} catch {
    exit 0
}

try {
    $target = $payload.tool_input.file_path
    $session = $payload.session_id
    if ([string]::IsNullOrWhiteSpace($target)) { exit 0 }
    if ([string]::IsNullOrWhiteSpace($session)) { exit 0 }

    $root = if ($env:CLAUDE_PROJECT_DIR) { $env:CLAUDE_PROJECT_DIR } elseif ($env:DEVIN_PROJECT_DIR) { $env:DEVIN_PROJECT_DIR } else { $payload.cwd }
    if ([string]::IsNullOrWhiteSpace($root)) { exit 0 }

    $targetNorm = ($target -replace '\\', '/')
    $rootNorm = ($root -replace '\\', '/').TrimEnd('/')
    if (-not $targetNorm.StartsWith($rootNorm, [System.StringComparison]::OrdinalIgnoreCase)) { exit 0 }

    $rel = $targetNorm.Substring($rootNorm.Length).TrimStart('/')
    $parts = $rel -split '/'
    # Only workspace/<slug>/... counts. _archive is bookkeeping, not a task.
    if ($parts.Length -lt 3) { exit 0 }
    if ($parts[0] -ne 'workspace') { exit 0 }
    $slug = $parts[1]
    if ($slug -eq '_archive') { exit 0 }

    $dir = Join-Path $env:TEMP 'clippy-session-scope'
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    $state = Join-Path $dir ("$session.txt")

    $seen = @()
    $warnedAt = 0
    if (Test-Path $state) {
        foreach ($line in (Get-Content $state -ErrorAction SilentlyContinue)) {
            if ($line -like 'warned=*') { $warnedAt = [int]($line -replace 'warned=', '') }
            elseif (-not [string]::IsNullOrWhiteSpace($line)) { $seen += $line }
        }
    }

    if ($seen -notcontains $slug) { $seen += $slug }
    $count = $seen.Count

    if ($count -lt $WARN_AT -or $count -lt ($warnedAt + $REPEAT)) {
        Set-Content -Path $state -Value (@("warned=$warnedAt") + $seen) -Encoding UTF8
        exit 0
    }

    Set-Content -Path $state -Value (@("warned=$count") + $seen) -Encoding UTF8

    $list = ($seen -join ', ')
    $msg = "Kitchen-sink check: this session has now written into $count task folders - $list. " +
           "AGENTS.md asks for one task per session; a session carrying several finished tasks " +
           "is slower and dumber than a fresh one with a good prompt. If the current task is " +
           "done, say so and start a clean session (/clear) instead of continuing here."

    # Devin (DEVIN_PROJECT_DIR set) has no systemMessage field; it takes additionalContext.
    if ($env:DEVIN_PROJECT_DIR) {
        $evt = if ($payload.hook_event_name) { $payload.hook_event_name } else { 'PostToolUse' }
        ([ordered]@{ hookSpecificOutput = [ordered]@{ hookEventName = $evt; additionalContext = $msg } } |
            ConvertTo-Json -Depth 4 -Compress)
    } else {
        ([ordered]@{ systemMessage = $msg } | ConvertTo-Json -Depth 3 -Compress)
    }
    exit 0
} catch {
    exit 0
}
