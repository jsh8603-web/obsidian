#!/usr/bin/env node
// 감사 프로젝트 전용 UserPromptSubmit inject
// Obsidian settings.local.json에만 등록 — 전역 inject(promotion-signal.js)와 독립
//
// 전역 inject는 isClaudianSession() break로 감사 프로젝트를 skip하므로,
// 감사 세션에서 필요한 inject는 이 스크립트가 담당한다.

const fs = require('fs');
const path = require('path');

const CLAUDE_DIR = path.join(require('os').homedir(), '.claude');
const PENDING_FILE = path.join(CLAUDE_DIR, 'pending-promotion.txt');
const METRICS_FILE = path.join(CLAUDE_DIR, 'hook-metrics.jsonl');

function logMetric(event, detail) {
  try {
    const entry = JSON.stringify({ ts: new Date().toISOString(), event, detail, source: 'audit-inject' });
    fs.appendFileSync(METRICS_FILE, entry + '\n');
  } catch (_) {}
}

try {
  const data = JSON.parse(fs.readFileSync(0, 'utf8'));
  const injects = [];

  // pipe.session-start: 세션 복원 (감사 세션에서도 progress.md 복원 필요)
  const progressFlag = path.join(CLAUDE_DIR, '.progress-detected');
  if (fs.existsSync(progressFlag)) {
    try { fs.unlinkSync(progressFlag); } catch (_) {}
    logMetric('inject-fire', 'audit-session-restore');
    injects.push('[세션 복원] progress.md가 감지되었습니다. 첫 행동으로 progress.md를 Read하여 현재 상태를 파악하세요.');
  }

  // pipe.post-compact: 압축 후 복원
  const compactFlag = path.join(CLAUDE_DIR, '.compact-restore');
  if (fs.existsSync(compactFlag)) {
    try { fs.unlinkSync(compactFlag); } catch (_) {}
    logMetric('inject-fire', 'audit-compact-restore');
    injects.push('[컨텍스트 압축 복원] 대화가 압축되었습니다. progress.md를 Read하여 현재 Phase와 미완료 항목을 확인하세요.');
  }

  // 감사 pending 체크리스트 inject
  try {
    const pending = fs.readFileSync(PENDING_FILE, 'utf8').trim();
    if (pending && /^\[ \] /m.test(pending)) {
      logMetric('inject-fire', 'audit-pending');
      injects.push(pending + '\n\n(임의 SKIP 및 핑계 창작 절대 금지) 위 체크리스트를 먼저 처리하라. ~/.claude/memory/promotion-log.md를 Read → Edit 후, pending-promotion.txt의 [ ] → [x] 또는 [SKIP:사유]로 변경하라. 모든 항목 처리 후 사용자 요청을 수행하라.');
    }
  } catch (_) {}

  if (injects.length > 0) {
    logMetric('audit-inject-accumulation', `count=${injects.length}`);
    console.log(JSON.stringify({
      hookSpecificOutput: {
        hookEventName: 'UserPromptSubmit',
        additionalContext: injects.join('\n\n')
      }
    }));
  }
} catch (e) {
  // stdin 파싱 실패 등은 무시
}
