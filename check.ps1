<#
    check.ps1 - repo health check for the Clippy context repo.

    This is the pass/fail signal the repo was missing. Run it after any session that
    touched structure, links, or workspace folders:

        powershell -NoProfile -ExecutionPolicy Bypass -File ./check.ps1

    Exit 0 = clean. Exit 1 = at least one ERROR. WARN lines never fail the run;
    they are judgement calls for the owner, not defects.

    NOTE: keep this file ASCII-only. Windows PowerShell 5.1 reads .ps1 as ANSI unless
    there is a BOM, so smart dashes and Cyrillic silently corrupt the parse.
#>

$ErrorActionPreference = 'Stop'
$repo = $PSScriptRoot
$errors = New-Object System.Collections.Generic.List[string]
$warns  = New-Object System.Collections.Generic.List[string]

function Add-Error([string]$m) { $script:errors.Add($m) }
function Add-Warn([string]$m)  { $script:warns.Add($m) }

# ---------------------------------------------------------------- 1. rule sources
# CLAUDE.md must stay a pointer at AGENTS.md. If someone pastes content back into it,
# the two files start drifting again - which is exactly the bug this repo already had.
$claudeMd = Join-Path $repo 'CLAUDE.md'
if (-not (Test-Path $claudeMd)) {
    Add-Error "CLAUDE.md is missing."
} else {
    $claudeText = Get-Content $claudeMd -Raw
    if ($claudeText -notmatch '@AGENTS\.md') {
        Add-Error "CLAUDE.md no longer imports @AGENTS.md - the rules have drifted apart again."
    }
    $bodyLines = ($claudeText -split "`n" | Where-Object { $_.Trim() -ne '' }).Count
    if ($bodyLines -gt 20) {
        Add-Warn "CLAUDE.md has grown to $bodyLines non-empty lines; it should stay a thin pointer."
    }
}
if (-not (Test-Path (Join-Path $repo 'AGENTS.md'))) {
    Add-Error "AGENTS.md is missing - it holds the actual operating rules."
}

# ---------------------------------------------------------------- 2. markdown links
# Curated docs cross-reference each other heavily. A rename silently rots every link
# pointing at the old name, and nothing surfaces it until an agent follows a dead path.
$scanRoots = @('.', 'context', 'processes', 'knowledge', 'memory', '.agents/skills')
$mdFiles = New-Object System.Collections.Generic.List[System.IO.FileInfo]

foreach ($sr in $scanRoots) {
    $full = Join-Path $repo $sr
    if (-not (Test-Path $full)) { continue }
    if ($sr -eq '.') {
        Get-ChildItem -Path $full -Filter '*.md' -File | ForEach-Object { $mdFiles.Add($_) }
    } else {
        Get-ChildItem -Path $full -Filter '*.md' -File -Recurse | ForEach-Object { $mdFiles.Add($_) }
    }
}

# Active task documents only; archived history and generated scratch are not live contracts.
$workspaceRoot = Join-Path $repo 'workspace'
if (Test-Path $workspaceRoot) {
    Get-ChildItem -Path $workspaceRoot -Filter '*.md' -File | ForEach-Object { $mdFiles.Add($_) }
    foreach ($task in Get-ChildItem -Path $workspaceRoot -Directory) {
        if ($task.Name -notmatch '^\d{4}-\d{2}-\d{2}_') { continue }
        Get-ChildItem -Path $task.FullName -Filter '*.md' -File -Recurse |
            Where-Object { $_.FullName -notmatch '\\(graphify-out|_scratch|node_modules)\\' } |
            ForEach-Object { $mdFiles.Add($_) }
    }
}

