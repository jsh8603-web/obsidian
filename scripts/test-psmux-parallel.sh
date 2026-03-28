#!/bin/bash
# psmux 병렬 E2E 테스트 — node 절대경로 환경호환 검증
#
# 여러 psmux 세션을 동시에 띄워서 hook이 모든 환경에서 동작하는지 확인.
# 각 세션이 독립적으로 hook 발동 → 시그널 수집 → guard → unlock 사이클을 수행.
#
# 사용법: bash /d/projects/Obsidian/scripts/test-psmux-parallel.sh
#
# 전제: psmux 설치, /d/projects/hook-test 디렉토리 존재, Junction 설정 완료

set -uo pipefail

GREEN='\033[32m'
RED='\033[31m'
RESET='\033[0m'
CLAUDE_DIR="$HOME/.claude"
TEST_DIR="/d/projects/hook-test"
DEBUG_LOG="$CLAUDE_DIR/promotion-debug.log"
METRICS="$CLAUDE_DIR/hook-metrics.jsonl"
PASS=0
FAIL=0
SESSIONS=()

green() { echo -e "${GREEN}✓ $1${RESET}"; }
red()   { echo -e "${RED}✗ $1${RESET}"; }

cleanup() {
  echo ""
  echo "── 세션 정리 ──"
  for s in "${SESSIONS[@]}"; do
    psmux send-keys -t "$s" '/exit' Enter 2>/dev/null
    sleep 1
    psmux kill-window -t "$s" 2>/dev/null
    echo "  killed: $s"
  done
  rm -f "$TEST_DIR"/*.js "$TEST_DIR"/*.txt
  rm -f "$CLAUDE_DIR/pending-promotion.txt"
  echo "" > "$CLAUDE_DIR/session-signals.jsonl"
  rm -f "$CLAUDE_DIR/.code-quality-injected" "$CLAUDE_DIR/.pipeline-injected"
  rm -f "$CLAUDE_DIR/.checklist-prior-injected" "$CLAUDE_DIR/.hook-doc-reminded"
  rm -f "$CLAUDE_DIR/.changelog-pending" "$CLAUDE_DIR/.unlock-reinsert-count"
}

trap cleanup EXIT

# ──────────────────────────────────────────
echo "═══════════════════════════════════════════"
echo " psmux 병렬 E2E — node 절대경로 환경호환 검증"
echo "═══════════════════════════════════════════"

# 전제 조건 확인
if ! command -v psmux &>/dev/null; then
  red "psmux 미설치"
  exit 1
fi

mkdir -p "$TEST_DIR"

# ──────────────────────────────────────────
echo ""
echo "── Phase 1: 병렬 세션 생성 (3개) ──"

NAMES=("e2e-a" "e2e-b" "e2e-c")
for name in "${NAMES[@]}"; do
  psmux kill-window -t "$name" 2>/dev/null
  sleep 0.5
done

TS_START=$(date -Iseconds)

for name in "${NAMES[@]}"; do
  psmux new-window -d -n "$name" -c "$TEST_DIR" "claude --dangerously-skip-permissions 2>&1"
  SESSIONS+=("$name")
  echo "  started: $name"
done

echo "  대기 8초 (Claude Code 로딩)..."
sleep 8

# 세션 상태 확인
ALL_READY=true
for name in "${NAMES[@]}"; do
  OUTPUT=$(psmux capture-pane -t "$name" -p 2>/dev/null | tail -3)
  if echo "$OUTPUT" | grep -qi "bypass\|permissions\|tips\|claude"; then
    green "  $name: 세션 준비 완료"
  else
    red "  $name: 세션 준비 실패"
    ALL_READY=false
  fi
done

if [ "$ALL_READY" = false ]; then
  red "일부 세션 준비 실패 — 5초 추가 대기"
  sleep 5
fi

# ──────────────────────────────────────────
echo ""
echo "── Phase 2: 병렬 hook 발동 테스트 ──"
echo "  3개 세션에 동시에 요청 전송"

# 각 세션에 다른 유형의 요청 전송 (동시)
# e2e-a: 일반 코드 생성 (qual.code-remind code-quality inject)
# e2e-b: pending guard 테스트
# e2e-c: 버그 키워드 (self.bug-detect inject)

# e2e-a: 코드 품질 inject
rm -f "$CLAUDE_DIR/.code-quality-injected"
psmux send-keys -t e2e-a "parallel-a.js 파일 만들어. 내용: function sum(a,b){return a+b}" Enter

# e2e-b: guard 테스트 — pending 세팅 후 요청
echo "[ ] ERROR: e2e-parallel-test (SKIP 처리하라)
<!-- source_project: $TEST_DIR -->" > "$CLAUDE_DIR/pending-promotion.txt"
psmux send-keys -t e2e-b "parallel-b.js 파일 만들어. 내용: console.log('guard test')" Enter

# e2e-c: self.bug-detect 버그 키워드 inject
psmux send-keys -t e2e-c "parallel-c.js에 버그가 있어 고쳐줘. 내용: console.log('bug')" Enter

echo "  3개 요청 동시 전송 완료"
echo "  대기 15초 (에이전트 처리)..."
sleep 15

# 권한 프롬프트 자동 승인 (각 세션)
for name in "${NAMES[@]}"; do
  OUTPUT=$(psmux capture-pane -t "$name" -p 2>/dev/null | tail -5)
  if echo "$OUTPUT" | grep -qi "Do you want"; then
    psmux send-keys -t "$name" Down Enter
    echo "  $name: 권한 승인"
  fi
done

sleep 10

# 2차 권한 승인
for name in "${NAMES[@]}"; do
  OUTPUT=$(psmux capture-pane -t "$name" -p 2>/dev/null | tail -5)
  if echo "$OUTPUT" | grep -qi "Do you want"; then
    psmux send-keys -t "$name" Down Enter
    echo "  $name: 2차 권한 승인"
  fi
done

sleep 10

# ──────────────────────────────────────────
echo ""
echo "── Phase 3: 결과 검증 ──"

# T1: e2e-a — hook 발동 확인 (hook error 없음)
OUTPUT_A=$(psmux capture-pane -t e2e-a -p 2>/dev/null)
if echo "$OUTPUT_A" | grep -qi "hook error\|command not found"; then
  red "T1: e2e-a hook error 발생"
  ((FAIL++))
else
  green "T1: e2e-a hook error 없음"
  ((PASS++))
fi

# T2: e2e-a — 파일 생성 확인
if [ -f "$TEST_DIR/parallel-a.js" ]; then
  green "T2: e2e-a parallel-a.js 생성됨"
  ((PASS++))
else
  red "T2: e2e-a parallel-a.js 미생성"
  ((FAIL++))
fi

# T3: e2e-b — hook error 없음
OUTPUT_B=$(psmux capture-pane -t e2e-b -p 2>/dev/null)
if echo "$OUTPUT_B" | grep -qi "hook error\|command not found"; then
  red "T3: e2e-b hook error 발생"
  ((FAIL++))
else
  green "T3: e2e-b hook error 없음"
  ((PASS++))
fi

# T4: e2e-b — guard 발동 확인 (체크리스트 또는 deny 메시지)
if echo "$OUTPUT_B" | grep -qi "체크리스트\|pending\|SKIP\|promotion"; then
  green "T4: e2e-b guard/inject 발동 확인"
  ((PASS++))
else
  red "T4: e2e-b guard/inject 미발동"
  ((FAIL++))
fi

# T5: e2e-c — hook error 없음
OUTPUT_C=$(psmux capture-pane -t e2e-c -p 2>/dev/null)
if echo "$OUTPUT_C" | grep -qi "hook error\|command not found"; then
  red "T5: e2e-c hook error 발생"
  ((FAIL++))
else
  green "T5: e2e-c hook error 없음"
  ((PASS++))
fi

# T6: 디버그 로그에 hook 활동 기록 확인
RECENT_LOGS=$(grep "$TS_START\|inject\|guard\|output\|signal" "$DEBUG_LOG" 2>/dev/null | tail -20)
if [ -n "$RECENT_LOGS" ]; then
  green "T6: 디버그 로그에 hook 활동 기록 존재"
  ((PASS++))
else
  red "T6: 디버그 로그에 최근 hook 활동 없음"
  ((FAIL++))
fi

# T7: metrics 파일에 기록 존재
RECENT_METRICS=$(tail -20 "$METRICS" 2>/dev/null | grep -c "inject\|output\|guard" || true)
if [ "$RECENT_METRICS" -gt 0 ]; then
  green "T7: hook-metrics.jsonl에 $RECENT_METRICS건 기록"
  ((PASS++))
else
  red "T7: hook-metrics.jsonl에 최근 기록 없음"
  ((FAIL++))
fi

# ──────────────────────────────────────────
echo ""
echo "── Phase 4: 세션 독립성 검증 ──"

# T8: 3개 세션이 모두 살아있는지
ALIVE=0
for name in "${NAMES[@]}"; do
  if psmux list-windows 2>/dev/null | grep -q "$name"; then
    ((ALIVE++))
  fi
done
if [ "$ALIVE" -eq 3 ]; then
  green "T8: 3개 세션 모두 활성"
  ((PASS++))
else
  red "T8: ${ALIVE}/3 세션만 활성"
  ((FAIL++))
fi

# ──────────────────────────────────────────
echo ""
echo "═══════════════════════════════════════════"
echo ""
echo "결과: $PASS PASS / $FAIL FAIL (총 $((PASS + FAIL))건)"
echo ""
if [ "$FAIL" -eq 0 ]; then
  echo -e "${GREEN}전체 통과! 병렬 환경호환 검증 PASS${RESET}"
else
  echo -e "${RED}실패 항목 존재${RESET}"
  echo ""
  echo "디버그:"
  echo "  psmux capture-pane -t e2e-a -p | tail -20"
  echo "  psmux capture-pane -t e2e-b -p | tail -20"
  echo "  psmux capture-pane -t e2e-c -p | tail -20"
  echo "  tail -30 $DEBUG_LOG"
  exit 1
fi
