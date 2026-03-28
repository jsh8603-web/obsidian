/**
 * H36: ERROR 회고 검증
 * promotion-log.md의 ERROR 항목 중 '규칙반영' 필드가 있는 항목에 대해,
 * 해당 규칙 파일이 ERROR 기록 일시 이후에 실제로 수정되었는지 mtime 대조
 *
 * Usage: node test-error-retrospective.js
 * Exit: 0 = PASS, 1 = FAIL
 */
const fs = require('fs');
const path = require('path');
const os = require('os');

const CLAUDE_DIR = path.join(os.homedir(), '.claude');
const PROMOTION_LOG = path.join(CLAUDE_DIR, 'memory', 'promotion-log.md');

if (!fs.existsSync(PROMOTION_LOG)) {
  console.log('H36 ERROR 회고 검증: promotion-log.md 미존재 — SKIP');
  process.exit(0);
}

const content = fs.readFileSync(PROMOTION_LOG, 'utf8');

// ERROR 섹션 파싱: ### E{번호} ({날짜})
const errorSections = content.split(/(?=### E\d+)/g).filter(s => /^### E\d+/.test(s));

let checked = 0;
const failures = [];

for (const section of errorSections) {
  // 날짜 추출
  const dateMatch = section.match(/### E\d+\s*\((\d{4}-\d{2}-\d{2})/);
  if (!dateMatch) continue;
  const errorDate = new Date(dateMatch[1]);

  // 규칙반영 필드 추출
  const ruleMatch = section.match(/\*\*규칙반영\*\*:\s*(.+)/);
  if (!ruleMatch) continue;

  const ruleRef = ruleMatch[1].trim();
  if (!ruleRef || ruleRef === '없음' || ruleRef === 'N/A' || ruleRef === '-') continue;

  checked++;

  // 파일 경로 추출 (~/.claude/... 또는 파일명만)
  const pathMatch = ruleRef.match(/~\/\.claude\/([^\s,]+)/);
  if (pathMatch) {
    const absPath = path.join(CLAUDE_DIR, pathMatch[1]);
    if (fs.existsSync(absPath)) {
      const mtime = fs.statSync(absPath).mtime;
      if (mtime < errorDate) {
        failures.push({
          error: section.match(/### (E\d+)/)[1],
          file: pathMatch[1],
          errorDate: dateMatch[1],
          fileMtime: mtime.toISOString().slice(0, 10)
        });
      }
    } else {
      failures.push({
        error: section.match(/### (E\d+)/)[1],
        file: pathMatch[1],
        errorDate: dateMatch[1],
        fileMtime: 'FILE NOT FOUND'
      });
    }
  }
}

console.log(`H36 ERROR 회고 검증: ${errorSections.length}개 ERROR 항목 중 ${checked}개 규칙반영 항목 검사`);

if (failures.length === 0) {
  console.log(checked === 0 ? 'PASS: 규칙반영 항목 없음 (검사 대상 0건)' : `PASS: ${checked}건 모두 규칙 파일이 ERROR 이후 수정됨`);
  process.exit(0);
} else {
  console.log(`FAIL: ${failures.length}건 규칙 미반영:`);
  failures.forEach(f => console.log(`  - ${f.error}: ${f.file} (ERROR: ${f.errorDate}, 파일수정: ${f.fileMtime})`));
  process.exit(1);
}
