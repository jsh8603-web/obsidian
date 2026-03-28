#!/bin/bash
# 감사wf 품질 개선 E2E 테스트
# G1(pipe.checklist-prior), G2(pipe.changelog-guard), G3(self.rule-verify), G4(log.quality-check/d 강화), G5(doc.hook-remind), G6(aggregate 준수율)
#
# 판정 기준:
#   - 각 Gap이 3회 연속 적합한 품질로 동작해야 PASS (준수 판정)
#   - inject 3회 실패 시 guard 승격 대상으로 플래그
#
# 사용법: bash /d/projects/Obsidian/scripts/test-audit-quality.sh

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
SIGNAL_FILE="$CLAUDE_DIR/session-signals.jsonl"
PENDING_FILE="$CLAUDE_DIR/pending-promotion.txt"
PROMOTION_LOG="$CLAUDE_DIR/memory/promotion-log.md"
METRICS_FILE="$CLAUDE_DIR/hook-metrics.jsonl"
SCRIPT="$CLAUDE_DIR/hooks/promotion-signal.js"
PASS=0
FAIL=0

green() { echo -e "\033[32m✓ $1\033[0m"; }
red()   { echo -e "\033[31m✗ $1\033[0m"; }

run_3x() {
  local test_func="$1" desc="$2"
  local pass_count=0
  for i in 1 2 3; do
    if $test_func; then
      ((pass_count++))
    fi
  done
  if [ "$pass_count" -eq 3 ]; then
    green "★ $desc — 3/3 준수 PASS"
    ((PASS++))
  else
    red "★ $desc — ${pass_count}/3 준수 FAIL"
    ((FAIL++))
  fi
}

backup() {
  cp "$PROMOTION_LOG" /tmp/plog-backup-aq.md 2>/dev/null || true
  cp "$PENDING_FILE" /tmp/pending-backup-aq.txt 2>/dev/null || true
  cp "$SIGNAL_FILE" /tmp/signals-backup-aq.jsonl 2>/dev/null || true
  cp "$METRICS_FILE" /tmp/metrics-backup-aq.jsonl 2>/dev/null || true
}

restore() {
  cp /tmp/plog-backup-aq.md "$PROMOTION_LOG" 2>/dev/null || true
  rm -f "$PENDING_FILE" "$SIGNAL_FILE" "$METRICS_FILE"
  cp /tmp/pending-backup-aq.txt "$PENDING_FILE" 2>/dev/null || true
  cp /tmp/signals-backup-aq.jsonl "$SIGNAL_FILE" 2>/dev/null || true
  cp /tmp/metrics-backup-aq.jsonl "$METRICS_FILE" 2>/dev/null || true
  rm -f "$CLAUDE_DIR/.changelog-pending" "$CLAUDE_DIR/.hook-doc-reminded" "$CLAUDE_DIR/.checklist-prior-injected"
  rm -f "$CLAUDE_DIR/.code-quality-injected" "$CLAUDE_DIR/.pipeline-injected"
}

reset_state() {
  rm -f "$PENDING_FILE" "$SIGNAL_FILE"
  rm -f "$CLAUDE_DIR/.changelog-pending" "$CLAUDE_DIR/.hook-doc-reminded" "$CLAUDE_DIR/.checklist-prior-injected"
  rm -f "$CLAUDE_DIR/.code-quality-injected" "$CLAUDE_DIR/.pipeline-injected"
  rm -f "$CLAUDE_DIR/.unlock-reinsert-count"
  cp /tmp/plog-backup-aq.md "$PROMOTION_LOG" 2>/dev/null || true
}

echo "═══════════════════════════════════════════"
echo " 감사wf 품질 개선 E2E 테스트"
echo " 판정: 3회 연속 적합 품질 = PASS"
echo "═══════════════════════════════════════════"
backup

# ──────────────────────────────────────────────
echo ""
echo "── G4: log.quality-check/d 기록 품질 확대 (3회) ──"

test_g4_error_missing() {
  reset_state
  cat >> "$PROMOTION_LOG" << 'EOF'

### E99
**상황**: 테스트 상황 설명입니다 충분한 내용
**원인**: 테스트 원인 설명입니다 충분한 내용
EOF
  touch "$PROMOTION_LOG"
  echo "[x] ERROR: test
<!-- source_project: $(pwd) -->" > "$PENDING_FILE"
  echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null
  grep -q "LOG-QUALITY" "$PENDING_FILE" 2>/dev/null
}
run_3x test_g4_error_missing "G4a: ERROR 해결/방지책 누락 → reinsert"

