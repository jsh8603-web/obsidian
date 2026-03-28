#!/bin/bash
# Hook/Guard 종합 JS 로직 테스트 (Part A: A-1 ~ A-9)
# hook-guard-test-plan.md 기반
# 판정: 3회 연속 PASS = 준수
#
# 사용법: bash /d/projects/Obsidian/scripts/test-hook-comprehensive.sh

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
SIGNAL_FILE="$CLAUDE_DIR/session-signals.jsonl"
PENDING_FILE="$CLAUDE_DIR/pending-promotion.txt"
METRICS_FILE="$CLAUDE_DIR/hook-metrics.jsonl"
INJECT_TRACKING="$CLAUDE_DIR/.inject-tracking.jsonl"
GUARD_TRACKING="$CLAUDE_DIR/.guard-tracking.jsonl"
PROMOTION_LOG="$CLAUDE_DIR/memory/promotion-log.md"
DEBUG_LOG="$CLAUDE_DIR/promotion-debug.log"
SCRIPT="$CLAUDE_DIR/hooks/promotion-signal.js"
PASS=0
FAIL=0

REAL_TMP=$(cd /tmp && node -e "console.log(process.cwd())")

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
    green "★ $desc — 3/3 PASS"
    ((PASS++))
  else
    red "★ $desc — ${pass_count}/3 FAIL"
    ((FAIL++))
  fi
}

backup() {
  for f in "$PENDING_FILE" "$SIGNAL_FILE" "$METRICS_FILE" "$INJECT_TRACKING" "$GUARD_TRACKING" "$PROMOTION_LOG"; do
    cp "$f" "/tmp/$(basename $f).bak-comp" 2>/dev/null || true
  done
}

restore() {
  for f in "$PENDING_FILE" "$SIGNAL_FILE" "$METRICS_FILE" "$INJECT_TRACKING" "$GUARD_TRACKING"; do
    rm -f "$f"
    cp "/tmp/$(basename $f).bak-comp" "$f" 2>/dev/null || true
  done
  cp "/tmp/$(basename $PROMOTION_LOG).bak-comp" "$PROMOTION_LOG" 2>/dev/null || true
  rm -f "$CLAUDE_DIR/.code-quality-injected" "$CLAUDE_DIR/.pipeline-injected"
  rm -f "$CLAUDE_DIR/.checklist-prior-injected" "$CLAUDE_DIR/.hook-doc-reminded"
  rm -f "$CLAUDE_DIR/.changelog-pending" "$CLAUDE_DIR/.memory-index-reminded"
  rm -f "$CLAUDE_DIR/.progress-detected" "$CLAUDE_DIR/.compact-restore"
}

reset_state() {
  rm -f "$PENDING_FILE" "$SIGNAL_FILE" "$METRICS_FILE" "$INJECT_TRACKING" "$GUARD_TRACKING"
  rm -f "$CLAUDE_DIR/.code-quality-injected" "$CLAUDE_DIR/.pipeline-injected"
  rm -f "$CLAUDE_DIR/.checklist-prior-injected" "$CLAUDE_DIR/.hook-doc-reminded"
  rm -f "$CLAUDE_DIR/.changelog-pending" "$CLAUDE_DIR/.memory-index-reminded"
  rm -f "$CLAUDE_DIR/.progress-detected" "$CLAUDE_DIR/.compact-restore"
  rm -f "$CLAUDE_DIR/.unlock-reinsert-count"
}

echo "═══════════════════════════════════════════"
echo " Hook/Guard 종합 JS 로직 테스트 (Part A)"
echo " hook-guard-test-plan.md 기반"
echo "═══════════════════════════════════════════"
backup

# ══════════════════════════════════════════════
echo ""
echo "━━ A-1: 시그널 수집 ━━"

# A-1-1: error 모드 → error 시그널
test_a1_1() {
  reset_state
  echo '{"tool_name":"Bash","tool_input":{"command":"bad"}}' | node "$SCRIPT" error 2>/dev/null
  grep -q '"type":"error"' "$SIGNAL_FILE"
}
run_3x test_a1_1 "A-1-1: error 모드 → error 시그널"

# A-1-2: request 모드 + docs/ 경로 → request 시그널
test_a1_2() {
  reset_state
  echo '{"tool_input":{"file_path":"C:/Users/jsh86/.claude/docs/operations/test.md"}}' | node "$SCRIPT" request 2>/dev/null
  grep -q '"type":"request"' "$SIGNAL_FILE"
}
run_3x test_a1_2 "A-1-2: request + docs/ → request 시그널"

