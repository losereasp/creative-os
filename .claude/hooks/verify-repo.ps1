# Stop hook - runs check.ps1 and refuses to end the turn while the repo is broken.
#
# AGENTS.md duty 6 says to run check.ps1 after touching structure, links or workspace
# folders. That rule is prose, and prose is advisory - an agent can decide the turn was
# "small enough" and skip it. This makes it deterministic: the turn does not end while
# check.ps1 reports an ERROR.
#
# Only ERROR blocks. WARN lines are judgement calls for the owner (check.ps1 header), and
# blocking on a judgement call would train everyone to ignore the hook.
#
# Loop safety: on the second consecutive stop (stop_hook_active) the hook stops blocking
# and surfaces a visible warning instead. Claude Code also overrides a Stop hook after
# 8 consecutive blocks, but relying on that means 8 wasted turns.
#
# If anything here fails - missing check.ps1, unparseable payload, PowerShell throwing -
# the hook exits 0. A broken guard must not become a broken session.
#
# NOTE: keep this file ASCII-only. Windows PowerShell 5.1 reads .ps1 as ANSI unless
# there is a BOM, so smart dashes and Cyrillic silently corrupt the parse.

$payload = $null
try {
    $raw = [Console]::In.ReadToEnd()
    if (-not [string]::IsNullOrWhiteSpace($raw)) { $payload = $raw | ConvertFrom-Json }
} catch {
    exit 0
}

$root = if ($env:CLAUDE_PROJECT_DIR) {
    $env:CLAUDE_PROJECT_DIR
} elseif ($env:DEVIN_PROJECT_DIR) {
    $env:DEVIN_PROJECT_DIR
} elseif ($payload -and $payload.cwd) {
    $payload.cwd
} else {
    Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
}

$check = Join-Path $root 'check.ps1'
if (-not (Test-Path $check)) { exit 0 }

try {
    $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $check
    $code = $LASTEXITCODE
} catch {
    exit 0
}

if ($code -eq 0) { exit 0 }

$errs = @($output | Where-Object { $_ -match '^ERROR ' })
if ($errs.Count -eq 0) { exit 0 }   # non-zero exit with no ERROR line: not ours to interpret

$detail = ($errs -join "`n")

# Second stop in a row: stop blocking, but do not let it pass silently.
if ($payload -and $payload.stop_hook_active) {
    $msg = "check.ps1 is STILL failing - the repo is being left broken:`n$detail"
    ([ordered]@{ systemMessage = $msg } | ConvertTo-Json -Depth 3 -Compress)
    exit 0
}

$reason = "check.ps1 exits 1 - the repo is in a broken state and AGENTS.md requires it " +
          "to pass before work counts as done:`n$detail`n`n" +
          "Fix the cause of each ERROR (do not weaken check.ps1 to silence it), then run:`n" +
          "  powershell -NoProfile -ExecutionPolicy Bypass -File ./check.ps1`n" +
          "If an ERROR is pre-existing and outside this task, say so to the owner instead of fixing it blind."

([ordered]@{ decision = 'block'; reason = $reason } | ConvertTo-Json -Depth 3 -Compress)
exit 0
