// Devin PreToolUse hook (matcher ^exec$): blocks shell commands that write into curated Clippy folders.
// File tools (write/edit/notebook_edit) are covered natively by the "ask" rules in .devin/config.json,
// which raise Devin's own approval prompt. A Devin hook cannot ask, only approve or block, so an approved
// curated change goes through the file tools (or the owner runs the command himself).
// Decision logic is shared with DSH and Antigravity (scripts/dsh-clippy-guard/index.js).
// Any internal error prints nothing: a broken guard must not brick the session.
import { curatedTarget } from '../dsh-clippy-guard/index.js';

let raw = '';
process.stdin.setEncoding('utf8');
process.stdin.on('data', (c) => { raw += c; });
process.stdin.on('end', () => {
  try {
    const payload = JSON.parse(raw || '{}');
    if (payload.tool_name !== 'exec') return;
    const cwd = process.env.DEVIN_PROJECT_DIR || payload.cwd || process.cwd();
    const folder = curatedTarget({ name: 'bash', arguments: payload.tool_input || {} }, cwd);
    if (!folder) return;
    process.stdout.write(JSON.stringify({
      decision: 'block',
      reason: `AGENTS.md rule 6: '${folder}/' is curated Creative OS state. Shell writes there are blocked. ` +
        `If the owner approved this exact change, make it with the edit/write tool (Devin will ask him), ` +
        `or give him the command to run himself. Otherwise stop and ask first.`,
    }));
  } catch {
    // fail open: print nothing
  }
});
