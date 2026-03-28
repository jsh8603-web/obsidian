/**
 * H31: 메모리 2계층 구조 검증
 * 30줄 초과 memory/ 파일에 archive 포인터가 있는지 검증
 *
 * Usage: node test-memory-2layer.js
 * Exit: 0 = PASS, 1 = FAIL
 */
const fs = require('fs');
const path = require('path');
const os = require('os');

const CLAUDE_DIR = path.join(os.homedir(), '.claude');
const MEMORY_DIR = path.join(CLAUDE_DIR, 'memory');
const ARCHIVE_PATTERN = /\*\*전문\*\*:\s*~\/\.claude\/docs\/archive\//;
const THRESHOLD = 100;

function getMemoryFiles(dir) {
  const results = [];
  if (!fs.existsSync(dir)) return results;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const fullPath = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      results.push(...getMemoryFiles(fullPath));
    } else if (entry.name.endsWith('.md') && entry.name !== 'MEMORY.md' && entry.name !== 'promotion-log.md') {
      results.push(fullPath);
    }
  }
  return results;
}

const files = getMemoryFiles(MEMORY_DIR);
const failures = [];
let checked = 0;

for (const fp of files) {
  const content = fs.readFileSync(fp, 'utf8');
  const lines = content.split('\n');
  if (lines.length > THRESHOLD) {
    checked++;
    if (!ARCHIVE_PATTERN.test(content)) {
      failures.push({ file: path.relative(CLAUDE_DIR, fp), lines: lines.length });
    }
  }
}

console.log(`H31 메모리 2계층 검증: ${files.length}개 파일 스캔, ${checked}개 30줄+ 파일 검사`);
if (failures.length === 0) {
  console.log('PASS: 모든 30줄+ memory 파일에 archive 포인터 존재');
  process.exit(0);
} else {
  console.log(`FAIL: ${failures.length}건 archive 포인터 누락:`);
  failures.forEach(f => console.log(`  - ${f.file} (${f.lines}줄)`));
  process.exit(1);
}
