#!/usr/bin/env bash
# H28: 감사 발견 → 다음 감사 체크리스트 연계 검증
set -euo pipefail
cd "$(dirname "$0")/.."

CLAUDE_DIR="C:/Users/jsh86/.claude"
TMP=/tmp/h28-results.txt
rm -f "$TMP"

echo "══ H28: 감사 체크리스트 연계 검증 ══"

node -e "
const fs = require('fs');
const C = '$CLAUDE_DIR';
const R = [];

// 1. pending [x] → 다음 감사 확인
const pp = C+'/pending-audit-improvements.md';
if (fs.existsSync(pp)) {
  const lines = fs.readFileSync(pp,'utf8').split('\\n');
  let found = false;
  for (let i=0;i<lines.length;i++) {
    if (/^\[x\]/.test(lines[i])) {
      found = true;
      const id = (lines[i].match(/I-\d+/)||['?'])[0];
      const block = lines.slice(i,i+10).join('\\n');
      R.push((/다음 감사 확인/i.test(block)?'P':'F')+'|pending '+id+': 다음 감사 확인 기준');
    }
  }
  if (!found) R.push('P|pending: 완료 [x] 항목 없음 (정상)');
} else R.push('P|pending-audit-improvements.md 없음 (첫 감사)');

// 2. promotion-log ERROR 규칙 반영✅ → 다음 감사 확인 기준
const lp = C+'/memory/promotion-log.md';
if (fs.existsSync(lp)) {
  const log = fs.readFileSync(lp,'utf8');
  for (const sec of log.split(/(?=### E\d+)/)) {
    const em = sec.match(/^### (E\d+)/);
    if (!em) continue;
    if (/\*\*규칙 반영\*\*:.*✅/.test(sec)) {
      R.push((/다음 감사 확인 기준/.test(sec)?'P':'F')+'|promotion-log '+em[1]+': 규칙✅+확인기준');
    }
  }
}

fs.writeFileSync(require('os').tmpdir()+'/h28-results.txt', R.join('\\n'));
" 2>/dev/null

PASS=0; FAIL=0
while IFS='|' read -r status msg; do
  if [ "$status" = "P" ]; then
    echo -e "\033[32m✓ $msg\033[0m"; ((PASS++)) || true
  else
    echo -e "\033[31m✗ $msg\033[0m"; ((FAIL++)) || true
  fi
done < "$TMP"
rm -f "$TMP"

echo ""
echo "═══════════════════════════════════════════"
echo " 결과: PASS=$PASS, FAIL=$FAIL"
[ "$FAIL" -eq 0 ] && echo -e "\033[32m✓ 체크리스트 연계 통과\033[0m" || echo -e "\033[31m✗ ${FAIL}건 미연계\033[0m"
echo "═══════════════════════════════════════════"