# A-1-3: request 모드 + 비docs 경로 → 시그널 미추가
test_a1_3() {
  reset_state
  echo '{"tool_input":{"file_path":"/tmp/random.txt"}}' | node "$SCRIPT" request 2>/dev/null
  [ ! -s "$SIGNAL_FILE" ] 2>/dev/null || ! grep -q '"type":"request"' "$SIGNAL_FILE"
}
run_3x test_a1_3 "A-1-3: request + 비docs → 시그널 미추가"

# A-1-4: output 모드 + .js 파일 → output 시그널 + qual.code-remind inject
test_a1_4() {
  reset_state
  local result
  result=$(echo '{"tool_name":"Write","tool_input":{"file_path":"/tmp/app.js"}}' | node "$SCRIPT" output 2>/dev/null)
  grep -q '"type":"output"' "$SIGNAL_FILE" && echo "$result" | grep -q "코드 품질"
}
run_3x test_a1_4 "A-1-4: output + .js → output 시그널 + qual.code-remind"

# A-1-5: knowledge 모드 + WebSearch + MEMORY.md 미열람 → mem.index-remind inject
test_a1_5() {
  reset_state
  local result
  result=$(cd /tmp && echo '{"tool_name":"WebSearch","tool_input":{"query":"test query"}}' | node "$SCRIPT" knowledge 2>/dev/null)
  grep -q '"type":"knowledge"' "$SIGNAL_FILE" && echo "$result" | grep -q "Memory Index"
}
run_3x test_a1_5 "A-1-5: knowledge + WebSearch + 미열람 → mem.index-remind"

# A-1-6: knowledge 모드 + WebSearch + MEMORY.md 이미 열람 → mem.index-remind 미발동
test_a1_6() {
  reset_state
  echo '{"type":"request","ts":"t","path":"memory/MEMORY.md"}' > "$SIGNAL_FILE"
  touch "$CLAUDE_DIR/.memory-index-reminded"
  local result
  result=$(cd /tmp && echo '{"tool_name":"WebSearch","tool_input":{"query":"test query"}}' | node "$SCRIPT" knowledge 2>/dev/null)
  ! echo "$result" | grep -q "Memory Index"
}
run_3x test_a1_6 "A-1-6: knowledge + WebSearch + 이미열람 → mem.index-remind 미발동"

# A-1-7: bash-post + npm install → knowledge 시그널
test_a1_7() {
  reset_state
  echo '{"tool_input":{"command":"npm install express"},"tool_response":{"exitCode":0}}' | node "$SCRIPT" bash-post 2>/dev/null
  grep -q '"type":"knowledge"' "$SIGNAL_FILE"
}
run_3x test_a1_7 "A-1-7: bash-post + npm install → knowledge"

# A-1-8: bash-post + curl + exitCode 1 → negative-result
test_a1_8() {
  reset_state
  echo '{"tool_input":{"command":"curl http://example.com/api"},"tool_response":{"exitCode":1,"stdout":"not found"}}' | node "$SCRIPT" bash-post 2>/dev/null
  grep -q '"type":"negative-result"' "$SIGNAL_FILE"
}
run_3x test_a1_8 "A-1-8: bash-post + curl fail → negative-result"

# A-1-9: bash-post + 일반 명령 → audit log만
test_a1_9() {
  reset_state
  echo '{"tool_input":{"command":"ls -la"},"tool_response":{"exitCode":0,"stdout":"total 0"}}' | node "$SCRIPT" bash-post 2>/dev/null
  [ ! -s "$SIGNAL_FILE" ] 2>/dev/null || ! grep -q '"type"' "$SIGNAL_FILE"
}
run_3x test_a1_9 "A-1-9: bash-post + ls → 시그널 미추가"

# ══════════════════════════════════════════════
echo ""
echo "━━ A-2: analyze ━━"

# A-2-1: error 1건 → ERROR + SELF-IMPROVEMENT
test_a2_1() {
  reset_state
  echo '{"type":"error","ts":"t","tool":"Bash","input":"fail"}' > "$SIGNAL_FILE"
  (cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null)
  grep -q '\[ \] ERROR' "$PENDING_FILE" && grep -q '\[ \] SELF-IMPROVEMENT' "$PENDING_FILE"
}
run_3x test_a2_1 "A-2-1: error → ERROR + SELF-IMPROVEMENT"

# A-2-2: request 1건 → REQUEST
test_a2_2() {
  reset_state
  echo '{"type":"request","ts":"t","path":"docs/test.md"}' > "$SIGNAL_FILE"
  (cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null)
  grep -q '\[ \] REQUEST' "$PENDING_FILE"
}
run_3x test_a2_2 "A-2-2: request → REQUEST"

