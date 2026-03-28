#!/usr/bin/env bash
# 감사 정탐-수정 guard 테스트 (프로젝트 전용 phase-gate.js)
set -euo pipefail
cd "$(dirname "$0")/.."

AUDIT_FIX=".audit-fix-pending.json"
PASS=0; FAIL=0

green() { echo -e "\033[32m✓ $1\033[0m"; ((PASS++)) || true; }
red()   { echo -e "\033[31m✗ $1\033[0m"; ((FAIL++)) || true; }
check() { local label="$1" file="$2" pattern="$3"
  grep -qE "$pattern" "$file" 2>/dev/null && green "$label" || red "$label: expected /$pattern/ in $file"; }

cleanup() { rm -f "$AUDIT_FIX"; }

echo "══ 감사 정탐-수정 guard 테스트 ══"

# 1: .audit-fix-pending.json 없으면 allow
cleanup
echo '{"tool_input":{"file_path":"'"$HOME/.claude/memory/audit/audit-history.md"'"}}' | node scripts/phase-gate.js > /tmp/guard-out.txt 2>/dev/null || true
if ! grep -q "deny" /tmp/guard-out.txt 2>/dev/null; then
  green "1 fix-pending 없음 → allow"
else
  red "1 fix-pending 없음인데 deny"
fi

# 2: 미수정 항목 존재 + audit-history.md 쓰기 → deny
cleanup
cat > "$AUDIT_FIX" << 'EOF'
{"findings":[{"id":"I-1","desc":"track.inject-action-track.hook-rate rate bug","target":"promotion-signal.js","fixed":false}]}
EOF
echo '{"tool_input":{"file_path":"'"$HOME/.claude/memory/audit/audit-history.md"'"}}' | node scripts/phase-gate.js > /tmp/guard-out.txt 2>/dev/null || true
check "2 미수정 + audit-history → deny" /tmp/guard-out.txt "deny"

# 3: 미수정 항목 존재 + 일반 파일 쓰기 → allow
cleanup
cat > "$AUDIT_FIX" << 'EOF'
{"findings":[{"id":"I-1","desc":"track.inject-action-track.hook-rate rate bug","target":"promotion-signal.js","fixed":false}]}
EOF
echo '{"tool_input":{"file_path":"'"$HOME/.claude/hooks/promotion-signal.js"'"}}' | node scripts/phase-gate.js > /tmp/guard-out.txt 2>/dev/null || true
if ! grep -q "deny" /tmp/guard-out.txt 2>/dev/null; then
  green "3 미수정 + 일반파일 → allow"
else
  red "3 미수정 + 일반파일인데 deny"
fi

# 4: 모두 fixed:true → audit-history 쓰기 allow
cleanup
cat > "$AUDIT_FIX" << 'EOF'
{"findings":[{"id":"I-1","desc":"track.inject-action-track.hook-rate rate bug","target":"promotion-signal.js","fixed":true}]}
EOF
echo '{"tool_input":{"file_path":"'"$HOME/.claude/memory/audit/audit-history.md"'"}}' | node scripts/phase-gate.js > /tmp/guard-out.txt 2>/dev/null || true
if ! grep -q "deny" /tmp/guard-out.txt 2>/dev/null; then
  green "4 모두 fixed → allow"
else
  red "4 모두 fixed인데 deny"
fi

# 5: 복수 항목 중 1건 미수정 → deny + 미수정 항목 ID 표시
cleanup
cat > "$AUDIT_FIX" << 'EOF'
{"findings":[{"id":"I-1","desc":"rate bug","target":"a.js","fixed":true},{"id":"I-9","desc":"checkStructure","target":"b.js","fixed":false}]}
EOF
echo '{"tool_input":{"file_path":"'"$HOME/.claude/memory/audit/audit-history.md"'"}}' | node scripts/phase-gate.js > /tmp/guard-out.txt 2>/dev/null || true
check "5 1건 미수정 → deny + I-9 표시" /tmp/guard-out.txt "I-9"

# 6: hook-effectiveness.md도 차단 대상
cleanup
cat > "$AUDIT_FIX" << 'EOF'
{"findings":[{"id":"I-1","desc":"test","target":"a.js","fixed":false}]}
EOF
echo '{"tool_input":{"file_path":"'"$HOME/.claude/memory/audit/hook-effectiveness.md"'"}}' | node scripts/phase-gate.js > /tmp/guard-out.txt 2>/dev/null || true
check "6 미수정 + hook-effectiveness → deny" /tmp/guard-out.txt "deny"

cleanup
echo ""
echo "═══════════════════════════════════════════"
echo " 최종: PASS=$PASS, FAIL=$FAIL"
if [ "$FAIL" -eq 0 ]; then
  echo -e "\033[32m✓ ALL PASS\033[0m"
else
  echo -e "\033[31m✗ ${FAIL}건 실패\033[0m"
fi
echo "═══════════════════════════════════════════"