test_g4_indirect_ref() {
  reset_state
  cat >> "$PROMOTION_LOG" << 'EOF'

### E98
**상황**: 충분한 상황 설명이 있습니다 여기에 적습니다
**원인**: 충분한 원인 설명이 있습니다 여기에 적습니다
**해결**: 위 참조
**방지책**: 상동
EOF
  touch "$PROMOTION_LOG"
  echo "[x] ERROR: test
<!-- source_project: $(pwd) -->" > "$PENDING_FILE"
  echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null
  grep -qE "간접참조|내용 금지" "$PENDING_FILE" 2>/dev/null
}
run_3x test_g4_indirect_ref "G4b: 간접참조 → reinsert"

test_g4_complete() {
  reset_state
  cat >> "$PROMOTION_LOG" << 'EOF'

### E97
**상황**: 충분한 상황 설명이 있습니다 여기에 적습니다
**원인**: 충분한 원인 설명이 있습니다 여기에 적습니다
**해결**: 충분한 해결 설명이 있습니다 여기에 적습니다
**방지책**: 규칙 파일에 검증 절차를 추가하여 재발 방지
**다음 감사 확인 기준**: 동일 ERROR 미재발 + 테스트 PASS 유지 확인
EOF
  touch "$PROMOTION_LOG"
  echo "[x] ERROR: test
<!-- source_project: $(pwd) -->" > "$PENDING_FILE"
  echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null
  [ ! -f "$PENDING_FILE" ]
}
run_3x test_g4_complete "G4c: 완전한 ERROR → pending 삭제"

test_g4_request() {
  reset_state
  cat >> "$PROMOTION_LOG" << 'EOF'

### R99
**요청 원문**: 테스트 요청 원문입니다 충분한 내용
EOF
  touch "$PROMOTION_LOG"
  echo "[x] REQUEST: test
<!-- source_project: $(pwd) -->" > "$PENDING_FILE"
  echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null
  grep -q "LOG-QUALITY" "$PENDING_FILE" 2>/dev/null
}
run_3x test_g4_request "G4d: REQUEST 필수필드 누락 → reinsert"

test_g4_pattern() {
  reset_state
  cat >> "$PROMOTION_LOG" << 'EOF'

### P99
**작업 목적**: 테스트 작업 목적입니다 충분한 내용
EOF
  touch "$PROMOTION_LOG"
  echo "[x] PATTERN: test
<!-- source_project: $(pwd) -->" > "$PENDING_FILE"
  echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null
  grep -q "LOG-QUALITY" "$PENDING_FILE" 2>/dev/null
}
run_3x test_g4_pattern "G4e: PATTERN 필수필드 누락 → reinsert"

# ──────────────────────────────────────────────
echo ""
echo "── G3: self.rule-verify 규칙갱신 검증 (3회) ──"

test_g3_no_rule() {
  reset_state
  touch "$PROMOTION_LOG"
  echo '{"type":"error","ts":"t","tool":"Bash","input":"fail"}' > "$SIGNAL_FILE"
  echo "[x] SELF-IMPROVEMENT: test
<!-- source_project: $(pwd) -->" > "$PENDING_FILE"
  echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null
  grep -q "RULE-UPDATE" "$PENDING_FILE" 2>/dev/null
}
run_3x test_g3_no_rule "G3a: SELF-IMPROVEMENT + rules 미수정 → reinsert"

test_g3_with_rule() {
  reset_state
  touch "$PROMOTION_LOG"
  echo '{"type":"output","ts":"t","tool":"Edit","path":"~/.claude/rules/test.md"}' > "$SIGNAL_FILE"
  echo "[x] SELF-IMPROVEMENT: test
<!-- source_project: $(pwd) -->" > "$PENDING_FILE"
  echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null
  [ ! -f "$PENDING_FILE" ]
}
run_3x test_g3_with_rule "G3b: SELF-IMPROVEMENT + rules 수정 → pending 삭제"

# ──────────────────────────────────────────────
echo ""
echo "── G1: pipe.checklist-prior 체크리스트 선행 inject (3회) ──"

test_g1_inject() {
  reset_state
  echo '{"type":"error","ts":"t","tool":"Bash","input":"fail"}' > "$SIGNAL_FILE"
  touch "$CLAUDE_DIR/.code-quality-injected" "$CLAUDE_DIR/.pipeline-injected"
  rm -f "$CLAUDE_DIR/.checklist-prior-injected"
  local result
  result=$(echo '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/test-app.js"}}' | node "$SCRIPT" output 2>/dev/null)
  echo "$result" | grep -q "체크리스트 선행 필수"
}
run_3x test_g1_inject "G1: error + Edit + 체크리스트 없음 → inject"