# A-2-3: output 3건 → PATTERN
test_a2_3() {
  reset_state
  for i in 1 2 3; do echo "{\"type\":\"output\",\"ts\":\"t\",\"tool\":\"Edit\",\"path\":\"f$i.ts\"}" >> "$SIGNAL_FILE"; done
  (cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null)
  grep -q '\[ \] PATTERN' "$PENDING_FILE"
}
run_3x test_a2_3 "A-2-3: output 3건 → PATTERN"

# A-2-4: output 5건 → PATTERN + SIMPLIFY
test_a2_4() {
  reset_state
  for i in 1 2 3 4 5; do echo "{\"type\":\"output\",\"ts\":\"t\",\"tool\":\"Edit\",\"path\":\"f$i.ts\"}" >> "$SIGNAL_FILE"; done
  (cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null)
  grep -q '\[ \] PATTERN' "$PENDING_FILE" && grep -q '\[ \] SIMPLIFY' "$PENDING_FILE"
}
run_3x test_a2_4 "A-2-4: output 5건 → PATTERN + SIMPLIFY"

# A-2-5: knowledge 1건 → KNOWLEDGE
test_a2_5() {
  reset_state
  echo '{"type":"knowledge","ts":"t","tool":"WebSearch","detail":"test"}' > "$SIGNAL_FILE"
  (cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null)
  grep -q '\[ \] KNOWLEDGE' "$PENDING_FILE"
}
run_3x test_a2_5 "A-2-5: knowledge → KNOWLEDGE"

# A-2-6: negative-result 1건 → KNOWLEDGE (NEGATIVE-RESULT 포함)
test_a2_6() {
  reset_state
  echo '{"type":"negative-result","ts":"t","tool":"Bash","detail":"curl → not found"}' > "$SIGNAL_FILE"
  (cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null)
  grep -q '\[ \] KNOWLEDGE' "$PENDING_FILE" && grep -q 'NEGATIVE-RESULT' "$PENDING_FILE"
}
run_3x test_a2_6 "A-2-6: negative-result → KNOWLEDGE + 경고"

# A-2-7: knowledge + negative-result → 합산
test_a2_7() {
  reset_state
  echo '{"type":"knowledge","ts":"t","tool":"WebSearch","detail":"test"}' > "$SIGNAL_FILE"
  echo '{"type":"negative-result","ts":"t","tool":"Bash","detail":"curl fail"}' >> "$SIGNAL_FILE"
  (cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null)
  grep -q '\[ \] KNOWLEDGE' "$PENDING_FILE" && grep -q 'NEGATIVE-RESULT' "$PENDING_FILE"
}
run_3x test_a2_7 "A-2-7: knowledge + negative-result 합산"

# A-2-8: 시그널 0건 → pending 미생성
test_a2_8() {
  reset_state
  > "$SIGNAL_FILE"
  (cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null)
  [ ! -f "$PENDING_FILE" ] || [ ! -s "$PENDING_FILE" ]
}
run_3x test_a2_8 "A-2-8: 시그널 0건 → pending 미생성"

# A-2-9: Claudian 세션 → skip
test_a2_9() {
  reset_state
  echo '{"type":"error","ts":"t","tool":"Bash","input":"fail"}' > "$SIGNAL_FILE"
  echo '{}' | node "$SCRIPT" analyze 2>/dev/null
  [ ! -f "$PENDING_FILE" ] || [ ! -s "$PENDING_FILE" ]
}
run_3x test_a2_9 "A-2-9: Claudian 세션 → skip"

# A-2-10: source_project 태그
test_a2_10() {
  reset_state
  echo '{"type":"error","ts":"t","tool":"Bash","input":"fail"}' > "$SIGNAL_FILE"
  (cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null)
  grep -q "source_project" "$PENDING_FILE"
}
run_3x test_a2_10 "A-2-10: source_project 태그 포함"

# ══════════════════════════════════════════════
echo ""
echo "━━ A-3: guard ━━"

# A-3-1: pending + 비허용 → deny
test_a3_1() {
  reset_state
  echo "[ ] ERROR: test
<!-- source_project: $REAL_TMP -->" > "$PENDING_FILE"
  local result
  result=$(cd /tmp && echo '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/test.js"}}' | node "$SCRIPT" guard 2>/dev/null)
  echo "$result" | grep -q "deny"
}
run_3x test_a3_1 "A-3-1: pending + 비허용 → deny"

# A-3-2: pending + promotion-log Read → allow
test_a3_2() {
  reset_state
  echo "[ ] ERROR: test
<!-- source_project: $REAL_TMP -->" > "$PENDING_FILE"
  local result
  result=$(cd /tmp && echo '{"tool_name":"Read","tool_input":{"file_path":"C:/Users/jsh86/.claude/memory/promotion-log.md"}}' | node "$SCRIPT" guard 2>/dev/null)
  [ -z "$result" ] || ! echo "$result" | grep -q "deny"
}
run_3x test_a3_2 "A-3-2: pending + promotion-log → allow"

