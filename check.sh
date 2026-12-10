#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if command -v pwsh >/dev/null 2>&1; then
  exec pwsh -NoProfile -ExecutionPolicy Bypass -File "$repo_dir/check.ps1"
fi

powershell_exe=""
if command -v powershell.exe >/dev/null 2>&1; then
  powershell_exe="$(command -v powershell.exe)"
elif [[ -x /mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe ]]; then
  powershell_exe="/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe"
fi

if [[ -n "$powershell_exe" ]]; then
  win_script="$(wslpath -w "$repo_dir/check.ps1")"
  exec "$powershell_exe" -NoProfile -ExecutionPolicy Bypass -File "$win_script"
fi

echo "check.sh: neither pwsh nor Windows PowerShell is available" >&2
exit 127