$linkCount = 0
foreach ($f in $mdFiles) {
    $text = Get-Content $f.FullName -Raw
    if (-not $text) { continue }
    foreach ($m in [regex]::Matches($text, '\]\(([^)\s]+)\)')) {
        $target = $m.Groups[1].Value
        # CommonMark angle-bracket form: [label](<target with spaces>) — strip the wrapping
        $target = $target -replace '^<', '' -replace '>$', ''
        if ($target -match '^(https?:|mailto:|tel:|#)') { continue }
        if ($target -match '^[A-Za-z]:[\\/]') { continue }   # absolute local path, out of scope

        # Strip our own ":line" reference convention and any #anchor
        $clean = $target -replace '#.*$', ''
        $clean = $clean -replace ':\d+$', ''
        if ([string]::IsNullOrWhiteSpace($clean)) { continue }

        $linkCount++
        $resolved = Join-Path $f.DirectoryName ($clean -replace '/', '\')
        if (-not (Test-Path $resolved)) {
            $rel = $f.FullName.Substring($repo.Length).TrimStart('\')
            Add-Error "Dead link in ${rel}: $target"
        }
    }
}

# ---------------------------------------------------------------- 3. workspace registry and declared reports
# Additive validation only. Legacy folders may remain unregistered; they warn but do not fail.
$workspaceRoot = Join-Path $repo 'workspace'
$registryPath = Join-Path $workspaceRoot 'registry.json'
if (Test-Path $registryPath) {
    $registry = $null
    try {
        $registry = Get-Content $registryPath -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        Add-Error "workspace/registry.json is not valid JSON: $($_.Exception.Message)"
    }
    if ($registry) {
        if ($registry.schemaVersion -ne 1) { Add-Error "workspace/registry.json must use schemaVersion 1." }
        if ($null -eq $registry.entries -or -not ($registry.entries -is [System.Collections.IEnumerable])) {
            Add-Error "workspace/registry.json must contain an entries array."
        } else {
            $registryIds = @{}
            $registryPaths = @{}
            foreach ($entry in @($registry.entries)) {
                $entryId = [string]$entry.id
                $entryPath = [string]$entry.path
                if ([string]::IsNullOrWhiteSpace($entryId)) { Add-Error "Workspace registry entry is missing id."; continue }
                if ($registryIds.ContainsKey($entryId)) { Add-Error "Duplicate workspace registry id: $entryId" } else { $registryIds[$entryId] = $true }
                if ([string]::IsNullOrWhiteSpace($entryPath)) { Add-Error "${entryId}: workspace registry entry is missing path."; continue }
                if ($registryPaths.ContainsKey($entryPath)) { Add-Error "Duplicate workspace registry path: $entryPath" } else { $registryPaths[$entryPath] = $true }
                if ($entryPath -notmatch '^workspace/(?:\d{4}-\d{2}-\d{2}_.+|_archive/\d{4}-\d{2}-\d{2}_.+)$') {
                    Add-Error "${entryId}: non-canonical workspace path: $entryPath"; continue
                }
                $status = [string]$entry.status
                if ($status -and @('active','paused','done','blocked','archived') -notcontains $status) { Add-Error "${entryId}: invalid workspace status '$status'." }
                if ($entry.updated -and ([string]$entry.updated -notmatch '^\d{4}-\d{2}-\d{2}$')) { Add-Error "${entryId}: updated must be YYYY-MM-DD." }
                if ($entryPath -match '^workspace/_archive/' -and $status -ne 'archived') { Add-Warn "${entryId}: archived path should use status archived." }
                if ($entryPath -notmatch '^workspace/_archive/' -and $status -eq 'archived') { Add-Warn "${entryId}: archived status points to a live path." }
                $entryFull = Join-Path $repo ($entryPath -replace '/', '\')
                if (-not (Test-Path $entryFull -PathType Container)) { Add-Error "${entryId}: registry path is missing: $entryPath"; continue }
                if ($entry.files) {
                    foreach ($field in @('handoff','report','artBible','checkpoint')) {
                        $declared = [string]$entry.files.$field
                        if ([string]::IsNullOrWhiteSpace($declared)) { continue }
                        if ($declared -match '^[A-Za-z]:[\\/]|^[/\\]|(^|/)\.\.(?:/|$)') { Add-Error "${entryId}: files.$field escapes the project: $declared"; continue }
                        $declaredFull = [IO.Path]::GetFullPath((Join-Path $entryFull ($declared -replace '/', '\')))
                        $entryRoot = [IO.Path]::GetFullPath($entryFull).TrimEnd('\') + '\'
                        if (-not $declaredFull.StartsWith($entryRoot, [StringComparison]::OrdinalIgnoreCase)) { Add-Error "${entryId}: files.$field escapes the project: $declared"; continue }
                        if (-not (Test-Path $declaredFull -PathType Leaf)) { Add-Error "${entryId}: declared files.$field is missing: $declared" }
                        if ($field -eq 'report' -and (Test-Path $declaredFull -PathType Leaf)) {
                            $html = Get-Content $declaredFull -Raw -Encoding UTF8
                            foreach ($asset in [regex]::Matches($html, '(?i)\b(?:src|href)\s*=\s*["'']([^"'']+)["'']')) {
                                $target = $asset.Groups[1].Value
                                if ($target -match '^(?:https?:|mailto:|data:|blob:|#)' -or $target -match '^[A-Za-z]:[\\/]|^[/\\]') { continue }
                                $cleanTarget = ($target -split '[?#]')[0]
                                if ([string]::IsNullOrWhiteSpace($cleanTarget)) { continue }
                                $assetFull = [IO.Path]::GetFullPath((Join-Path (Split-Path $declaredFull -Parent) ($cleanTarget -replace '/', '\')))
                                $entryRoot = [IO.Path]::GetFullPath($entryFull).TrimEnd('\') + '\'
                                if (-not $assetFull.StartsWith($entryRoot, [StringComparison]::OrdinalIgnoreCase)) { Add-Error "${entryId}: report asset escapes project: $target"; continue }
                                if (-not (Test-Path $assetFull -PathType Leaf)) { Add-Error "${entryId}: missing report asset $target" }
                            }
                        }
                    }
                }
            }
            if (Test-Path $workspaceRoot) {
                foreach ($legacy in Get-ChildItem -Path $workspaceRoot -Directory -Force | Where-Object { $_.Name -match '^\d{4}-\d{2}-\d{2}_' }) {
                    $legacyPath = "workspace/$($legacy.Name)"
                    if (-not $registryPaths.ContainsKey($legacyPath)) { Add-Warn "Legacy workspace folder is not registered: $legacyPath" }
                }
            }
        }
    }
}

# ---------------------------------------------------------------- 4. graphify corpus
# The corpus is symlinks into workspace/. When a workspace folder is archived or
# deleted, its link dangles and graphify silently indexes nothing.
$corpus = Join-Path $repo 'graphify-corpus'
if (Test-Path $corpus) {
    foreach ($entry in Get-ChildItem -Path $corpus -Force) {
        $item = Get-Item $entry.FullName -Force
        if ($item.LinkType) {
            $tgt = @($item.Target)[0]
            if (-not $tgt) {
                Add-Error "graphify-corpus/$($entry.Name) is a link with no resolvable target."
            } elseif (-not (Test-Path $tgt)) {
                Add-Error "graphify-corpus/$($entry.Name) points at a missing path: $tgt"
            } elseif (-not (Get-ChildItem -Path $tgt -Force | Select-Object -First 1)) {
                Add-Warn "graphify-corpus/$($entry.Name) points at an empty folder: $tgt"
            }
        }
    }
}

# ---------------------------------------------------------------- 4. workspace hygiene
# processes/workspace-hygiene.md: top level = live only, each folder named YYYY-MM-DD_slug.
$ws = Join-Path $repo 'workspace'
$staleDays = 30
# Not task folders: the archive, and generated output that gets regenerated on demand.
# Warning about these trains you to ignore warnings, which defeats the point of the check.
$notTaskFolders = @('_archive', 'graphify-out', '_templates')
$noReadme = New-Object System.Collections.Generic.List[string]
if (Test-Path $ws) {
    foreach ($d in Get-ChildItem -Path $ws -Directory) {
        if ($notTaskFolders -contains $d.Name) { continue }
        if ($d.Name -notmatch '^\d{4}-\d{2}-\d{2}_') {
            Add-Warn "workspace/$($d.Name) does not follow YYYY-MM-DD_slug naming."
            continue
        }
        # graphify-out/ is regenerated in bulk across every folder, which resets its mtime and
        # makes even a long-dead task look touched today. Judge age by real work only, or the
        # staleness warning below can never fire.
        $newest = Get-ChildItem -Path $d.FullName -Recurse -File -Force -ErrorAction SilentlyContinue |
                  Where-Object { $_.FullName -notmatch '\\graphify-out\\' } |
                  Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($newest) {
            $age = [int]((Get-Date) - $newest.LastWriteTime).TotalDays
            $readmePath = Join-Path $d.FullName 'README.md'
            $isPaused = $false
            if (Test-Path $readmePath) {
                $isPaused = (Get-Content $readmePath -Raw -Encoding UTF8) -match '(?im)\bpaused\b'
            }
            if ($age -gt $staleDays -and -not $isPaused) {
                Add-Warn "workspace/$($d.Name) untouched for $age days - archive candidate."
            } elseif (-not (Test-Path $readmePath)) {
                # Only live folders. A stale one is already flagged for archiving, and asking
                # it for a README as well is the kind of double-warning nobody reads.
                $noReadme.Add($d.Name)
            }
        } else {
            Add-Warn "workspace/$($d.Name) is empty."
        }
    }
}
# Aggregated on purpose: one line about twelve folders is a signal, twelve lines is wallpaper.
if ($noReadme.Count -gt 0) {
    Add-Warn "$($noReadme.Count) live workspace folder(s) have no README.md, so what the task was has to be re-derived: $($noReadme -join ', ')"
}

# ---------------------------------------------------------------- 5. skill mirror
# .claude/skills/ must be junctions into .agents/skills/, per .claude/skills-mirror.txt.
# The failure this catches: `ln -s` in Git Bash on Windows silently COPIES instead of
# linking. Since .claude/skills/ is gitignored, a copied skill lives nowhere else - two
# skills were once committed only to a branch that never merged, so the only copy on disk
# sat in an ignored directory. Everything kept working locally, which is what made it a
# trap. A plain directory here is an ERROR, not a warning.
$mirrorList = Join-Path $repo '.claude\skills-mirror.txt'
$skillSrc = Join-Path $repo '.agents\skills'
$skillDst = Join-Path $repo '.claude\skills'

function Resolve-LinkTarget([string]$rawTarget, [string]$linkParent) {
    if ([string]::IsNullOrWhiteSpace($rawTarget)) { return $null }
    $target = $rawTarget.Trim()
    # Windows PowerShell 5.1 can expose a junction target with a Global\ provider prefix.
    $target = $target -replace '^(?:Global\\)+(?=[A-Za-z]:[\\/])', ''
    if (-not [IO.Path]::IsPathRooted($target)) { $target = Join-Path $linkParent $target }
    try { return [IO.Path]::GetFullPath($target).TrimEnd('\', '/') } catch { return $null }
}

if (-not (Test-Path $mirrorList)) {
    Add-Error ".claude/skills-mirror.txt is missing - the skill mirror has no source of truth."
} elseif (-not (Test-Path $skillDst)) {
    Add-Error ".claude/skills/ is missing - run .claude\rebuild-skill-links.ps1"
} else {
    $wanted = Get-Content $mirrorList |
              ForEach-Object { $_.Trim() } |
              Where-Object { $_ -ne '' -and -not $_.StartsWith('#') }

    foreach ($name in $wanted) {
        if (-not (Test-Path (Join-Path $skillSrc $name))) {
            Add-Error "skills-mirror.txt lists '$name' but .agents/skills/$name does not exist."
            continue
        }
        $link = Join-Path $skillDst $name
        if (-not (Test-Path $link)) {
            Add-Error "skill '$name' is not mirrored into .claude/skills/ - run .claude\rebuild-skill-links.ps1"
            continue
        }
        $item = Get-Item $link -Force
        if ($item.LinkType -notin @('Junction', 'SymbolicLink')) {
            Add-Error ".claude/skills/$name is a plain directory, not a junction - inspect it before rebuilding."
        } else {
            $rawTarget = [string]@($item.Target)[0]
            $actualTarget = Resolve-LinkTarget $rawTarget $item.Parent.FullName
            $expectedTarget = [IO.Path]::GetFullPath((Join-Path $skillSrc $name)).TrimEnd('\', '/')
            if (-not $actualTarget -or $actualTarget -ine $expectedTarget) {
                Add-Error "skill '$name' points at the wrong target: $rawTarget (expected $expectedTarget)"
            }
        }
    }

    # Anything present in the mirror but not listed is either a stale link or a skill that
    # exists nowhere else in git. Both matter, because this directory is gitignored.
    foreach ($d in Get-ChildItem -Path $skillDst -Directory -Force) {
        if ($wanted -contains $d.Name) { continue }
        $item = Get-Item $d.FullName -Force
        if ($item.LinkType) {
            Add-Warn ".claude/skills/$($d.Name) is a junction not listed in skills-mirror.txt."
        } else {
            Add-Error ".claude/skills/$($d.Name) is an unlisted plain directory - gitignored, so this is the only copy. Move it to .agents/skills/ and list it in skills-mirror.txt."
        }
    }
}

# ---------------------------------------------------------------- 6. context economy
# A knowledge/ file big enough to swallow the context window when read whole is a liability,
# not an asset: one Read of a 180 KB Russian-prose file costs tens of thousands of tokens,
# and everything the session does afterwards is worse for it. AGENTS.md tells agents to read
# these by section, but prose only mitigates - splitting the file is the actual fix.
$maxKnowledgeKb = 40
$knowledgeDir = Join-Path $repo 'knowledge'
if (Test-Path $knowledgeDir) {
    foreach ($f in Get-ChildItem -Path $knowledgeDir -Filter '*.md' -File -Recurse) {
        $kb = [int][math]::Round($f.Length / 1KB)
        if ($kb -gt $maxKnowledgeKb) {
            $rel = ($f.FullName.Substring($repo.Length).TrimStart('\')) -replace '\\', '/'
            Add-Warn "$rel is $kb KB (limit $maxKnowledgeKb) - too big to read whole; split it with ./split-conspect.ps1 into a folder with an index."
        }
    }
}

# ---------------------------------------------------------------- 7. memory index
# AGENTS.md makes memory/MEMORY.md the index for memory/. A file the index does not point at
# is invisible: no session loads it, and the fact it holds gets re-derived from scratch. Same
# failure class as the stranded skill above - it exists, everything looks fine, nothing uses
# it - so it is an ERROR. The reverse direction (index entry -> missing file) is already
# covered by the dead-link check in section 2.
$memDir = Join-Path $repo 'memory'
$memIndex = Join-Path $memDir 'MEMORY.md'
if (Test-Path $memDir) {
    if (-not (Test-Path $memIndex)) {
        Add-Error "memory/MEMORY.md is missing - memory/ has no index, so none of it gets loaded."
    } else {
        $indexText = Get-Content $memIndex -Raw
        foreach ($f in Get-ChildItem -Path $memDir -Filter '*.md' -File) {
            if ($f.Name -eq 'MEMORY.md') { continue }
            if ($indexText -notmatch [regex]::Escape($f.Name)) {
                Add-Error "memory/$($f.Name) is not listed in memory/MEMORY.md - the index is how it gets found, so nothing will ever read it."
            }
        }
    }
}

# ---------------------------------------------------------------- 8. conspect indexes
# A split conspect is a folder whose index.md is the only entry point: AGENTS.md and every
# inbound link point at the index, not at the chapters. A chapter the index does not link is
# therefore invisible - same failure as an unlisted memory file. This is the likely way a
# future lesson gets added to a running course and then quietly lost, so it is an ERROR.
if (Test-Path $knowledgeDir) {
    foreach ($d in Get-ChildItem -Path $knowledgeDir -Directory) {
        $idx = Join-Path $d.FullName 'index.md'
        if (-not (Test-Path $idx)) {
            Add-Error "knowledge/$($d.Name)/ has no index.md - a conspect folder needs exactly one entry point."
            continue
        }
        $idxText = Get-Content $idx -Raw
        foreach ($f in Get-ChildItem -Path $d.FullName -Filter '*.md' -File) {
            if ($f.Name -eq 'index.md') { continue }
            if ($idxText -notmatch [regex]::Escape($f.Name)) {
                Add-Error "knowledge/$($d.Name)/$($f.Name) is not linked from its index.md - nothing will ever find it."
            }
        }
    }
}

# ---------------------------------------------------------------- 9. git structure and binary policy
# Gitlinks without .gitmodules cannot be cloned correctly. Heavy production media stays local;
# lightweight still previews may be tracked, with a review warning above 5 MiB.
$tracked = @(& git -c core.fsmonitor=false -c core.quotepath=false -C $repo ls-files)
if ($LASTEXITCODE -ne 0) {
    Add-Error "git ls-files failed; repository tracking checks could not run."
    $tracked = @()
}

$stagedEntries = @(& git -c core.fsmonitor=false -c core.quotepath=false -C $repo ls-files --stage)
if ($LASTEXITCODE -eq 0) {
    $gitlinks = @($stagedEntries | Where-Object { $_ -match '^160000\s' })
    if ($gitlinks.Count -gt 0 -and -not (Test-Path (Join-Path $repo '.gitmodules'))) {
        Add-Error "Git submodule entry exists but .gitmodules is missing."
    }
}

$forbiddenMedia = @('.mov', '.mp4', '.wav', '.rar', '.aep')
$trackedForbidden = @($tracked | Where-Object {
    $forbiddenMedia -contains [System.IO.Path]::GetExtension($_).ToLowerInvariant()
})
foreach ($path in $trackedForbidden) {
    Add-Error "Tracked heavy production media is forbidden: $path"
}

$imageExtensions = @('.png', '.jpg', '.jpeg', '.webp', '.tif', '.tiff', '.exr', '.hdr')
foreach ($path in $tracked) {
    if ($imageExtensions -notcontains [System.IO.Path]::GetExtension($path).ToLowerInvariant()) { continue }
    $full = Join-Path $repo ($path -replace '/', '\')
    if (-not (Test-Path $full)) { continue }
    $bytes = (Get-Item $full).Length
    if ($bytes -gt 5MB) {
        $mib = [math]::Round($bytes / 1MB, 2)
        Add-Warn "Tracked image is $mib MiB (review threshold 5 MiB): $path"
    }
}

$objectDir = Join-Path $repo '.git\objects'
if (Test-Path $objectDir) {
    $garbageBytes = (Get-ChildItem -Path $objectDir -Recurse -File -Force -ErrorAction SilentlyContinue |
                     Where-Object { $_.Name -like 'tmp_obj_*' } |
                     Measure-Object -Property Length -Sum).Sum
    if (-not $garbageBytes) { $garbageBytes = 0 }
    if ($garbageBytes -gt 50MB) {
        $garbageMib = [math]::Round($garbageBytes / 1MB, 2)
        Add-Warn "Git temporary-object garbage is $garbageMib MiB (review threshold 50 MiB); run normal git maintenance."
    }
}

# ---------------------------------------------------------------- 10. stale checkout paths
# The repository lived at D:\clippy until 2026-10; it now lives elsewhere and may move again.
# An absolute path to the old drive-root checkout in a live contract silently sends agents (and
# copy-paste commands for the owner) to an empty folder. Workspace task files and the archive are
# history and are not scanned. D:\clippy-media is a different folder and does not match.
$stalePathPattern = '(?i)(?:\b[A-Z]:[\\/]|/mnt/[a-z]/|//[A-Z]/)clippy(?![\w-])'
$liveTextExtensions = @('.md', '.txt', '.ps1', '.py', '.js', '.mjs', '.json', '.yaml', '.yml', '.toml', '.sh')
$liveFiles = New-Object System.Collections.Generic.List[System.IO.FileInfo]
Get-ChildItem -Path $repo -File | Where-Object { $liveTextExtensions -contains $_.Extension.ToLowerInvariant() -and $_.Name -ne 'check.ps1' } | ForEach-Object { $liveFiles.Add($_) }
foreach ($sr in @('context', 'memory', 'knowledge', 'processes', '.agents', '.codex', 'scripts')) {
    $full = Join-Path $repo $sr
    if (-not (Test-Path $full)) { continue }
    Get-ChildItem -Path $full -Recurse -File -Force |
        Where-Object { $liveTextExtensions -contains $_.Extension.ToLowerInvariant() -and $_.FullName -notmatch '\\(node_modules|__pycache__)\\' } |
        ForEach-Object { $liveFiles.Add($_) }
}
$claudeDir = Join-Path $repo '.claude'
if (Test-Path $claudeDir) {
    # settings.local.json is gitignored machine-local history; skills/ is the junction mirror.
    Get-ChildItem -Path $claudeDir -Recurse -File -Force |
        Where-Object { $_.FullName -notmatch '\\\.claude\\skills\\' -and $_.Name -ne 'settings.local.json' -and $liveTextExtensions -contains $_.Extension.ToLowerInvariant() } |
        ForEach-Object { $liveFiles.Add($_) }
}
foreach ($f in $liveFiles) {
    $hit = Select-String -Path $f.FullName -Pattern $stalePathPattern | Select-Object -First 1
    if ($hit) {
        $rel = ($f.FullName.Substring($repo.Length).TrimStart('\')).Replace('\', '/')
        Add-Error "Stale absolute path to the old D:\clippy checkout in ${rel}:$($hit.LineNumber) - use a repo-relative path."
    }
}

# ---------------------------------------------------------------- 10b. knowledge must have a consumer
# AGENTS.md: knowledge is applied, not filed. A knowledge item that no skill, process, or memory
# rule routes to is read only by luck - the 2026-10-28 audit found a 19-chapter handbook that no
# session ever opened. Each top-level item (a file or a course folder) must be (a) linked from
# knowledge/index.md and (b) named by at least one consumer in .agents/skills/, processes/, or
# memory/. Pure reference material is exempt from (b) when its index line says "reference-only".
$knowledgeIndex = Join-Path $knowledgeDir 'index.md'
if ((Test-Path $knowledgeDir) -and (Test-Path $knowledgeIndex)) {
    $kIndexLines = Get-Content $knowledgeIndex -Encoding UTF8
    $consumerText = (@('.agents\skills', 'processes', 'memory') | ForEach-Object {
        $p = Join-Path $repo $_
        if (Test-Path $p) {
            Get-ChildItem -Path $p -Recurse -File -Force -Include *.md, *.yaml, *.yml, *.json |
                Where-Object { $_.FullName -notmatch '\\eval\\' } |
                ForEach-Object { Get-Content $_.FullName -Raw -Encoding UTF8 }
        }
    }) -join "`n"
    $items = @(Get-ChildItem -Path $knowledgeDir -Directory | ForEach-Object { $_.Name + '/' }) +
             @(Get-ChildItem -Path $knowledgeDir -File -Filter '*.md' | Where-Object { $_.Name -ne 'index.md' } | ForEach-Object { $_.Name })
    foreach ($item in $items) {
        $key = $item.TrimEnd('/')
        $indexLine = $kIndexLines | Where-Object { $_ -match ('\]\(' + [regex]::Escape($key) + '(/|\))') } | Select-Object -First 1
        if (-not $indexLine) {
            Add-Error "knowledge/$item is not linked from knowledge/index.md - nothing routes to it."
            continue
        }
        if ($indexLine -match '(?i)reference-only') { continue }
        if ($consumerText -notmatch ('knowledge/' + [regex]::Escape($key) + '(?![\w-])')) {
            Add-Error "knowledge/$item has no consumer: name it in the skill or process that should apply it (or mark its index line reference-only)."
        }
    }
}

# ---------------------------------------------------------------- 10c. uncommitted curated changes
# Curated folders change only with the owner's approval. Edits that sit uncommitted are either an
# approved change nobody closed out, or a change nobody approved - both deserve a look.
$curatedStatus = @(& git -c core.fsmonitor=false -c core.quotepath=false -C $repo status --porcelain -- context memory knowledge processes 2>$null)
if ($LASTEXITCODE -eq 0 -and $curatedStatus.Count -gt 0) {
    $sample = ($curatedStatus | Select-Object -First 5 | ForEach-Object { $_.Trim() }) -join '; '
    Add-Warn "$($curatedStatus.Count) uncommitted change(s) in curated folders - confirm they were approved, then commit: $sample"
}

# ---------------------------------------------------------------- 10d. skill scripts live outside workspace/
# workspace/ holds one task's artefacts and gets archived; a skill or process that runs a script
# from there breaks the moment the task closes (engine-ops nearly did, 2026-11-22). A skill's own
# script belongs in .agents/skills/<skill>/scripts/, a shared one in tools/ (processes/tools.md).
# Only concrete dated task folders count; placeholder paths (workspace/.../x.py, YYYY-MM-DD_slug)
# describe where one-off task scripts go and are fine.
$scriptRefPattern = 'workspace/(_archive/)?\d{4}-\d{2}-\d{2}_[^/\s`"''()\]]+/[^\s`"''()\]]*\.(py|mjs|cjs|js|ts|ps1|sh|bat|cmd|jsx)\b'
$scriptRefRoots = @('.agents\skills', 'processes') | ForEach-Object { Join-Path $repo $_ } | Where-Object { Test-Path $_ }
$scriptRefFiles = @($scriptRefRoots | ForEach-Object {
        Get-ChildItem -Path $_ -Recurse -File -Force | Where-Object { $liveTextExtensions -contains $_.Extension.ToLowerInvariant() }
    }) + @(Get-Item (Join-Path $repo 'AGENTS.md') -ErrorAction SilentlyContinue)
foreach ($f in $scriptRefFiles) {
    $text = (Get-Content $f.FullName -Raw -Encoding UTF8) -replace '\\', '/'
    foreach ($m in [regex]::Matches($text, $scriptRefPattern)) {
        $rel = $f.FullName.Substring($repo.Length + 1) -replace '\\', '/'
        Add-Error "$rel runs a script from workspace/ ($($m.Value)) - move it to .agents/skills/<skill>/scripts/ or tools/ and point there."
    }
}

# ---------------------------------------------------------------- 11. documented runtime adapters
# README.md and AGENTS.md define these adapters. Keeping the files tracked prevents a fresh clone
# from describing roles that do not exist.
$runtimeDocs = @('README.md', 'AGENTS.md') | ForEach-Object {
    $path = Join-Path $repo $_
    if (Test-Path $path) { Get-Content $path -Raw -Encoding UTF8 }
}
$runtimeDocsText = $runtimeDocs -join "`n"
$requiredRuntimeAgents = @(
    '.claude/agents/scout.md'
)
# Curated-write guards, one per runtime (AGENTS.md rule 6). Checked on disk, not in Git, so a
# turn that is still building them is not blocked by the Stop hooks before the first commit.
foreach ($guardFile in @('.claude/hooks/protect-curated-dirs.ps1', '.agents/hooks.json',
                         'scripts/agy-hooks/pre-tool.mjs', 'scripts/dsh-clippy-guard/index.js',
                         '.zcode/config.json', '.devin/config.json', '.devin/hooks.v1.json',
                         'scripts/devin-hooks/pre-tool.mjs')) {
    if (-not (Test-Path (Join-Path $repo ($guardFile -replace '/', '\')))) {
        Add-Error "Curated-write guard is missing: $guardFile"
    }
}
# ZCode config-file hooks stay dormant unless hooks.enabled is true, and the curated guard must be
# wired into PreToolUse; a config that exists but cannot run is a guard in name only.
$zcodeCfgPath = Join-Path $repo '.zcode\config.json'
if (Test-Path $zcodeCfgPath) {
    try {
        $zcodeCfg = Get-Content $zcodeCfgPath -Raw | ConvertFrom-Json
        if (-not $zcodeCfg.hooks.enabled) {
            Add-Error "ZCode guard is dormant: hooks.enabled is not true in .zcode/config.json"
        }
        $zcodePre = @($zcodeCfg.hooks.events.PreToolUse | ForEach-Object { $_.hooks } |
                      ForEach-Object { $_.command }) -join ' '
        if ($zcodePre -notmatch 'protect-curated-dirs') {
            Add-Error "ZCode PreToolUse hooks do not reference protect-curated-dirs.ps1"
        }
    } catch {
        Add-Error ".zcode/config.json is not valid JSON."
    }
}
# Devin: file tools are guarded by permissions.ask rules, shell writes by the exec PreToolUse hook.
# Claude import must stay off, or Devin also loads .claude/ hooks whose matchers never fire there.
$devinCfgPath = Join-Path $repo '.devin\config.json'
$devinHooksPath = Join-Path $repo '.devin\hooks.v1.json'
if ((Test-Path $devinCfgPath) -and (Test-Path $devinHooksPath)) {
    try {
        $devinCfg = Get-Content $devinCfgPath -Raw | ConvertFrom-Json
        $devinAsk = @($devinCfg.permissions.ask)
        foreach ($dir in @('context', 'memory', 'knowledge', 'processes')) {
            if ($devinAsk -notcontains "Write($dir/**)") {
                Add-Error "Devin guard gap: .devin/config.json permissions.ask lacks Write($dir/**)"
            }
        }
        if ($devinCfg.read_config_from.claude -ne $false) {
            Add-Error "Devin would also load .claude/ hooks: set read_config_from.claude to false in .devin/config.json"
        }
    } catch {
        Add-Error ".devin/config.json is not valid JSON."
    }
    try {
        $devinHooks = Get-Content $devinHooksPath -Raw | ConvertFrom-Json
        $devinPre = @($devinHooks.PreToolUse | ForEach-Object { $_.hooks } | ForEach-Object { $_.command }) -join ' '
        if ($devinPre -notmatch 'devin-hooks/pre-tool\.mjs') {
            Add-Error "Devin PreToolUse hooks do not reference scripts/devin-hooks/pre-tool.mjs"
        }
        $devinStop = @($devinHooks.Stop | ForEach-Object { $_.hooks } | ForEach-Object { $_.command }) -join ' '
        if ($devinStop -notmatch 'verify-repo') {
            Add-Error "Devin Stop hooks do not reference verify-repo.ps1"
        }
    } catch {
        Add-Error ".devin/hooks.v1.json is not valid JSON."
    }
}
if ($runtimeDocsText -match '(?i)runtime adapters') {
    foreach ($path in $requiredRuntimeAgents) {
        if ($tracked -notcontains $path) {
            Add-Error "README/AGENTS describe a runtime agent that is not tracked by Git: $path"
        }
    }
}

# ---------------------------------------------------------------- report
Write-Host ""
Write-Host "checked $($mdFiles.Count) markdown files, $linkCount relative links"
Write-Host ""

foreach ($w in $warns)  { Write-Host "WARN  $w" -ForegroundColor Yellow }
foreach ($e in $errors) { Write-Host "ERROR $e" -ForegroundColor Red }

Write-Host ""
if ($errors.Count -gt 0) {
    Write-Host "FAIL - $($errors.Count) error(s), $($warns.Count) warning(s)" -ForegroundColor Red
    exit 1
}
Write-Host "PASS - 0 errors, $($warns.Count) warning(s)" -ForegroundColor Green
exit 0