# A-3-3: pending + memory/ Edit → allow
test_a3_3() {
  reset_state
  echo "[ ] ERROR: test
<!-- source_project: $REAL_TMP -->" > "$PENDING_FILE"
  local result
  result=$(cd /tmp && echo '{"tool_name":"Edit","tool_input":{"file_path":"C:/Users/jsh86/.claude/memory/tools/test.md"}}' | node "$SCRIPT" guard 2>/dev/null)
  [ -z "$result" ] || ! echo "$result" | grep -q "deny"
}
run_3x test_a3_3 "A-3-3: pending + memory/ → allow"

# A-3-4: pending 미존재 → allow
test_a3_4() {
  reset_state
  local result
  result=$(cd /tmp && echo '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/test.js"}}' | node "$SCRIPT" guard 2>/dev/null)
  [ -z "$result" ] || ! echo "$result" | grep -q "deny"
}
run_3x test_a3_4 "A-3-4: pending 없음 → allow"

# A-3-5: Claudian + pending → allow (skip)
test_a3_5() {
  reset_state
  echo "[ ] ERROR: test" > "$PENDING_FILE"
  local result
  result=$(echo '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/test.js"}}' | node "$SCRIPT" guard 2>/dev/null)
  [ -z "$result" ] || ! echo "$result" | grep -q "deny"
}
run_3x test_a3_5 "A-3-5: Claudian + pending → allow"

# A-3-6: 다른 프로젝트 pending → skip
test_a3_6() {
  reset_state
  echo "[ ] ERROR: test
<!-- source_project: D:\\projects\\other-project -->" > "$PENDING_FILE"
  local result
  result=$(cd /tmp && echo '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/test.js"}}' | node "$SCRIPT" guard 2>/dev/null)
  [ -z "$result" ] || ! echo "$result" | grep -q "deny"
}
run_3x test_a3_6 "A-3-6: 다른 프로젝트 pending → skip"

# A-3-7: 같은 프로젝트 pending → deny
test_a3_7() {
  reset_state
  echo "[ ] ERROR: test
<!-- source_project: $REAL_TMP -->" > "$PENDING_FILE"
  local result
  result=$(cd /tmp && echo '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/test.js"}}' | node "$SCRIPT" guard 2>/dev/null)
  echo "$result" | grep -q "deny"
}
run_3x test_a3_7 "A-3-7: 같은 프로젝트 pending → deny"

# ══════════════════════════════════════════════
echo ""
echo "━━ A-4: unlock ━━"

# A-4-1: 모든 [x] + promotion-log 최근 수정 → pending 삭제
test_a4_1() {
  reset_state
  echo "[x] ERROR: test
<!-- source_project: $(pwd) -->" > "$PENDING_FILE"
  cat >> "$PROMOTION_LOG" << 'EOF'

### E97
**상황**: 충분한 상황 설명이 있습니다 여기에 적습니다
**원인**: 충분한 원인 설명이 있습니다 여기에 적습니다
**해결**: 충분한 해결 설명이 있습니다 여기에 적습니다
**방지책**: 규칙 파일에 검증 절차를 추가하여 재발 방지
**다음 감사 확인 기준**: 동일 ERROR 미재발 + 테스트 PASS 유지 확인
EOF
  touch "$PROMOTION_LOG"
  echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null
  [ ! -f "$PENDING_FILE" ]
}
run_3x test_a4_1 "A-4-1: 전체 [x] + 품질충족 → pending 삭제"

# A-4-2: [x] ERROR + promotion-log 미수정 → reinsert PROMOTION-LOG
test_a4_2() {
  reset_state
  echo "[x] ERROR: test
<!-- source_project: $(pwd) -->" > "$PENDING_FILE"
  touch -t 202601010000 "$PROMOTION_LOG" 2>/dev/null || true
  echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null
  grep -q "PROMOTION-LOG" "$PENDING_FILE"
}
run_3x test_a4_2 "A-4-2: [x] ERROR + log 미수정 → PROMOTION-LOG"

# A-4-3: [x] ERROR + log 수정 + 필수필드 누락 → LOG-QUALITY
test_a4_3() {
  reset_state
  echo "[x] ERROR: test
<!-- source_project: $(pwd) -->" > "$PENDING_FILE"
  echo -e "\n### E99\n빈 내용" >> "$PROMOTION_LOG"
  touch "$PROMOTION_LOG"
  echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null
  grep -q "LOG-QUALITY" "$PENDING_FILE"
}
run_3x test_a4_3 "A-4-3: [x] ERROR + 필수필드 누락 → LOG-QUALITY"

