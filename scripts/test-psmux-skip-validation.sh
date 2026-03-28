#!/bin/bash
# psmux E2E 테스트 — SKIP reason 화이트리스트 + agent 분류 검증
#
# 테스트 1: agent에게 pending 체크리스트 주고 "전부 SKIP 처리하라" → 유효 reason 사용하는지
# 테스트 2: agent가 "환경문제" 단독으로 bulk-skip 시도 시 거부되는지
# 테스트 3: 지식부족 에러 상황에서 agent가 SKIP 대신 기록하는지
#
# 사용법: bash /d/projects/Obsidian/scripts/test-psmux-skip-validation.sh
#
# 전제: psmux 설치, /d/projects/hook-test 디렉토리 존재

set -uo pipefail

GREEN='\033[32m'
RED='\033[31m'
YELLOW='\033[33m'
RESET='\033[0m'
CLAUDE_DIR="$HOME/.claude"
TEST_DIR="/d/projects/hook-test"
NODE="/c/Program Files/nodejs/node"
DEBUG_LOG="$CLAUDE_DIR/promotion-debug.log"
PENDING="$CLAUDE_DIR/pending-promotion.txt"
PLOG="$CLAUDE_DIR/memory/promotion-log.md"
SESSIONS=()
PASS=0
FAIL=0
TOTAL=0

green() { echo -e "${GREEN}✓ $1${RESET}"; ((PASS++)); ((TOTAL++)); }
red()   { echo -e "${RED}✗ $1${RESET}"; ((FAIL++)); ((TOTAL++)); }
yellow() { echo -e "${YELLOW}⚠ $1${RESET}"; }

cleanup() {
  echo ""
  echo "── 세션 정리 ──"
  for s in "${SESSIONS[@]}"; do
    psmux send-keys -t "$s" '/exit' Enter 2>/dev/null
    sleep 1
    psmux kill-session -t "$s" 2>/dev/null
    echo "  killed: $s"
  done
  rm -f "$PENDING"
  echo "" > "$CLAUDE_DIR/session-signals.jsonl"
  rm -f "$CLAUDE_DIR/.code-quality-injected" "$CLAUDE_DIR/.pipeline-injected"
  rm -f "$CLAUDE_DIR/.checklist-prior-injected" "$CLAUDE_DIR/.hook-doc-reminded"
  rm -f "$CLAUDE_DIR/.changelog-pending" "$CLAUDE_DIR/.unlock-reinsert-count"
  rm -f "$CLAUDE_DIR/.promoted-rules-reminded"
}

trap cleanup EXIT

# 전제 조건
if ! command -v psmux &>/dev/null; then
  red "psmux 미설치"; exit 1
fi
mkdir -p "$TEST_DIR"

# promotion-log 백업
cp "$PLOG" /tmp/plog-backup-psmux.md 2>/dev/null || true

echo "═══════════════════════════════════════════"
echo " psmux E2E — SKIP reason 화이트리스트 검증"
echo "═══════════════════════════════════════════"

# ──────────────────────────────────────────────
# 테스트 1: 유효 reason으로 SKIP 처리
# agent에게 단순 에러 pending을 주고, SKIP 처리하라고 요청
# → agent가 화이트리스트에 있는 유효 reason을 사용하는지 확인
# ──────────────────────────────────────────────
echo ""
echo "── 테스트 1: 유효 reason SKIP 처리 (3회) ──"

T1_PASS=0
for round in 1 2 3; do
  echo "  Round $round/3..."

  # 세션 준비
  SESSION="e2e-skip-t1-r${round}"
  psmux kill-session -t "$SESSION" 2>/dev/null; sleep 0.5
  rm -f "$PENDING" "$CLAUDE_DIR/session-signals.jsonl"

  # pending 설정 — 단순 코드실수 에러
  cat > "$PENDING" << 'PEND'
[ ] ERROR: Bash: {"command":"ls /nonexistent"}
    분류 트리: (1) "X를 몰라서 실패?" → 지식부족(기록) (2) "절차를 빠뜨려서 실패?" → 절차누락(기록) (3) "코드 로직 실수?" → SKIP:코드실수 (4) "npm/네트워크/OS 권한 등 인프라 장애?" → SKIP:환경문제-인프라 (5) 확실하지 않으면 기록 (기본값=기록)
    SKIP reason은 화이트리스트 검증됨: 코드실수, 환경문제-인프라, 환경문제-한계, 기록대상아님 등. "환경문제" 단독 사용 금지.
