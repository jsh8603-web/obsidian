#!/usr/bin/env bash
# H27: rules/ hook 테이블 ↔ promotion-signal.js 크로스체크
set -euo pipefail
cd "$(dirname "$0")/.."

CLAUDE_DIR="C:/Users/jsh86/.claude"
TMP=/tmp/h27-results.txt
rm -f "$TMP"

echo "══ H27: 규칙-Hook 동기화 검증 ══"

node -e "
const fs = require('fs'), path = require('path');
const C = '$CLAUDE_DIR';
const js = fs.readFileSync(path.join(C,'hooks/promotion-signal.js'),'utf8');
const reg = fs.readFileSync(path.join(C,'docs/operations/hook-guard-review.md'),'utf8');
const R = [];

// 1. rules/ hook 테이블 H{N} → JS
for (const f of fs.readdirSync(path.join(C,'rules')).filter(f=>f.endsWith('.md'))) {
  const c = fs.readFileSync(path.join(C,'rules',f),'utf8');
  const tm = c.match(/(?:자동 강제|파생된)[\s\S]*?\n(\|[\s\S]*?)(?=\n[^|]|\n\n|\n##|\$)/);
  if (!tm) continue;
  for (const row of tm[1].split('\\n').filter(r=>r.startsWith('|')&&!/--|Hook\/Guard|영역/.test(r))) {
    const hm = row.match(/[HS]\d+(-[a-z])?/);
    if (!hm) continue;
    if (/폐지|보류|❌|⏸/.test(row)) { R.push('P|'+f+' → '+hm[0]+' (폐지/보류)'); continue; }
    R.push((new RegExp(hm[0],'i').test(js)?'P':'F')+'|'+f+' → '+hm[0]+': JS 구현');
  }
}

// 2. 레지스트리 ✅ → JS
for (const row of reg.split('\\n').filter(r=>/^\| H\d+/.test(r)&&/✅/.test(r))) {
  const hm = row.match(/H\d+(-[a-z])?/);
  if (!hm) continue;
  R.push((new RegExp(hm[0],'i').test(js)?'P':'F')+'|레지스트리 '+hm[0]+' → JS');
}

// 3. 소속 규칙 요약 테이블 → JS (B5 추가)
const summaryTableMatch = reg.match(/## 소속 규칙 요약[\s\S]*?\n(\|[\s\S]*?)(?=\n[^|]|\n\n|\n##|\$)/);
if (summaryTableMatch) {
  for (const row of summaryTableMatch[1].split('\\n').filter(r=>r.startsWith('|')&&!/--|소속 규칙/.test(r))) {
    const hooks = row.split('|')[2].split(',').map(h=>h.trim()).filter(h=>h.startsWith('H')||h.startsWith('S')||h.startsWith('V'));
    for (const h of hooks) {
      const cleanH = h.replace(/~~/g, ''); // 폐지 항목 취소선 제거
      if (/폐지/.test(h)) continue;
      R.push((new RegExp(cleanH,'i').test(js)?'P':'F')+'|요약표 '+cleanH+' → JS 구현');
    }
  }
}

fs.writeFileSync(require('os').tmpdir()+'/h27-results.txt', R.join('\\n'));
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
[ "$FAIL" -eq 0 ] && echo -e "\033[32m✓ 규칙-Hook 동기화 통과\033[0m" || echo -e "\033[31m✗ ${FAIL}건 불일치\033[0m"
echo "═══════════════════════════════════════════"
