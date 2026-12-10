// Antigravity Stop hook: do not end the turn while check.ps1 reports an ERROR.
// Mirrors .claude/hooks/verify-repo.ps1: only ERROR lines block, WARN never does; at most one forced
// continuation in a row per conversation, then the turn may end. Prints nothing unless it blocks
// (empty output = no opinion). Fails open on any error.
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const stateDir = path.join(os.tmpdir(), 'clippy-agy-stop');

let raw = '';
process.stdin.setEncoding('utf8');
process.stdin.on('data', (c) => { raw += c; });
process.stdin.on('end', () => {
  try {
    const payload = JSON.parse(raw || '{}');
    if (payload.terminationReason && payload.terminationReason !== 'NO_TOOL_CALL') return;
    const id = String(payload.conversationId || 'unknown').replace(/[^\w-]/g, '_');
    const state = path.join(stateDir, `${id}.txt`);
    const run = spawnSync('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(repo, 'check.ps1')],
      { encoding: 'utf8', timeout: 55000, windowsHide: true });
    const errors = String(run.stdout || '').split(/\r?\n/).filter((l) => l.startsWith('ERROR '));
    if (run.status === 0 || errors.length === 0 || fs.existsSync(state)) {
      fs.rmSync(state, { force: true });
      return;
    }
    fs.mkdirSync(stateDir, { recursive: true });
    fs.writeFileSync(state, 'blocked');
    process.stdout.write(JSON.stringify({
      decision: 'continue',
      reason: 'check.ps1 reports errors - AGENTS.md requires a passing check before work counts as done:\n' +
        errors.join('\n') + '\nFix each cause (do not weaken check.ps1). If an ERROR is pre-existing and outside this task, tell the owner instead.',
    }));
  } catch {
    // fail open: print nothing
  }
});