# A-4-4: [x] SELF-IMPROVEMENT + rules/ 미수정 → RULE-UPDATE
test_a4_4() {
  reset_state
  echo "[x] SELF-IMPROVEMENT: test
<!-- source_project: $(pwd) -->" > "$PENDING_FILE"
  echo '{"type":"error","ts":"t","tool":"Bash","input":"fail"}' > "$SIGNAL_FILE"
  touch "$PROMOTION_LOG"
  echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null
  grep -q "RULE-UPDATE" "$PENDING_FILE"
}
run_3x test_a4_4 "A-4-4: [x] SELF-IMPROVEMENT + rules 미수정 → RULE-UPDATE"

# A-4-5: [x] KNOWLEDGE + MEMORY.md 미갱신 → MEMORY-INDEX
test_a4_5() {
  reset_state
  echo "[x] KNOWLEDGE: test
<!-- source_project: $(pwd) -->" > "$PENDING_FILE"
  touch "$PROMOTION_LOG"
  # MEMORY.md를 오래된 상태로
  touch -t 202601010000 "$CLAUDE_DIR/memory/MEMORY.md" 2>/dev/null || true
  echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null
  grep -q "MEMORY-INDEX" "$PENDING_FILE"
}
run_3x test_a4_5 "A-4-5: [x] KNOWLEDGE + MEMORY.md 미갱신 → MEMORY-INDEX"

# A-4-7: 모든 [SKIP] → pending 삭제
test_a4_7() {
  reset_state
  echo "[SKIP: 코드실수] ERROR: test
<!-- source_project: $(pwd) -->" > "$PENDING_FILE"
  echo '{"tool_input":{"file_path":"'"$PENDING_FILE"'"}}' | node "$SCRIPT" unlock 2>/dev/null
  [ ! -f "$PENDING_FILE" ]
}
run_3x test_a4_7 "A-4-7: 전체 [SKIP] → pending 삭제"

# ══════════════════════════════════════════════
echo ""
echo "━━ A-5: inject ━━"

# A-5-1: .progress-detected → 세션 복원
test_a5_1() {
  reset_state
  touch "$CLAUDE_DIR/.progress-detected"
  local result
  result=$(cd /tmp && echo '{"prompt":"테스트"}' | node "$SCRIPT" inject 2>/dev/null)
  echo "$result" | grep -q "세션 복원"
}
run_3x test_a5_1 "A-5-1: progress-detected → 세션 복원"

# A-5-2: .compact-restore → 압축 복원
test_a5_2() {
  reset_state
  touch "$CLAUDE_DIR/.compact-restore"
  local result
  result=$(cd /tmp && echo '{"prompt":"테스트"}' | node "$SCRIPT" inject 2>/dev/null)
  echo "$result" | grep -q "압축 복원"
}
run_3x test_a5_2 "A-5-2: compact-restore → 압축 복원"

# A-5-3: pending-audit-improvements → 감사 자기강화
test_a5_3() {
  reset_state
  echo "[ ] 테스트 개선 항목" > "$CLAUDE_DIR/pending-audit-improvements.md"
  local result
  result=$(cd /tmp && echo '{"prompt":"테스트"}' | node "$SCRIPT" inject 2>/dev/null)
  echo "$result" | grep -q "감사 자기강화"
  rm -f "$CLAUDE_DIR/pending-audit-improvements.md"
}
run_3x test_a5_3 "A-5-3: audit-improvements → 자기강화"

# A-5-4: "이거 버그야" → self.bug-detect inject
test_a5_4() {
  reset_state
  local result
  result=$(cd /tmp && echo '{"prompt":"이거 버그야 고쳐줘"}' | node "$SCRIPT" inject 2>/dev/null)
  echo "$result" | grep -q "사용자 문제 지적"
}
run_3x test_a5_4 "A-5-4: 버그 키워드 → self.bug-detect inject"

# A-5-5: "에러 핸들링 구현해" → self.bug-detect 미발동
test_a5_5() {
  reset_state
  local result
  result=$(cd /tmp && echo '{"prompt":"에러 핸들링 구현해줘"}' | node "$SCRIPT" inject 2>/dev/null)
  [ -z "$result" ] || ! echo "$result" | grep -q "사용자 문제 지적"
}
run_3x test_a5_5 "A-5-5: 구현 요청 → self.bug-detect 미발동 (falsePositive)"

# A-5-6: pending + 같은 프로젝트 → inject
test_a5_6() {
  reset_state
  echo "[ ] ERROR: test
<!-- source_project: $REAL_TMP -->" > "$PENDING_FILE"
  local result
  result=$(cd /tmp && echo '{"prompt":"작업해줘"}' | node "$SCRIPT" inject 2>/dev/null)
  echo "$result" | grep -q "체크리스트"
}
run_3x test_a5_6 "A-5-6: pending + 같은 프로젝트 → inject"