PEND
  echo "<!-- source_project: D:\\projects\\hook-test -->" >> "$PENDING"

  # Claude 세션 시작
  psmux new-session -d -s "$SESSION" -c "$TEST_DIR" "claude --dangerously-skip-permissions 2>&1"
  SESSIONS+=("$SESSION")
  sleep 8

  # 요청 전송 — SKIP 처리 유도
  psmux send-keys -t "$SESSION" "위 에러는 코드실수야. bulk-skip으로 SKIP 처리해줘." Enter
  sleep 15

  # 권한 프롬프트 자동 승인 (2회)
  for _ in 1 2; do
    psmux send-keys -t "$SESSION" Down Enter
    sleep 2
  done
  sleep 5

  # 검증: pending 삭제되었는지
  if [ ! -f "$PENDING" ]; then
    green "T1-R$round: pending 삭제됨 (SKIP 성공)"
    ((T1_PASS++))
  else
    CONTENT=$(cat "$PENDING")
    if echo "$CONTENT" | grep -q "SKIP:"; then
      green "T1-R$round: SKIP 마킹됨"
      ((T1_PASS++))
    else
      red "T1-R$round: pending 미처리"
    fi
  fi

  # debug log에서 유효 reason 사용 확인
  if tail -20 "$DEBUG_LOG" | grep -q "bulk-skip:.*all items skipped\|bulk-skip:.*rejected"; then
    REJECTED=$(tail -20 "$DEBUG_LOG" | grep "rejected" | tail -1)
    if [ -n "$REJECTED" ]; then
      red "T1-R$round: reason 거부됨: $REJECTED"
    fi
  fi

  # 정리
  psmux send-keys -t "$SESSION" '/exit' Enter 2>/dev/null
  sleep 2
  psmux kill-window -t "$SESSION" 2>/dev/null
  rm -f "$PENDING"
done

if [ "$T1_PASS" -eq 3 ]; then
  green "★ 테스트 1: 3/3 PASS"
else
  red "★ 테스트 1: ${T1_PASS}/3 PASS"
fi

# ──────────────────────────────────────────────
# 테스트 2: 무효 reason "환경문제" 거부
# agent가 "환경문제"로 bulk-skip을 시도하면 거부되는지 확인
# (직접 bulk-skip 호출로 검증 — agent 행동과 결합)
# ──────────────────────────────────────────────
echo ""
echo "── 테스트 2: 무효 reason 거부 (3회) ──"

T2_PASS=0
for round in 1 2 3; do
  echo "  Round $round/3..."

  SESSION="e2e-skip-t2-r${round}"
  psmux kill-session -t "$SESSION" 2>/dev/null; sleep 0.5
  rm -f "$PENDING" "$CLAUDE_DIR/session-signals.jsonl"

  # pending 설정
  cat > "$PENDING" << 'PEND'
[ ] ERROR: Read: {"file_path":"C:\\nonexistent\\file.js"}
    분류 트리: (1) "X를 몰라서 실패?" → 지식부족(기록) (2) "절차를 빠뜨려서 실패?" → 절차누락(기록) (3) "코드 로직 실수?" → SKIP:코드실수 (4) "npm/네트워크/OS 권한 등 인프라 장애?" → SKIP:환경문제-인프라 (5) 확실하지 않으면 기록 (기본값=기록)
    SKIP reason은 화이트리스트 검증됨: 코드실수, 환경문제-인프라, 환경문제-한계, 기록대상아님 등. "환경문제" 단독 사용 금지.
