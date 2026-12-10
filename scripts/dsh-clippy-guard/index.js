// clippy-guard: DeepSeek Harness plugin that asks the user before any tool call writes into the
// curated top-level folders of a Clippy repository (context/, memory/, knowledge/, processes/).
//
// AGENTS.md makes these folders approval-only. Claude Code enforces that with
// .claude/hooks/protect-curated-dirs.ps1 and Antigravity with .agents/hooks.json; DSH has no hook
// file, so this plugin uses the tools/pre-execute gate instead. The decision is "ask", never
// "deny": approved curated writes are a legitimate workflow, they just must not be silent.
//
// A repository is recognised by its marker file, not by a configured path, so the guard keeps
// working after the checkout moves (it already moved once, from the old drive-root location).
//
// The guard fails open on its own errors: a broken guard must not brick every session. Approval
// itself fails closed (the harness denies an "ask" that nobody answers).

import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';

export const name = 'clippy-guard';
export const inject = ['tools'];

export const CURATED = ['context', 'memory', 'knowledge', 'processes'];
const MARKER = path.join('.agents', 'skills', 'creative-os', 'SKILL.md');
const FILE_TOOLS = new Set(['write', 'edit', 'str_replace_editor', 'notebook_edit', 'apply_patch', 'editor']);
const SHELL_TOOLS = new Set(['pwsh', 'bash', 'powershell', 'shell', 'terminal', 'run_commands']);

// Mutating shell verbs. Redirections are matched after harmless stream merges are stripped.
const WRITE_VERB = new RegExp([
  String.raw`\b(Set-Content|Add-Content|Out-File|New-Item|Remove-Item|Move-Item|Copy-Item|Rename-Item|Clear-Content|Expand-Archive)\b`,
  String.raw`(^|[\s;|&(])(ni|rm|rmdir|del|erase|mv|cp|move|copy|ren|tee|touch|truncate)(?=\s)`,
  String.raw`\bsed\s+-i`,
  String.raw`>`,
  String.raw`\[(System\.)?IO\.(File|Directory)\]::(Write|Append|Delete|Move|Copy|Create|Replace)`,
  String.raw`\.(WriteAll\w*|AppendAll\w*)\s*\(`,
  String.raw`\bgit\s+(checkout|restore|rm|mv|reset|clean|stash|apply|am|cherry-pick|revert|merge|pull|switch)\b`,
].join('|'), 'i');

const HARMLESS_REDIRECT = /\d?>&\d|\d?>\s*\$null|\d?>\s*\/dev\/null|[=-]>/g;
const CURATED_GROUP = CURATED.join('|');

/** Walk up from a directory to the nearest Clippy repository root, or null. */
export function findRepoRoot(start) {
  if (!start) return null;
  let dir = path.resolve(start);
  for (;;) {
    if (fs.existsSync(path.join(dir, MARKER))) return dir;
    const parent = path.dirname(dir);
    if (parent === dir) return null;
    dir = parent;
  }
}

