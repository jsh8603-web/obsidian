/**
 * H32: 인덱스 포인터 무결성 검증
 * 7개 INDEX.md 파일 내 절대경로 포인터가 실제 파일을 가리키는지 검증
 *
 * Usage: node test-index-pointers.js
 * Exit: 0 = PASS, 1 = FAIL
 */
const fs = require('fs');
const path = require('path');
const os = require('os');

const CLAUDE_DIR = path.join(os.homedir(), '.claude');

const INDEXES = [
  path.join(CLAUDE_DIR, 'memory', 'MEMORY.md'),
  path.join(CLAUDE_DIR, 'docs', 'domain', 'DOMAIN_INDEX.md'),
  path.join(CLAUDE_DIR, 'docs', 'operations', 'OPERATIONS_INDEX.md'),
  path.join(CLAUDE_DIR, 'docs', 'patterns', 'PATTERN_INDEX.md'),
  path.join(CLAUDE_DIR, 'docs', 'verification', 'VERIFICATION_INDEX.md'),
  path.join(CLAUDE_DIR, 'docs', 'pc-tools', 'PC_TOOLS_INDEX.md'),
  path.join(CLAUDE_DIR, 'skills', 'SKILL_INDEX.md'),
];

const POINTER_RE = /`~\/\.claude\/([^`]+)`/g;
const LINK_RE = /\(~\/\.claude\/([^)]+)\)/g;

let totalPointers = 0;
let brokenPointers = [];
let missingIndexes = [];

for (const idx of INDEXES) {
  const rel = path.relative(CLAUDE_DIR, idx);
  if (!fs.existsSync(idx)) {
    missingIndexes.push(rel);
    continue;
  }

  const content = fs.readFileSync(idx, 'utf8');
  const allMatches = new Set();

  let m;
  while ((m = POINTER_RE.exec(content)) !== null) allMatches.add(m[1]);
  while ((m = LINK_RE.exec(content)) !== null) allMatches.add(m[1]);

  for (const relPath of allMatches) {
    // Skip non-file references (e.g., folder references ending in /)
    if (relPath.endsWith('/')) continue;
    // Skip template placeholders like {이름}, {분야명}
    if (/\{.+\}/.test(relPath)) continue;
    totalPointers++;
    const absPath = path.join(CLAUDE_DIR, relPath);
    if (!fs.existsSync(absPath)) {
      brokenPointers.push({ index: rel, pointer: relPath });
    }
  }
}

console.log(`H32 인덱스 포인터 무결성: ${INDEXES.length}개 인덱스, ${totalPointers}개 포인터 검사`);

if (missingIndexes.length > 0) {
  console.log(`WARNING: 누락 인덱스 ${missingIndexes.length}건: ${missingIndexes.join(', ')}`);
}

if (brokenPointers.length === 0) {
  console.log('PASS: 모든 포인터가 실제 파일을 가리킴');
  process.exit(0);
} else {
  console.log(`FAIL: ${brokenPointers.length}건 끊어진 포인터:`);
  brokenPointers.forEach(b => console.log(`  - [${b.index}] -> ${b.pointer}`));
  process.exit(1);
}
