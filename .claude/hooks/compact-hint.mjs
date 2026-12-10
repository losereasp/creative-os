// PreToolUse hook - soft nudge to /compact (or /clear) at a sensible moment.
//
// Idea borrowed from strategic-compact (worldflowai/everything-claude-code), reworked for Creative OS:
//   - counts EVERY tool call (MCP-heavy creative sessions make few Edit/Write calls),
//   - treats a write to workspace/<slug>/outcome.md as a task boundary and nudges right away.
//
// It never blocks and never fails loudly: only a systemMessage, any error = print nothing, exit 0.
// State lives in TEMP keyed by session_id and dies with the machine. Nothing here is repo data.
//
// Tuning: CLIPPY_COMPACT_THRESHOLD (first nudge, default 80), CLIPPY_COMPACT_REPEAT (default 40).
// Plan and rationale: workspace/_archive/2026-11-10_compact-hint-hook/task-packet.md
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const num = (v, d) => { const n = parseInt(v, 10); return Number.isFinite(n) && n > 0 ? n : d; };
const THRESHOLD = num(process.env.CLIPPY_COMPACT_THRESHOLD, 80);
const REPEAT = num(process.env.CLIPPY_COMPACT_REPEAT, 40);
const stateDir = path.join(os.tmpdir(), 'clippy-compact-hint');

const KEEP = 'При компакте сохрани: активный workspace, изменённые файлы, принятые решения, статус проверки.';

// Devin (DEVIN_PROJECT_DIR set) runs this as PostToolUse and has no systemMessage field;
// it takes additionalContext instead. Claude Code keeps systemMessage.
function say(msg, event) {
  const out = process.env.DEVIN_PROJECT_DIR
    ? { hookSpecificOutput: { hookEventName: event || 'PostToolUse', additionalContext: msg } }
    : { systemMessage: msg };
  process.stdout.write(JSON.stringify(out));
}

let raw = '';
process.stdin.setEncoding('utf8');
process.stdin.on('data', (c) => { raw += c; });
process.stdin.on('end', () => {
  try {
    if (!raw.trim()) return;
    const payload = JSON.parse(raw);
    const session = String(payload.session_id || '').replace(/[^\w-]/g, '_');
    if (!session) return;

    fs.mkdirSync(stateDir, { recursive: true });
    const file = path.join(stateDir, `${session}.json`);
    let st = { count: 0, nextAt: THRESHOLD };
    try { st = { ...st, ...JSON.parse(fs.readFileSync(file, 'utf8')) }; } catch { /* fresh session */ }

    st.count += 1;

    // Task boundary: outcome.md written inside workspace/<slug>/.
    const tool = String(payload.tool_name || '');
    const target = String((payload.tool_input && payload.tool_input.file_path) || '').replace(/\\/g, '/');
    const isBoundary = /^(Write|Edit|write|edit)$/.test(tool) && /(^|\/)workspace\/[^/]+\/outcome\.md$/i.test(target);

    let msg = null;
    if (isBoundary) {
      msg = `Граница задачи: пишется outcome.md. Если задача закрыта - хороший момент для /compact или /clear перед следующей. ${KEEP}`;
    } else if (st.count >= st.nextAt) {
      msg = `В этой сессии уже ${st.count} вызовов инструментов. Если сейчас естественная пауза (разведка закончена, этап закрыт, тема меняется) - сделай /compact. Посреди реализации не надо. ${KEEP}`;
      st.nextAt = st.count + REPEAT;
    }

    fs.writeFileSync(file, JSON.stringify(st));
    if (msg) say(msg, payload.hook_event_name);
  } catch {
    // fail open: print nothing
  }
});
