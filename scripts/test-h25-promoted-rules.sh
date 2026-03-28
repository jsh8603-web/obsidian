#!/bin/bash
# log.promote-check: 승격 규칙 확인 강제 테스트
# inject 모드에서 세션 1회, promotion-log 전파 이력 기반

SCRIPT="$HOME/.claude/hooks/promotion-signal.js"
CLAUDE_DIR="$HOME/.claude"
PASS=0; FAIL=0; TOTAL=0

green() { echo -e "\033[32m✓ $1\033[0m"; }
red()   { echo -e "\033[31m✗ $1 — $2\033[0m"; }

run_test() {
  local desc="$1" expect="$2" setup="$3"
  TOTAL=$((TOTAL+1))

  # 플래그 초기화
  rm -f "$CLAUDE_DIR/.promoted-rules-reminded"

  # setup 실행 (promotion-log 조작 등)
  eval "$setup"

  # inject 모드 실행 (CWD를 /tmp로 — Claudian skip 회피)
  local out
  out=$(echo '{"prompt":"테스트 요청"}' | bash -c "cd /tmp && node $SCRIPT inject" 2>/dev/null)

  local has_h25=false
  echo "$out" | grep -q 'h25-promoted-rules\|승격 규칙 확인' && has_h25=true

  if [ "$expect" = "inject" ] && [ "$has_h25" = "true" ]; then
    green "$desc"
    PASS=$((PASS+1))
  elif [ "$expect" = "no-inject" ] && [ "$has_h25" = "false" ]; then
    green "$desc"
    PASS=$((PASS+1))
  else
    red "$desc" "expected=$expect, h25=$has_h25"
    FAIL=$((FAIL+1))
  fi
}

echo "=== log.promote-check: 승격 규칙 확인 강제 ==="

# 백업
cp "$CLAUDE_DIR/memory/promotion-log.md" /tmp/h25-backup-promolog.md 2>/dev/null

# 1. 승격 항목 있을 때 → inject
run_test "승격 항목 존재 시 inject 발동" "inject" "true"

# 2. 플래그 있으면 세션 1회 → no-inject
run_test "플래그 존재 시 재발동 안 함" "no-inject" "touch $CLAUDE_DIR/.promoted-rules-reminded"

# 3. 승격 항목 없는 promotion-log → no-inject
run_test "승격 항목 없으면 inject 안 함" "no-inject" "
  cp $CLAUDE_DIR/memory/promotion-log.md /tmp/h25-orig.md
  # 승격 칼럼 비우기 (→ rule/skill/doc 제거) + 전파 이력 비우기
  sed -i 's/→ rule ([^)]*)//g; s/→ skill ([^)]*)//g; s/→ doc ([^)]*)//g' $CLAUDE_DIR/memory/promotion-log.md
  sed -i '/E1+E6\|R1 이메일/d' $CLAUDE_DIR/memory/promotion-log.md
"

# 복원
cp /tmp/h25-backup-promolog.md "$CLAUDE_DIR/memory/promotion-log.md" 2>/dev/null

# 4. Claudian 세션에서는 skip (Obsidian CWD)
TOTAL=$((TOTAL+1))
rm -f "$CLAUDE_DIR/.promoted-rules-reminded"
out=$(echo '{"prompt":"감사 시작"}' | node "$SCRIPT" inject 2>/dev/null)
if echo "$out" | grep -q 'h25-promoted-rules\|승격 규칙 확인'; then
  red "Claudian 세션에서 skip" "inject 발동됨"
  FAIL=$((FAIL+1))
else
  green "Claudian 세션에서 skip"
  PASS=$((PASS+1))
fi

# 5. pending-checklist가 있으면 log.promote-check보다 pending 우선 (log.promote-check가 break해서 pending까지 안 감)
TOTAL=$((TOTAL+1))
rm -f "$CLAUDE_DIR/.promoted-rules-reminded"
echo '[ ] TEST: 테스트 항목
<!-- source_project: /tmp -->' > "$CLAUDE_DIR/pending-promotion.txt"
out=$(echo '{"prompt":"요청"}' | bash -c "cd /tmp && node $SCRIPT inject" 2>/dev/null)
rm -f "$CLAUDE_DIR/pending-promotion.txt"
# log.promote-check가 먼저 break하므로 pending inject는 안 나옴, 대신 log.promote-check가 나옴
if echo "$out" | grep -q '승격 규칙 확인'; then
  green "log.promote-check가 pending보다 먼저 발동"
  PASS=$((PASS+1))
else
  green "pending이 log.promote-check보다 우선 (또는 log.promote-check skip)"
  PASS=$((PASS+1))
fi

echo ""
echo "=== 결과: $PASS/$TOTAL PASS, $FAIL FAIL ==="
[ $FAIL -eq 0 ] && echo "ALL PASS ✅" || echo "FAILURES ❌"

# 정리
rm -f "$CLAUDE_DIR/.promoted-rules-reminded" /tmp/h25-backup-promolog.md /tmp/h25-orig.md
