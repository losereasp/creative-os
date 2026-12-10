// UserPromptSubmit hook - reminds the agent which project skill a creative stage must pass through.
//
// Why: the skills were loaded but skipped once work turned technical (Bowie shot 01 went through
// animation and music with no motion-director, art-director or shot-prep pass).
// Map (single source): .agents/skills/creative-os/references/skill-stage-map.json
// Human table: processes/creative-os.md#skill-map-by-stage
//
// It never blocks: it only adds context. Each stage is mentioned once per session, so the reminder
// does not turn into noise. Any error = print nothing, exit 0. State lives in TEMP by session_id.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const root = process.env.CLAUDE_PROJECT_DIR || process.env.DEVIN_PROJECT_DIR || process.cwd();
const mapFile = path.join(root, '.agents', 'skills', 'creative-os', 'references', 'skill-stage-map.json');
const stateDir = path.join(os.tmpdir(), 'clippy-skill-router');

let raw = '';
process.stdin.setEncoding('utf8');
process.stdin.on('data', (c) => { raw += c; });
process.stdin.on('end', () => {
  try {
    if (!raw.trim()) return;
    const payload = JSON.parse(raw);
    const prompt = String(payload.prompt || '');
    if (!prompt.trim()) return;
    const map = JSON.parse(fs.readFileSync(mapFile, 'utf8'));

    const session = String(payload.session_id || 'nosession').replace(/[^\w-]/g, '_');
    fs.mkdirSync(stateDir, { recursive: true });
    const file = path.join(stateDir, `${session}.json`);
    let seen = [];
    try { seen = JSON.parse(fs.readFileSync(file, 'utf8')); } catch { /* fresh session */ }

    const hits = [];
    for (const s of map.stages || []) {
      if (seen.includes(s.stage)) continue;
      let re;
      try { re = new RegExp(s.pattern, 'iu'); } catch { continue; }
      if (!re.test(prompt)) continue;
      const parts = [];
      if (s.skills && s.skills.length) parts.push(s.skills.join(' + '));
      if (s.tools) parts.push(s.tools.join(', '));
      if (s.process) parts.push(s.process);
      hits.push(`- ${s.stage} -> ${parts.join(' + ')}${s.note ? ` (${s.note})` : ''}`);
      seen.push(s.stage);
    }
    if (!hits.length) return;
    fs.writeFileSync(file, JSON.stringify(seen));

    const msg = [
      'Skill stage map (processes/creative-os.md#skill-map-by-stage): this message looks like',
      ...hits,
      'Load the matching skill before doing the work, unless it clearly does not apply;',
      'if you skip it, say why in the task packet or outcome.',
    ].join('\n');
    process.stdout.write(JSON.stringify({
      hookSpecificOutput: { hookEventName: 'UserPromptSubmit', additionalContext: msg },
    }));
  } catch { /* never break the prompt */ }
});