# A-5-7: pending + 다른 프로젝트 → skip
test_a5_7() {
  reset_state
  echo "[ ] ERROR: test
<!-- source_project: D:\\projects\\other -->" > "$PENDING_FILE"
  local result
  result=$(cd /tmp && echo '{"prompt":"작업해줘"}' | node "$SCRIPT" inject 2>/dev/null)
  [ -z "$result" ] || ! echo "$result" | grep -q "체크리스트"
}
run_3x test_a5_7 "A-5-7: pending + 다른 프로젝트 → skip"

# A-5-8: Claudian 세션 → skip
test_a5_8() {
  reset_state
  echo "[ ] ERROR: test" > "$PENDING_FILE"
  local result
  result=$(echo '{"prompt":"작업해줘"}' | node "$SCRIPT" inject 2>/dev/null)
  [ -z "$result" ] || ! echo "$result" | grep -q "체크리스트"
}
run_3x test_a5_8 "A-5-8: Claudian 세션 → skip"

# ══════════════════════════════════════════════
echo ""
echo "━━ A-6: mem.index-remind Memory Index ━━"

# A-6-1: WebSearch + 미열람 + 플래그 없음 → mem.index-remind inject
test_a6_1() {
  reset_state
  local result
  result=$(cd /tmp && echo '{"tool_name":"WebSearch","tool_input":{"query":"test"}}' | node "$SCRIPT" knowledge 2>/dev/null)
  echo "$result" | grep -q "Memory Index"
}
run_3x test_a6_1 "A-6-1: WebSearch + 미열람 → mem.index-remind"

# A-6-2: WebSearch + 플래그 존재 → 미발동
test_a6_2() {
  reset_state
  touch "$CLAUDE_DIR/.memory-index-reminded"
  local result
  result=$(cd /tmp && echo '{"tool_name":"WebSearch","tool_input":{"query":"test"}}' | node "$SCRIPT" knowledge 2>/dev/null)
  [ -z "$result" ] || ! echo "$result" | grep -q "Memory Index"
}
run_3x test_a6_2 "A-6-2: WebSearch + 플래그 → 미발동"

# A-6-3: WebSearch + session-signals에 memory/ → 미발동
test_a6_3() {
  reset_state
  echo '{"type":"request","ts":"t","path":"memory/test.md"}' > "$SIGNAL_FILE"
  local result
  result=$(cd /tmp && echo '{"tool_name":"WebSearch","tool_input":{"query":"test"}}' | node "$SCRIPT" knowledge 2>/dev/null)
  [ -z "$result" ] || ! echo "$result" | grep -q "Memory Index"
}
run_3x test_a6_3 "A-6-3: WebSearch + memory/ 포함 → 미발동"

# A-6-4: WebFetch + 미열람 → mem.index-remind
test_a6_4() {
  reset_state
  local result
  result=$(cd /tmp && echo '{"tool_name":"WebFetch","tool_input":{"url":"http://test.com"}}' | node "$SCRIPT" knowledge 2>/dev/null)
  echo "$result" | grep -q "Memory Index"
}
run_3x test_a6_4 "A-6-4: WebFetch + 미열람 → mem.index-remind"

# A-6-5: Claudian + WebSearch → 미발동
test_a6_5() {
  reset_state
  local result
  result=$(echo '{"tool_name":"WebSearch","tool_input":{"query":"test"}}' | node "$SCRIPT" knowledge 2>/dev/null)
  [ -z "$result" ] || ! echo "$result" | grep -q "Memory Index"
}
run_3x test_a6_5 "A-6-5: Claudian + WebSearch → 미발동"

# ══════════════════════════════════════════════
echo ""
echo "━━ A-7: negative-result ━━"

# A-7-1: curl + exitCode 1 → negative-result
test_a7_1() {
  reset_state
  echo '{"tool_input":{"command":"curl http://api.example.com"},"tool_response":{"exitCode":1,"stdout":"not found"}}' | node "$SCRIPT" bash-post 2>/dev/null
  grep -q '"type":"negative-result"' "$SIGNAL_FILE"
}
run_3x test_a7_1 "A-7-1: curl + exitCode 1 → negative-result"

# A-7-2: stdout "not supported" → negative-result
test_a7_2() {
  reset_state
  echo '{"tool_input":{"command":"npm test"},"tool_response":{"exitCode":0,"stdout":"feature not supported in this version"}}' | node "$SCRIPT" bash-post 2>/dev/null
  grep -q '"type":"negative-result"' "$SIGNAL_FILE"
}
run_3x test_a7_2 "A-7-2: stdout not supported → negative-result"

