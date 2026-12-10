<#
    rebuild-skill-links.ps1 - recreate the .claude/skills/ mirror after a fresh clone.

        powershell -NoProfile -ExecutionPolicy Bypass -File .claude\rebuild-skill-links.ps1

    Skills live in .agents/skills/ so every agent sees them; Claude Code only loads
    .claude/skills/. This mirrors the names listed in .claude/skills-mirror.txt across
    as directory junctions, so there is one copy on disk and one copy in git.

    Junctions, not symlinks: `ln -s` in Git Bash on Windows silently COPIES the folder
    instead of linking it (MSYS_NO_PATHCONV / winsymlinks), which is how two skills once
    ended up existing only inside a gitignored directory. New-Item -ItemType Junction
    needs no admin rights and no Developer Mode. check.ps1 fails if a mirror entry is a
    plain directory again.

    Idempotent: existing correct junctions are left alone. Pass -Force to replace a
    plain directory sitting in a mirror slot (it is a copy; the real content is in
    .agents/skills/ - but check the diff first if you edited it in place).

    The list works in both directions: a junction in .claude/skills/ whose name is no
    longer in skills-mirror.txt is removed, so dropping a skill from Claude Code is a
    one-line edit plus a rerun. Only junctions are removed - a plain directory is left
    alone and reported, because it may be the only copy of something (check.ps1 fails
    on it separately). The skill itself always stays in .agents/skills/ and in git.

    NOTE: keep this file ASCII-only. Windows PowerShell 5.1 reads .ps1 as ANSI unless
    there is a BOM, so smart dashes and Cyrillic silently corrupt the parse.
#>

[CmdletBinding()]
param([switch]$Force)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$src = Join-Path $repo '.agents\skills'
$dst = Join-Path $repo '.claude\skills'
$listPath = Join-Path $PSScriptRoot 'skills-mirror.txt'

if (-not (Test-Path $listPath)) { throw "missing skill list: $listPath" }
if (-not (Test-Path $src))      { throw "missing skill source: $src" }
if (-not (Test-Path $dst))      { New-Item -ItemType Directory -Path $dst | Out-Null }

$names = Get-Content $listPath |
         ForEach-Object { $_.Trim() } |
         Where-Object { $_ -ne '' -and -not $_.StartsWith('#') }

$made = 0; $kept = 0; $failed = 0

function Resolve-LinkTarget([string]$rawTarget, [string]$linkParent) {
    if ([string]::IsNullOrWhiteSpace($rawTarget)) { return $null }
    $target = $rawTarget.Trim()
    # Windows PowerShell 5.1 can expose a junction target with a Global\ provider prefix.
    $target = $target -replace '^(?:Global\\)+(?=[A-Za-z]:[\\/])', ''
    if (-not [IO.Path]::IsPathRooted($target)) { $target = Join-Path $linkParent $target }
    try { return [IO.Path]::GetFullPath($target).TrimEnd('\', '/') } catch { return $null }
}

foreach ($name in $names) {
    $target = Join-Path $src $name
    $link = Join-Path $dst $name

    if (-not (Test-Path $target)) {
        Write-Host "SKIP  $name - no such skill in .agents/skills/" -ForegroundColor Red
        $failed++
        continue
    }

    if (Test-Path $link) {
        $item = Get-Item $link -Force
        if ($item.LinkType -eq 'Junction' -or $item.LinkType -eq 'SymbolicLink') {
            $rawTarget = [string]@($item.Target)[0]
            $actual = Resolve-LinkTarget $rawTarget $item.Parent.FullName
            $expected = [IO.Path]::GetFullPath($target).TrimEnd('\', '/')
            if ($actual -and $actual -ieq $expected) {
                $kept++
            } else {
                Write-Host "SKIP  $name - wrong link target: $rawTarget; inspect and unlink it before rebuilding" -ForegroundColor Red
                $failed++
            }
            continue
        }
        if (-not $Force) {
            Write-Host "SKIP  $name - a plain directory is in the way; rerun with -Force to replace it" -ForegroundColor Yellow
            $failed++
            continue
        }
        Remove-Item $link -Recurse -Force
    }

    New-Item -ItemType Junction -Path $link -Target $target | Out-Null
    Write-Host "link  $name"
    $made++
}

$removed = 0
foreach ($item in (Get-ChildItem $dst -Force -ErrorAction SilentlyContinue)) {
    if ($names -contains $item.Name) { continue }
    if ($item.LinkType -eq 'Junction' -or $item.LinkType -eq 'SymbolicLink') {
        Remove-Item $item.FullName -Force -Recurse
        Write-Host "unlink $($item.Name) - not in skills-mirror.txt" -ForegroundColor DarkGray
        $removed++
    } else {
        Write-Host "LEFT  $($item.Name) - not in the list and not a junction; inspect it by hand" -ForegroundColor Yellow
        $failed++
    }
}

Write-Host ""
Write-Host "$made created, $kept already linked, $removed unlinked, $failed skipped"
if ($failed -gt 0) { exit 1 }
exit 0
