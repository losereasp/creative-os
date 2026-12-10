// Antigravity PreToolUse hook: ask before writes into curated Clippy folders.
// Shares the decision logic with the DSH guard (scripts/dsh-clippy-guard/index.js), so all runtimes
// agree on what counts as a curated write. Contract: JSON on stdin, JSON on stdout.
// Verified 2026-10-29 with agy print mode: EMPTY stdout lets the call run, but an empty object {}
// DENIES it ("tool call denied by pre-tool hook:"). So "no opinion" must print nothing.
// Any internal error prints nothing - a broken guard must not brick the session.
import { curatedTarget } from '../dsh-clippy-guard/index.js';

const FILE_TOOLS = new Set(['write_file', 'write_to_file', 'edit_file', 'replace_file_content', 'multi_replace_file_content']);
const SHELL_TOOLS = new Set(['run_command']);

let raw = '';
process.stdin.setEncoding('utf8');
process.stdin.on('data', (c) => { raw += c; });
process.stdin.on('end', () => {
  try {
    const payload = JSON.parse(raw || '{}');
    const name = payload?.toolCall?.name ?? '';
    const args = payload?.toolCall?.args ?? {};
    const cwd = (payload.workspacePaths && payload.workspacePaths[0]) || process.cwd();
    let folder = null;
    if (FILE_TOOLS.has(name)) {
      folder = curatedTarget({ name: 'write', arguments: { file_path: args.Path ?? args.TargetFile ?? args.AbsolutePath ?? args.file_path } }, cwd);
    } else if (SHELL_TOOLS.has(name)) {
      folder = curatedTarget({ name: 'pwsh', arguments: { command: args.CommandLine ?? args.command, workdir: args.Cwd ?? args.cwd } }, cwd);
    }
    if (folder) {
      process.stdout.write(JSON.stringify({
        decision: 'force_ask',
        reason: `AGENTS.md: '${folder}/' is curated Creative OS state. Approve only if the owner asked for exactly this change.`,
      }));
    }
  } catch {
    // fail open: print nothing
  }
});