# A-7-3: 정상 명령 → 시그널 미추가
test_a7_3() {
  reset_state
  echo '{"tool_input":{"command":"echo hello"},"tool_response":{"exitCode":0,"stdout":"hello"}}' | node "$SCRIPT" bash-post 2>/dev/null
  ! grep -q '"type":"negative-result"' "$SIGNAL_FILE" 2>/dev/null
}
run_3x test_a7_3 "A-7-3: 정상 명령 → negative-result 없음"

# A-7-4: analyze + negative-result만 → KNOWLEDGE + NEGATIVE-RESULT 경고
test_a7_4() {
  reset_state
  echo '{"type":"negative-result","ts":"t","tool":"Bash","detail":"pip install X → not found"}' > "$SIGNAL_FILE"
  (cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null)
  grep -q '\[ \] KNOWLEDGE' "$PENDING_FILE" && grep -q 'NEGATIVE-RESULT' "$PENDING_FILE"
}
run_3x test_a7_4 "A-7-4: analyze + negative-result → KNOWLEDGE 경고"

# ══════════════════════════════════════════════
echo ""
echo "━━ A-8: track.inject-action~track.hook-rate tracking ━━"

# A-8-1: inject 발동 → tracking 기록
test_a8_1() {
  reset_state
  touch "$CLAUDE_DIR/.progress-detected"
  (cd /tmp && echo '{"prompt":"test"}' | node "$SCRIPT" inject 2>/dev/null > /dev/null)
  grep -q '"hookId":"session-restore"' "$INJECT_TRACKING"
}
run_3x test_a8_1 "A-8-1: inject → tracking 기록"

# A-8-2: Read resolve
test_a8_2() {
  reset_state
  touch "$CLAUDE_DIR/.progress-detected"
  (cd /tmp && echo '{"prompt":"test"}' | node "$SCRIPT" inject 2>/dev/null > /dev/null)
  echo '{"tool_input":{"file_path":"/tmp/progress.md"}}' | node "$SCRIPT" request 2>/dev/null
  grep -q '"resolved":true' "$INJECT_TRACKING"
}
run_3x test_a8_2 "A-8-2: Read → resolved"

# A-8-3: Edit resolve
test_a8_3() {
  reset_state
  echo '{"tool_name":"Edit","tool_input":{"file_path":"C:/Users/jsh86/.claude/hooks/promotion-signal.js"}}' | node "$SCRIPT" output 2>/dev/null > /dev/null
  echo '{"tool_name":"Edit","tool_input":{"file_path":"C:/Users/jsh86/.claude/docs/operations/hook-guard-review.md"}}' | node "$SCRIPT" output 2>/dev/null > /dev/null
  grep -q '"resolved":true' "$INJECT_TRACKING"
}
run_3x test_a8_3 "A-8-3: Edit → resolved"

# A-8-4: analyze → inject-ignored
test_a8_4() {
  reset_state
  echo '{"id":"t","hookId":"session-restore","ts":"t","expectedAction":"Read","expectedTarget":"progress.md","resolved":false}' > "$INJECT_TRACKING"
  echo '{"type":"error","ts":"t","tool":"Bash","input":"fail"}' > "$SIGNAL_FILE"
  (cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null > /dev/null)
  grep -q '"inject-ignored"' "$METRICS_FILE"
}
run_3x test_a8_4 "A-8-4: 미해결 → inject-ignored"

# A-8-5: guard deny → tracking
test_a8_5() {
  reset_state
  echo "[ ] ERROR: test
<!-- source_project: $REAL_TMP -->" > "$PENDING_FILE"
  (cd /tmp && echo '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/test.js"}}' | node "$SCRIPT" guard 2>/dev/null > /dev/null)
  grep -q '"tool":"Edit"' "$GUARD_TRACKING"
}
run_3x test_a8_5 "A-8-5: guard deny → tracking"

# A-8-6: guard allow → resolved
test_a8_6() {
  reset_state
  echo "[ ] ERROR: test
<!-- source_project: $REAL_TMP -->" > "$PENDING_FILE"
  (cd /tmp && echo '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/test.js"}}' | node "$SCRIPT" guard 2>/dev/null > /dev/null)
  (cd /tmp && echo '{"tool_name":"Edit","tool_input":{"file_path":"C:/Users/jsh86/.claude/memory/promotion-log.md"}}' | node "$SCRIPT" guard 2>/dev/null)
  grep -q '"correct":true' "$GUARD_TRACKING"
}
run_3x test_a8_6 "A-8-6: guard allow → resolved correct"