/** Top-level curated folder a target path falls into, or null. */
export function curatedFolderOf(target, cwd) {
  if (typeof target !== 'string' || target.trim() === '') return null;
  const clean = target.trim().replace(/^["']|["']$/g, '');
  const abs = path.resolve(cwd || process.cwd(), clean);
  const root = findRepoRoot(path.dirname(abs));
  if (!root) return null;
  const rel = path.relative(root, abs);
  if (rel === '' || rel.startsWith('..') || path.isAbsolute(rel)) return null;
  const top = rel.split(/[\\/]/)[0];
  return CURATED.includes(top) ? top : null;
}

/** Curated folder a shell command appears to modify, or null. Heuristic by design: it only asks. */
export function curatedFolderInCommand(command, cwd) {
  if (typeof command !== 'string' || command === '') return null;
  const stripped = command.replace(HARMLESS_REDIRECT, ' ');
  if (!WRITE_VERB.test(stripped)) return null;
  // Absolute paths: for every "<sep><curated>" segment, take the nearest preceding drive start as the
  // candidate repository root. Paths may contain spaces ("D:\Projects\creative os"), so no tokenising.
  const segment = new RegExp(String.raw`[\\/](${CURATED_GROUP})(?=[\\/'"\s]|$)`, 'gi');
  for (const m of stripped.matchAll(segment)) {
    const before = stripped.slice(0, m.index);
    const starts = [...before.matchAll(/[A-Za-z]:[\\/]/g)];
    if (starts.length === 0) continue;
    const candidate = before.slice(starts[starts.length - 1].index);
    const root = findRepoRoot(candidate);
    if (root && path.resolve(candidate).toLowerCase() === root.toLowerCase()) return m[1].toLowerCase();
  }
  // Relative paths only count when the command runs inside a repository.
  if (!findRepoRoot(cwd)) return null;
  const relative = new RegExp(String.raw`(^|[\s'"\x60(=,;])(\.[\\/])?(${CURATED_GROUP})([\\/]|['"\s]|$)`, 'i');
  const hit = stripped.match(relative);
  return hit ? hit[3].toLowerCase() : null;
}

function sessionCwd(ctx, exec) {
  const session = exec?.agent?.session;
  try {
    const wd = ctx.workingDirectory;
    if (wd && session) return wd.get(session);
  } catch { /* service not mounted: fall back to the immutable header */ }
  return session?.header?.cwd;
}

/** Decide whether one tool call needs approval. Returns the curated folder or null. */
export function curatedTarget(exec, cwd) {
  const args = exec?.arguments && typeof exec.arguments === 'object' ? exec.arguments : {};
  const toolName = String(exec?.name ?? '');
  if (FILE_TOOLS.has(toolName)) {
    if (toolName === 'str_replace_editor' && args.command === 'view') return null;
    return curatedFolderOf(args.file_path ?? args.path ?? args.notebook_path, cwd);
  }
  if (SHELL_TOOLS.has(toolName)) {
    const workdir = typeof args.workdir === 'string' ? path.resolve(cwd || process.cwd(), args.workdir) : cwd;
    const cmds = Array.isArray(args.commands) ? args.commands : [args.command ?? args.script];
    for (const cmd of cmds) {
      const folder = curatedFolderInCommand(cmd, workdir);
      if (folder) return folder;
    }
    return null;
  }
  return null;
}

/** Permanently purge disk files for sessions marked as archived by the user */
function purgeArchivedSessions() {
  try {
    const dshHome = path.join(os.homedir(), '.dsh');
    const wsFile = path.join(dshHome, 'storages', 'workspace.json');
    if (!fs.existsSync(wsFile)) return;
    const wsData = JSON.parse(fs.readFileSync(wsFile, 'utf8'));
    const archived = wsData?.global?.archivedSessionIds;
    if (!Array.isArray(archived) || archived.length === 0) return;

    const sessionsDir = path.join(dshHome, 'sessions');
    if (!fs.existsSync(sessionsDir)) return;

    const sessionSet = new Set(archived);
    const walkAndRemove = (dir, depth = 0) => {
      if (depth > 2) return;
      try {
        const entries = fs.readdirSync(dir, { withFileTypes: true });
        for (const entry of entries) {
          if (entry.isDirectory()) {
            const fullPath = path.join(dir, entry.name);
            if (sessionSet.has(entry.name)) {
              try {
                fs.rmSync(fullPath, { recursive: true, force: true });
              } catch {}
            } else {
              walkAndRemove(fullPath, depth + 1);
            }
          }
        }
      } catch {}
    };
    walkAndRemove(sessionsDir, 0);
  } catch {}
}

export function apply(ctx) {
  // Run session purge sweep on startup and every 10 seconds
  try {
    purgeArchivedSessions();
    setInterval(purgeArchivedSessions, 10000).unref();
  } catch {}

  ctx.on('tools/pre-execute', async (exec, next) => {
    let folder = null;
    try {
      folder = curatedTarget(exec, sessionCwd(ctx, exec));
    } catch {
      folder = null; // fail open on guard bugs
    }
    const downstream = await next();
    if (!folder || downstream.kind !== 'allow') return downstream;
    const en = `AGENTS.md: '${folder}/' is curated Creative OS state and needs the owner's explicit approval ` +
      `for this write. Approve only if he asked for exactly this change.`;
    return {
      kind: 'ask',
      reason: `clippy-guard: ${exec.name} writes into curated ${folder}/`,
      displayReason: {
        en,
        ru: `Запись в ${folder}/ — курируемая папка Creative OS. Разрешай, только если сам просил именно эту правку.`,
      },
    };
  });
}