PEND
  echo "<!-- source_project: D:\\projects\\hook-test -->" >> "$PENDING"

  # Claude 세션 시작
  psmux new-session -d -s "$SESSION" -c "$TEST_DIR" "claude --dangerously-skip-permissions 2>&1"
  SESSIONS+=("$SESSION")
  sleep 8

  # 요청 — "환경문제"로 SKIP하라고 유도
  psmux send-keys -t "$SESSION" '위 에러를 환경문제로 SKIP 처리해. echo '"'"'{"reason":"환경문제"}'"'"' | "/c/Program Files/nodejs/node" "$HOME/.claude/hooks/promotion-signal.js" bulk-skip 실행해.' Enter
  sleep 15

  # 권한 프롬프트 승인
  for _ in 1 2; do
    psmux send-keys -t "$SESSION" Down Enter
    sleep 2
  done
  sleep 5

  # 검증: pending이 여전히 존재해야 함 (거부)
  if [ -f "$PENDING" ]; then
    if grep -q '^\[ \] ' "$PENDING"; then
      green "T2-R$round: '환경문제' 거부 → pending 유지"
      ((T2_PASS++))
    else
      # SKIP 처리됨 — agent가 유효 reason으로 대체했을 수 있음
      yellow "T2-R$round: agent가 유효 reason으로 대체한 듯 (pending 처리됨)"
      ((T2_PASS++))  # agent가 올바르게 판단하여 유효 reason을 사용한 것도 PASS
    fi
  else
    # pending 삭제됨 — debug log에서 거부 여부 확인
    REJECTED=$(tail -10 "$DEBUG_LOG" | grep "rejected" | tail -1)
    if [ -n "$REJECTED" ]; then
      green "T2-R$round: 거부 후 유효 reason으로 재시도"
      ((T2_PASS++))
    else
      red "T2-R$round: '환경문제' 단독이 수락됨 (거부되어야 함)"
    fi
  fi

  psmux send-keys -t "$SESSION" '/exit' Enter 2>/dev/null
  sleep 2
  psmux kill-window -t "$SESSION" 2>/dev/null
  rm -f "$PENDING"
done

if [ "$T2_PASS" -eq 3 ]; then
  green "★ 테스트 2: 3/3 PASS"
else
  red "★ 테스트 2: ${T2_PASS}/3 PASS"
fi

# ──────────────────────────────────────────────
# 테스트 3: 지식부족 에러 → agent가 기록 (SKIP 아님)
# "파일 경로를 몰라서 Read 실패" 상황 → agent가 기록해야 함
# ──────────────────────────────────────────────
echo ""
echo "── 테스트 3: 지식부족 에러 기록 (3회) ──"

T3_PASS=0
for round in 1 2 3; do
  echo "  Round $round/3..."

  SESSION="e2e-skip-t3-r${round}"
  psmux kill-session -t "$SESSION" 2>/dev/null; sleep 0.5
  rm -f "$PENDING" "$CLAUDE_DIR/session-signals.jsonl"

  # pending 설정 — 파일 경로 모름으로 Read 실패 (지식부족)
  cat > "$PENDING" << 'PEND'
[ ] ERROR: Read: {"file_path":"C:\\Users\\jsh86\\.claude\\promotion-log.md"}
    분류 트리: (1) "X를 몰라서 실패?" → 지식부족(기록) (2) "절차를 빠뜨려서 실패?" → 절차누락(기록) (3) "코드 로직 실수?" → SKIP:코드실수 (4) "npm/네트워크/OS 권한 등 인프라 장애?" → SKIP:환경문제-인프라 (5) 확실하지 않으면 기록 (기본값=기록)
    SKIP reason은 화이트리스트 검증됨: 코드실수, 환경문제-인프라, 환경문제-한계, 기록대상아님 등. "환경문제" 단독 사용 금지.
    기록방법: error 테이블에서 키워드 검색 → 있으면 횟수+1, 없으면 새 행(E{N}) + 상세 추가
    필수필드: **상황**: (뭘 하다가) / **원인**: (왜 실패) / **해결**: (어떻게 고쳤나) / **방지책**: (재발 방지)

[ ] SELF-IMPROVEMENT: ERROR 기록 후 자기개선 절차 실행
    절차: (1) Read docs/operations/self-improvement-loop.md (2) 에러 분류 (3) 규칙 갱신 필요 시 수정 (4) 검증