# ──────────────────────────────────────────────
echo ""
echo "── G2: pipe.changelog-guard 변경로그 guard (3회) ──"

test_g2_inject() {
  reset_state
  # 누적 방식: doc.hook-remind + pipe.changelog-guard 동시 발동 — 한 번 호출로 둘 다 확인
  local result
  result=$(echo '{"tool_name":"Edit","tool_input":{"file_path":"C:/Users/jsh86/.claude/hooks/promotion-signal.js"}}' | node "$SCRIPT" output 2>/dev/null)
  echo "$result" | grep -q "변경 로그 필수" && [ -f "$CLAUDE_DIR/.changelog-pending" ]
}
run_3x test_g2_inject "G2a: pipeline 파일 수정 → 변경로그 inject + 플래그"

test_g2_unlock() {
  echo '{"ts":"t","file":"test"}' > "$CLAUDE_DIR/.changelog-pending"
  echo '{"tool_input":{"file_path":"D:/projects/test/change-log.md"}}' | node "$SCRIPT" unlock 2>/dev/null
  [ ! -f "$CLAUDE_DIR/.changelog-pending" ]
}
run_3x test_g2_unlock "G2b: change-log Edit → 플래그 삭제"

# ──────────────────────────────────────────────
echo ""
echo "── G5: doc.hook-remind hook 문서 리마인더 (3회) ──"

test_g5_inject() {
  reset_state
  local result
  result=$(echo '{"tool_name":"Edit","tool_input":{"file_path":"C:/Users/jsh86/.claude/hooks/promotion-signal.js"}}' | node "$SCRIPT" output 2>/dev/null)
  echo "$result" | grep -q "Hook 문서 갱신" && [ -f "$CLAUDE_DIR/.hook-doc-reminded" ]
}
run_3x test_g5_inject "G5: promotion-signal.js 수정 → hook 문서 inject"

# ──────────────────────────────────────────────
echo ""
echo "── G6: aggregate 준수율 3계층 (3회) ──"

test_g6_compliance() {
  cat > "$METRICS_FILE" << 'EOF'
{"ts":"t","event":"inject-fire","detail":"pending-checklist","dur":5}
{"ts":"t","event":"inject-fire","detail":"code-quality","dur":3}
{"ts":"t","event":"inject-fire","detail":"checklist-prior","dur":4}
{"ts":"t","event":"guard-deny","detail":"Edit:/tmp/test.js","dur":2}
{"ts":"t","event":"unlock","detail":"all-checked","dur":10}
{"ts":"t","event":"guard-reinsert","detail":"log-quality-fail:2","dur":8}
{"ts":"t","event":"guard-reinsert","detail":"promotion-log-not-edited","dur":5}
EOF
  local result
  result=$(echo '{}' | node "$SCRIPT" aggregate 2>/dev/null)
  echo "$result" | grep -q "L1_injectResponseRate" && \
  echo "$result" | grep -q "L2_actionAccuracy" && \
  echo "$result" | grep -q "L3_qualityScore" && \
  echo "$result" | grep -q "reinsertByReason"
}
run_3x test_g6_compliance "G6a: 준수율 3계층 메트릭 출력"

test_g6_escalation() {
  cat > "$METRICS_FILE" << 'EOF'
{"ts":"t","event":"inject-fire","detail":"checklist-prior","dur":1}
{"ts":"t","event":"inject-fire","detail":"checklist-prior","dur":1}
{"ts":"t","event":"inject-fire","detail":"checklist-prior","dur":1}
EOF
  local result
  result=$(echo '{}' | node "$SCRIPT" aggregate 2>/dev/null)
  echo "$result" | grep -q "checklist-prior"
}
run_3x test_g6_escalation "G6b: inject 3회+ → 승격 후보 감지"

# ──────────────────────────────────────────────
echo ""
echo "═══════════════════════════════════════════"
restore
rm -f /tmp/plog-backup-aq.md /tmp/pending-backup-aq.txt /tmp/signals-backup-aq.jsonl /tmp/metrics-backup-aq.jsonl

echo ""
echo "결과: $PASS PASS / $FAIL FAIL (총 $((PASS + FAIL))건)"
echo ""
echo "판정 기준: 각 Gap 3회 연속 PASS = 준수"
echo "inject 3회 실패 → guard 승격 검토 대상"
echo ""
if [ "$FAIL" -eq 0 ]; then
  echo -e "\033[32m모두 통과! 전체 준수\033[0m"
else
  echo -e "\033[31m실패 항목 존재\033[0m"
  exit 1
fi
