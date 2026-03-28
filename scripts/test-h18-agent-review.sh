#!/bin/bash
# log.agent-parse 서브에이전트 가드 (agent-review) 테스트 스크립트
# 사용법: bash scripts/test-h18-agent-review.sh
#
# 테스트 항목:
#   1. JS 로직 테스트 — mock stdin으로 agent-review 모드 직접 실행
#   2. E2E 테스트 — 실제 Agent 도구 사용 후 hook 발동 확인
#
# 전제: Junction 설정 완료 (MSYS2 ~/.claude → Windows ~/.claude)

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
SIGNAL_FILE="$CLAUDE_DIR/session-signals.jsonl"
DEBUG_LOG="$CLAUDE_DIR/promotion-debug.log"
METRICS_FILE="$CLAUDE_DIR/hook-metrics.jsonl"
SCRIPT="$CLAUDE_DIR/hooks/promotion-signal.js"
PASS=0
FAIL=0

green() { echo -e "\033[32m✓ $1\033[0m"; }
red()   { echo -e "\033[31m✗ $1\033[0m"; }

check() {
  local desc="$1" file="$2" pattern="$3"
  if grep -q "$pattern" "$file" 2>/dev/null; then
    green "$desc"
    ((PASS++))
  else
    red "$desc — pattern '$pattern' not found in $file"
    ((FAIL++))
  fi
}

echo "═══════════════════════════════════════════"
echo " log.agent-parse 서브에이전트 가드 테스트"
echo "═══════════════════════════════════════════"
echo ""

# ─── Phase 1: JS 로직 테스트 (mock stdin) ───

echo "── Phase 1: JS 로직 테스트 ──"

# 초기화
> "$SIGNAL_FILE"
> "$METRICS_FILE"

# Claudian skip 회피: CWD를 /tmp로 변경 (Obsidian 프로젝트에서 실행 시)
RUN="cd /tmp && node $SCRIPT agent-review"

# 1-1. 에러 키워드 감지
echo '{"tool_name":"Agent","tool_response":{"response":"에러가 발생했습니다. TypeError: cannot read property"}}' \
  | bash -c "$RUN" > /tmp/h18-out1.json 2>/dev/null
check "1-1 에러 키워드 → ERROR signal inject" "/tmp/h18-out1.json" "ERROR"
check "1-1 시그널 기록" "$SIGNAL_FILE" "agent-use"
check "1-1 메트릭 기록" "$METRICS_FILE" "agent-review"

# 1-2. 설치 키워드 감지
> "$SIGNAL_FILE"  # reset
echo '{"tool_name":"Agent","tool_response":{"response":"npm install axios 완료, 패키지 설치 성공"}}' \
  | bash -c "$RUN" > /tmp/h18-out2.json 2>/dev/null
check "1-2 설치 키워드 → KNOWLEDGE signal" "/tmp/h18-out2.json" "KNOWLEDGE"

# 1-3. 파일 생성 키워드 감지
echo '{"tool_name":"Agent","tool_response":{"response":"새 파일 src/utils.ts 생성 완료"}}' \
  | bash -c "$RUN" > /tmp/h18-out3.json 2>/dev/null
check "1-3 파일 생성 → OUTPUT signal" "/tmp/h18-out3.json" "OUTPUT"

# 1-4. 패턴 키워드 감지
echo '{"tool_name":"Agent","tool_response":{"response":"이 아키텍처 패턴은 MVC 설계를 따릅니다"}}' \
  | bash -c "$RUN" > /tmp/h18-out4.json 2>/dev/null
check "1-4 패턴 키워드 → PATTERN signal" "/tmp/h18-out4.json" "PATTERN"

# 1-5. 시그널 없는 일반 응답
echo '{"tool_name":"Agent","tool_response":{"response":"파일을 읽었습니다. 내용은 다음과 같습니다."}}' \
  | bash -c "$RUN" > /tmp/h18-out5.json 2>/dev/null
if ! grep -q "hookSpecificOutput" /tmp/h18-out5.json 2>/dev/null; then
  green "1-5 일반 응답 → inject 없음 (정상)"
  ((PASS++))
else
  red "1-5 일반 응답에서 불필요한 inject 발생"
  ((FAIL++))
fi

# 1-6. Claudian 세션 skip
cd /d/projects/Obsidian
echo '{"tool_name":"Agent","tool_response":{"response":"에러 발생"}}' \
  | bash -c "$RUN" > /tmp/h18-out6.json 2>/dev/null
check "1-6 Claudian 세션 → skip" "$DEBUG_LOG" "claudian skip"
cd - > /dev/null

# 1-7. 복합 키워드 (ERROR + KNOWLEDGE)
echo '{"tool_name":"Agent","tool_response":{"response":"pip install 실패, 에러: ModuleNotFoundError"}}' \
  | bash -c "$RUN" > /tmp/h18-out7.json 2>/dev/null
check "1-7 복합 키워드 → ERROR + KNOWLEDGE" "/tmp/h18-out7.json" "ERROR"
check "1-7 복합 키워드 → KNOWLEDGE 포함" "/tmp/h18-out7.json" "KNOWLEDGE"

# 1-8. debug 로그 확인
check "1-8 debug 로그 기록" "$DEBUG_LOG" "agent-review.*response length"

echo ""
echo "── Phase 1 결과: PASS=$PASS, FAIL=$FAIL ──"
echo ""

# ─── Phase 2: E2E 테스트 안내 ───

echo "── Phase 2: E2E 테스트 (수동 — 사용자와 함께) ──"
echo ""
echo "다음 절차로 실제 Agent 호출 시 hook 발동을 확인합니다:"
echo ""
echo "1. 새 Claude Code 세션 시작 (non-Obsidian 프로젝트)"
echo "   cd /d/projects/hook-test && claude"
echo ""
echo "2. Agent 도구를 사용하는 요청:"
echo "   '서브에이전트를 사용해서 package.json을 읽고 의존성 목록을 알려줘'"
echo ""
echo "3. 검증:"
echo "   tail -5 ~/.claude/promotion-debug.log  → agent-review 로그 확인"
echo "   tail -5 ~/.claude/session-signals.jsonl → agent-use 시그널 확인"
echo "   tail -5 ~/.claude/hook-metrics.jsonl    → agent-review 메트릭 확인"
echo ""
echo "4. 기록 대상 감지 테스트:"
echo "   '서브에이전트로 새 파일 /d/projects/hook-test/test-output.txt 를 생성해줘'"
echo "   → OUTPUT signal inject 확인"
echo ""

# ─── 최종 결과 ───

echo "═══════════════════════════════════════════"
echo " 최종: PASS=$PASS, FAIL=$FAIL"
if [ "$FAIL" -eq 0 ]; then
  green "ALL PASS"
else
  red "$FAIL 건 실패"
fi
echo "═══════════════════════════════════════════"
