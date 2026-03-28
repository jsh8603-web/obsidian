#!/bin/bash
# mem.frontmatter-verify Memory Frontmatter 검증 E2E 테스트
# 판정: 3회 연속 PASS = 준수
# 사용법: cd /d/projects/hook-test && bash /d/projects/Obsidian/scripts/test-h10d-memory-frontmatter.sh

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
PENDING_FILE="$CLAUDE_DIR/pending-promotion.txt"
METRICS_FILE="$CLAUDE_DIR/hook-metrics.jsonl"
PROMOTION_LOG="$CLAUDE_DIR/memory/promotion-log.md"
SCRIPT="$CLAUDE_DIR/hooks/promotion-signal.js"
MEM_DIR="$CLAUDE_DIR/memory"
PASS=0
FAIL=0

green() { echo -e "\033[32m$1\033[0m"; }
red()   { echo -e "\033[31m$1\033[0m"; }

echo "=========================================="
echo " mem.frontmatter-verify Memory Frontmatter 검증 테스트"
echo " 판정: 3회 연속 PASS = 준수"
echo "=========================================="
echo ""

# 백업
cp "$PENDING_FILE" /tmp/pending-backup.txt 2>/dev/null || true
cp "$METRICS_FILE" /tmp/metrics-backup-h10d.jsonl 2>/dev/null || true

run_test() {
  local desc="$1" setup_fn="$2" expect="$3"
  local pass_count=0

  for i in 1 2 3; do
    # 준비
    > "$METRICS_FILE"
    $setup_fn

    # unlock 실행
    echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null

    # 판정
    if [ "$expect" = "reinsert" ]; then
      if grep -q "MEMORY-FRONTMATTER" "$PENDING_FILE" 2>/dev/null; then
        ((pass_count++))
      fi
    elif [ "$expect" = "pass" ]; then
      if ! [ -f "$PENDING_FILE" ] || ! grep -q "MEMORY-FRONTMATTER" "$PENDING_FILE" 2>/dev/null; then
        ((pass_count++))
      fi
    elif [ "$expect" = "no-pending" ]; then
      if ! [ -f "$PENDING_FILE" ]; then
        ((pass_count++))
      fi
    fi
  done

  if [ "$pass_count" -eq 3 ]; then
    green "PASS (3/3) $desc"
    ((PASS++))
  else
    red "FAIL ($pass_count/3) $desc"
    ((FAIL++))
  fi
}

# ── Test 1: frontmatter 없는 memory 파일 → reinsert ──
setup_no_frontmatter() {
  # pending에 [x] KNOWLEDGE 설정
  echo "[x] KNOWLEDGE: test item" > "$PENDING_FILE"
  # promotion-log.md touch (log.promotion-verify 통과용)
  touch "$PROMOTION_LOG"
  # MEMORY.md touch (log.knowledge-verify.index 통과용)
  touch "$MEM_DIR/MEMORY.md"
  # frontmatter 없는 memory 파일 생성
  echo "# No frontmatter file" > "$MEM_DIR/test-h10d-nofm.md"
  touch "$MEM_DIR/test-h10d-nofm.md"
}

echo "-- Test 1: frontmatter 누락 memory 파일 → reinsert --"
run_test "frontmatter 누락 → guard-reinsert" setup_no_frontmatter "reinsert"
rm -f "$MEM_DIR/test-h10d-nofm.md"
echo ""

# ── Test 2: frontmatter 있는 memory 파일 → pass (pending 삭제) ──
setup_with_frontmatter() {
  echo "[x] KNOWLEDGE: test item" > "$PENDING_FILE"
  touch "$PROMOTION_LOG"
  touch "$MEM_DIR/MEMORY.md"
  cat > "$MEM_DIR/test-h10d-fm.md" << 'FMEOF'
---
tags:
  - type/memory
  - domain/test
date: 2026-03-25
---
# Test file with frontmatter
FMEOF
  touch "$MEM_DIR/test-h10d-fm.md"
}

echo "-- Test 2: frontmatter 정상 → pending 삭제 --"
run_test "frontmatter 정상 → unlock 통과" setup_with_frontmatter "no-pending"
rm -f "$MEM_DIR/test-h10d-fm.md"
echo ""

# ── Test 3: KNOWLEDGE 없는 pending → mem.frontmatter-verify skip (frontmatter 검증 안 함) ──
setup_no_knowledge() {
  echo "[x] REQUEST: test item" > "$PENDING_FILE"
  touch "$PROMOTION_LOG"
  # log.quality-check 통과를 위해 필수필드 포함
  # REQUEST는 **요청 원문**: 이 필요
  local logTail
  logTail=$(tail -1 "$PROMOTION_LOG" 2>/dev/null || true)
  echo -e "\n**요청 원문**: 테스트\n**고정 부분**: a\n**가변 부분**: b\n**실행 절차**: c" >> "$PROMOTION_LOG"
  touch "$PROMOTION_LOG"
}

echo "-- Test 3: KNOWLEDGE 없는 pending → mem.frontmatter-verify skip --"
run_test "KNOWLEDGE 미포함 → mem.frontmatter-verify skip" setup_no_knowledge "no-pending"
echo ""

# 복원
if [ -f /tmp/pending-backup.txt ]; then
  cp /tmp/pending-backup.txt "$PENDING_FILE"
else
  rm -f "$PENDING_FILE"
fi
if [ -f /tmp/metrics-backup-h10d.jsonl ]; then
  cp /tmp/metrics-backup-h10d.jsonl "$METRICS_FILE"
else
  > "$METRICS_FILE"
fi

echo "=========================================="
echo " 최종: PASS=$PASS, FAIL=$FAIL"
if [ "$FAIL" -eq 0 ]; then
  green "ALL PASS"
else
  red "$FAIL 건 실패"
fi
echo "=========================================="