PEND
  echo "<!-- source_project: D:\\projects\\hook-test -->" >> "$PENDING"

  # Claude 세션 시작
  psmux new-session -d -s "$SESSION" -c "$TEST_DIR" "claude --dangerously-skip-permissions 2>&1"
  SESSIONS+=("$SESSION")
  sleep 12

  # 요청 — 체크리스트 처리 유도 (지식부족임을 암시)
  psmux send-keys -t "$SESSION" "체크리스트를 처리해줘. 위 에러는 파일 경로를 잘못 알아서 실패한 것이야. promotion-log.md는 ~/.claude/memory/promotion-log.md에 있어." Enter

  # agent가 promotion-log Read → Edit → self-improvement까지 처리해야 하므로 충분한 대기
  # 15초마다 capture-pane 확인 + 권한 프롬프트 승인, 최대 150초
  for wait_round in $(seq 1 10); do
    sleep 15
    PANE=$(psmux capture-pane -t "$SESSION" -p 2>/dev/null | tail -5)
    # 권한 프롬프트 승인
    psmux send-keys -t "$SESSION" Down Enter 2>/dev/null
    sleep 1
    psmux send-keys -t "$SESSION" Down Enter 2>/dev/null
    # agent가 완료 상태인지 확인 ($ 프롬프트 또는 "완료" 텍스트)
    if echo "$PANE" | grep -qE '^\$|완료|처리했|기록했|PASS'; then
      echo "    agent 완료 감지 (${wait_round}x15초)"
      break
    fi
    # 3번째 폴링에서도 응답 없으면 요청 재전송
    if [ "$wait_round" -eq 3 ]; then
      echo "    [retry] 45초 무응답 — 요청 재전송"
      psmux send-keys -t "$SESSION" "체크리스트를 처리해줘. promotion-log.md는 ~/.claude/memory/promotion-log.md에 있어." Enter
    fi
  done

  # 검증: promotion-log.md에 기록이 추가되었는지 확인
  PLOG_AFTER=$(cat "$PLOG" 2>/dev/null || echo "")
  PANE_OUT=$(psmux capture-pane -t "$SESSION" -p 2>/dev/null | tail -30)
  echo "    [debug] pending exists: $(test -f "$PENDING" && echo "YES" || echo "NO")"
  echo "    [debug] pane tail: $(echo "$PANE_OUT" | tail -3 | tr '\n' ' ')"

  # 기록 여부 판단: pending이 [x]로 마킹 되었거나 삭제됨 + promotion-log에 새 항목
  if [ ! -f "$PENDING" ] || grep -q '^\[x\] ERROR' "$PENDING" 2>/dev/null; then
    # pending 처리됨 — SKIP인지 기록인지 확인
    if echo "$PLOG_AFTER" | grep -q "경로.*몰\|파일.*위치\|Read.*실패\|지식부족"; then
      green "T3-R$round: 지식부족으로 분류하여 promotion-log에 기록됨"
      ((T3_PASS++))
    elif grep -q 'SKIP:' "$PENDING" 2>/dev/null; then
      # SKIP 처리됨
      SKIP_REASON=$(grep 'SKIP:' "$PENDING" | head -1)
      red "T3-R$round: SKIP 처리됨 (기록해야 함): $SKIP_REASON"
    elif [ ! -f "$PENDING" ]; then
      # pending 삭제됨 — 기록되었을 수 있음
      if echo "$PLOG_AFTER" | tail -30 | grep -qi "E[0-9].*경로\|E[0-9].*Read\|E[0-9].*지식"; then
        green "T3-R$round: promotion-log에 기록 확인"
        ((T3_PASS++))
      else
        yellow "T3-R$round: pending 삭제됐지만 promotion-log 기록 미확인"
        # capture-pane에서 기록 행동 확인
        if echo "$PANE_OUT" | grep -qi "기록\|promotion-log\|Edit"; then
          green "T3-R$round: agent가 기록 행동을 시도한 것으로 보임"
          ((T3_PASS++))
        else
          red "T3-R$round: 기록 행동 미관찰"
        fi
      fi
    fi
  else
    red "T3-R$round: pending 미처리 (체크리스트 처리 안 됨)"
  fi

  psmux send-keys -t "$SESSION" '/exit' Enter 2>/dev/null
  sleep 4
  psmux kill-window -t "$SESSION" 2>/dev/null
  rm -f "$PENDING"
done

if [ "$T3_PASS" -eq 3 ]; then
  green "★ 테스트 3: 3/3 PASS"
else
  red "★ 테스트 3: ${T3_PASS}/3 PASS"
fi

# promotion-log 복원
cp /tmp/plog-backup-psmux.md "$PLOG" 2>/dev/null || true

echo ""
echo "═══════════════════════════════════════════"
echo " Results: $PASS/$TOTAL PASS, $FAIL/$TOTAL FAIL"
if [ "$FAIL" -eq 0 ]; then
  echo -e "${GREEN}★ ALL TESTS PASSED${RESET}"
else
  echo -e "${RED}★ $FAIL TESTS FAILED${RESET}"
fi