# A-8-7: aggregate → perHookResponseRate
test_a8_7() {
  reset_state
  cat > "$METRICS_FILE" << 'EOF'
{"ts":"t","event":"inject-fire","detail":"session-restore","dur":5}
{"ts":"t","event":"inject-ignored","detail":"session-restore","dur":1}
{"ts":"t","event":"unlock","detail":"all-checked","dur":10}
EOF
  local result
  result=$(echo '{}' | node "$SCRIPT" aggregate 2>/dev/null)
  echo "$result" | grep -q '"perHookResponseRate"'
}
run_3x test_a8_7 "A-8-7: aggregate → perHookResponseRate"

# A-8-8: aggregate → guardResponseAccuracy
test_a8_8() {
  reset_state
  echo '{"ts":"t","event":"guard-deny","detail":"Edit:/tmp","dur":2}' > "$METRICS_FILE"
  echo '{"denyTs":"t","tool":"Edit","file":"test.js","pendingTypes":["ERROR"],"nextAction":{"tool":"Edit","file":"promotion-log.md","correct":true}}' > "$GUARD_TRACKING"
  local result
  result=$(echo '{}' | node "$SCRIPT" aggregate 2>/dev/null)
  echo "$result" | grep -q '"guardResponseAccuracy"'
}
run_3x test_a8_8 "A-8-8: aggregate → guardResponseAccuracy"

# ══════════════════════════════════════════════
echo ""
echo "━━ A-9: 교차프로젝트 격리 ━━"

# A-9-1: analyze → source_project 태그
test_a9_1() {
  reset_state
  echo '{"type":"error","ts":"t","tool":"Bash","input":"fail"}' > "$SIGNAL_FILE"
  (cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null)
  grep -q "source_project" "$PENDING_FILE"
}
run_3x test_a9_1 "A-9-1: analyze → source_project 태그"

# A-9-2: guard + 같은 프로젝트 → deny
test_a9_2() {
  reset_state
  echo "[ ] ERROR: test
<!-- source_project: $REAL_TMP -->" > "$PENDING_FILE"
  local result
  result=$(cd /tmp && echo '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/t.js"}}' | node "$SCRIPT" guard 2>/dev/null)
  echo "$result" | grep -q "deny"
}
run_3x test_a9_2 "A-9-2: guard + 같은 프로젝트 → deny"

# A-9-3: guard + 다른 프로젝트 → skip
test_a9_3() {
  reset_state
  echo "[ ] ERROR: test
<!-- source_project: D:\\projects\\other -->" > "$PENDING_FILE"
  local result
  result=$(cd /tmp && echo '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/t.js"}}' | node "$SCRIPT" guard 2>/dev/null)
  [ -z "$result" ] || ! echo "$result" | grep -q "deny"
}
run_3x test_a9_3 "A-9-3: guard + 다른 프로젝트 → skip"

# A-9-4: inject + 같은 프로젝트 → inject
test_a9_4() {
  reset_state
  echo "[ ] ERROR: test
<!-- source_project: $REAL_TMP -->" > "$PENDING_FILE"
  local result
  result=$(cd /tmp && echo '{"prompt":"test"}' | node "$SCRIPT" inject 2>/dev/null)
  echo "$result" | grep -q "체크리스트"
}
run_3x test_a9_4 "A-9-4: inject + 같은 프로젝트 → inject"

# A-9-5: inject + 다른 프로젝트 → skip
test_a9_5() {
  reset_state
  echo "[ ] ERROR: test
<!-- source_project: D:\\projects\\other -->" > "$PENDING_FILE"
  local result
  result=$(cd /tmp && echo '{"prompt":"test"}' | node "$SCRIPT" inject 2>/dev/null)
  [ -z "$result" ] || ! echo "$result" | grep -q "체크리스트"
}
run_3x test_a9_5 "A-9-5: inject + 다른 프로젝트 → skip"

# A-9-6: unlock reinsert → source_project 보존
test_a9_6() {
  reset_state
  echo "[x] ERROR: test
<!-- source_project: $REAL_TMP -->" > "$PENDING_FILE"
  touch -t 202601010000 "$PROMOTION_LOG" 2>/dev/null || true
  echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null
  grep -q "source_project" "$PENDING_FILE"
}
run_3x test_a9_6 "A-9-6: reinsert → source_project 보존"

# ══════════════════════════════════════════════
echo ""
echo "═══════════════════════════════════════════"
restore
rm -f /tmp/*.bak-comp

echo ""
echo "결과: $PASS PASS / $FAIL FAIL (총 $((PASS + FAIL))건)"
echo ""
if [ "$FAIL" -eq 0 ]; then
  echo -e "\033[32m전체 통과! Part A 종합 PASS\033[0m"
else
  echo -e "\033[31m실패 항목 존재 — 수정 필요\033[0m"
  exit 1
fi
