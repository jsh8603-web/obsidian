/**
 * Phase Gate Guard (pipe.phase-gate + pipe.issue-gate + pipe.changelog)
 *
 * PreToolUse(Write|Edit) guard for projects with progress.md.
 * - pipe.phase-gate: Phase gate — blocks writes to next-phase files if current phase has unchecked items
 * - pipe.issue-gate: Issue gate — blocks unrelated file writes if unchecked issue exists
 * - pipe.changelog: Change log — injects reminder when pipeline config files are modified
 *
 * Register in settings.local.json:
 * {
 *   "hooks": {
 *     "PreToolUse": [{
 *       "matcher": "Write|Edit",
 *       "hooks": [{
 *         "type": "command",
 *         "command": "test -f progress.md && node scripts/phase-gate.js || true",
 *         "timeout": 5
 *       }]
 *     }]
 *   }
 * }
 */

const fs = require('fs');
const path = require('path');

let data = {};
try {
  const stdin = fs.readFileSync(0, 'utf8').trim();
  if (stdin) data = JSON.parse(stdin);
} catch (e) { process.exit(0); }

const filePath = data.tool_input?.file_path || '';
if (!filePath) process.exit(0);

// Audit fix guard: 감사 정탐-수정 미수정 시 감사 완료 차단 (progress.md 무관)
const AUDIT_FIX_PENDING = path.join(__dirname, '..', '.audit-fix-pending.json');
try {
  if (fs.existsSync(AUDIT_FIX_PENDING)) {
    const afp = JSON.parse(fs.readFileSync(AUDIT_FIX_PENDING, 'utf8'));
    const unresolved = (afp.findings || []).filter(f => !f.fixed);
    if (unresolved.length > 0) {
      const completionFiles = ['audit-history.md', 'hook-effectiveness.md'];
      const bn = path.basename(filePath);
      if (completionFiles.includes(bn)) {
        const items = unresolved.map(f => `  - ${f.id}: ${f.desc}`).join('\n');
        console.log(JSON.stringify({
          hookSpecificOutput: {
            hookEventName: 'PreToolUse',
            permissionDecision: 'deny',
            permissionDecisionReason: `(임의로 무시하거나 핑계로 넘어가는 것 절대 금지) 감사 정탐-수정 발견 사항 ${unresolved.length}건이 미수정입니다. 수정 완료 후 감사 보고를 작성하세요.\n${items}\n\n수정 완료 시 .audit-fix-pending.json에서 해당 항목의 fixed: true로 갱신하세요.`
          }
        }));
        process.exit(0);
      }
    }
  }
} catch (e) {}

// Read progress.md
let progress;
try {
  progress = fs.readFileSync('progress.md', 'utf8');
} catch (e) { process.exit(0); }

// Parse phases: find current phase (first with unchecked items)
const phaseRegex = /^##\s+Phase\s+(\d+)/gm;
const phases = [];
let match;
while ((match = phaseRegex.exec(progress)) !== null) {
  const phaseNum = parseInt(match[1]);
  const start = match.index;
  phases.push({ num: phaseNum, start });
}

// For each phase, check if it has unchecked items
for (let i = 0; i < phases.length; i++) {
  const start = phases[i].start;
  const end = i + 1 < phases.length ? phases[i + 1].start : progress.length;
  const section = progress.slice(start, end);
  phases[i].hasUnchecked = /^\s*-\s*\[ \] /m.test(section);
}

// pipe.changelog: Change log reminder for pipeline config files (runs always, even if all phases complete)
const protectedFiles = ['settings.json', 'settings.local.json', 'phase-gate.js', 'promotion-signal.js'];
const fileBasename = path.basename(filePath);
if (protectedFiles.includes(fileBasename)) {
  console.log(JSON.stringify({
    hookSpecificOutput: {
      hookEventName: 'PreToolUse',
      additionalContext: `[변경 로그] ${fileBasename}은 파이프라인 보호 파일입니다. 수정 후 change-log.md에 C-{NN} 항목을 추가하세요.`
    }
  }));
}

// Find current phase (first with unchecked items)
const currentPhase = phases.find(p => p.hasUnchecked);
if (!currentPhase) process.exit(0); // All phases complete

// pipe.phase-gate: Phase gate — check if the file being written belongs to a later phase
// This requires phase→file mapping in progress.md (convention: files listed under phase headings)
const laterPhases = phases.filter(p => p.num > currentPhase.num);
for (const lp of laterPhases) {
  const start = lp.start;
  const end = phases.find(p => p.num > lp.num)?.start || progress.length;
  const section = progress.slice(start, end);
  // Check if the target file is mentioned in this later phase
  const basename = path.basename(filePath);
  if (section.includes(basename)) {
    console.log(JSON.stringify({
      hookSpecificOutput: {
        hookEventName: 'PreToolUse',
        permissionDecision: 'deny',
        permissionDecisionReason: `(순서 점프 절대 금지) Phase ${currentPhase.num} 미완료 — Phase ${lp.num}의 파일(${basename})을 수정할 수 없습니다. Phase ${currentPhase.num}의 체크리스트를 먼저 완료하세요.`
      }
    }));
    process.exit(0);
  }
}

// pipe.issue-gate: Issue gate — check for unchecked issues
const issueRegex = /^###\s+이슈\s+#\d+/gm;
let issueMatch;
while ((issueMatch = issueRegex.exec(progress)) !== null) {
  const issueStart = issueMatch.index;
  const nextSection = progress.indexOf('\n## ', issueStart + 1);
  const nextIssue = progress.indexOf('\n### 이슈 #', issueStart + 1);
  const issueEnd = Math.min(
    nextSection > 0 ? nextSection : progress.length,
    nextIssue > 0 ? nextIssue : progress.length
  );
  const issueSection = progress.slice(issueStart, issueEnd);
  if (/^\s*-\s*\[ \] /m.test(issueSection)) {
    // Issue has unchecked items — allow only issue-related files
    // For simplicity, block all non-progress.md writes
    if (!filePath.endsWith('progress.md') && !filePath.includes('change-log')) {
      console.log(JSON.stringify({
        hookSpecificOutput: {
          hookEventName: 'PreToolUse',
          permissionDecision: 'deny',
          permissionDecisionReason: `(이슈 분리/무시 절대 금지) 미완료 이슈가 있습니다. 해당 이슈 수정을 끝내고 체크리스트를 먼저 100% 완료하세요.\n${issueSection.split('\n').slice(0, 5).join('\n')}`
        }
      }));
      process.exit(0);
    }
  }
}

// (pipe.changelog moved to top — before early exit)
