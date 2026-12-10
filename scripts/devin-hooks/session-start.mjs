// Devin SessionStart hook: injects context/preferences.md into the session.
// AGENTS.md ends with "@context/preferences.md", but Devin does not expand @path imports, so every
// non-Claude runtime has to read the file by hand. In Devin this makes it deterministic.
// Any error prints nothing.
import fs from 'node:fs';
import path from 'node:path';

const root = process.env.DEVIN_PROJECT_DIR || process.cwd();
let raw = '';
process.stdin.setEncoding('utf8');
process.stdin.on('data', (c) => { raw += c; });
process.stdin.on('end', () => {
  try {
    const prefs = fs.readFileSync(path.join(root, 'context', 'preferences.md'), 'utf8');
    process.stdout.write(JSON.stringify({
      hookSpecificOutput: {
        hookEventName: 'SessionStart',
        additionalContext: 'context/preferences.md (imported by AGENTS.md; injected by .devin/hooks.v1.json):\n\n' + prefs,
      },
    }));
  } catch {
    // fail open: print nothing
  }
});
