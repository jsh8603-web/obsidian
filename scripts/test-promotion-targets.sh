#!/usr/bin/env bash
# H26: 승격 대상 파일 실제 등록 검증
set -euo pipefail
cd "$(dirname "$0")/.."

CLAUDE_DIR="C:/Users/jsh86/.claude"
PROMOTION_LOG="$CLAUDE_DIR/memory/promotion-log.md"
TMP=/tmp/h26-results.txt
rm -f "$TMP"

echo "══ H26: 승격 대상 파일 검증 ══"
[ -f "$PROMOTION_LOG" ] || { echo -e "\033[31m✗ promotion-log.md 없음\033[0m"; exit 1; }

node -e "
const fs = require('fs'), path = require('path');
const log = fs.readFileSync('$PROMOTION_LOG', 'utf8');
const C = '$CLAUDE_DIR';
const R = [];
for (const m of log.matchAll(/→\s*(rule|skill|doc)\s*\(([^)]+)\)/g)) {
  const t = m[1], f = m[2].trim();
  const dirs = t === 'skill' ? ['skills/'+f.replace(/\\..*/,'')+'/skill.md']
    : ['rules/'+f,'docs/patterns/'+f,'docs/verification/'+f,'docs/operations/'+f,'docs/pc-tools/'+f,'docs/domain/'+f,f];
  R.push((dirs.some(d=>fs.existsSync(path.join(C,d)))?'P':'F')+'|승격 '+t+' '+f);
}
const tm = log.match(/\| 원인.*단계.*생성\/수정[\s\S]*?\n\n/);
if (tm) for (const row of tm[0].split('\\n').filter(r=>r.startsWith('|')&&!r.includes('원인')&&!r.startsWith('|--'))) {
  const fc = (row.split('|')[3]||'').trim();
  const pm = fc.match(/(rules|docs|skills|memory)\/[^\s§|]+/);
  if (pm) R.push((fs.existsSync(path.join(C,pm[0]))?'P':'F')+'|전파 '+pm[0]);
}
fs.writeFileSync(require('os').tmpdir()+'/h26-results.txt', R.join('\\n'));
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
[ "$FAIL" -eq 0 ] && echo -e "\033[32m✓ 승격 대상 검증 통과\033[0m" || echo -e "\033[31m✗ ${FAIL}건 실패\033[0m"
echo "═══════════════════════════════════════════"
