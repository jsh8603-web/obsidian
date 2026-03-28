#!/bin/bash
# SKIP reason 화이트리스트 검증 E2E 테스트
#
# 테스트 대상:
#   - bulk-skip reason 화이트리스트 (유효/무효 reason 검증)
#   - "환경문제" 단독 사용 금지
#   - 의사결정 트리가 체크리스트에 포함되는지
#   - promotion-log.md 경로가 체크리스트에 명시되는지
#
# 사용법: bash /d/projects/Obsidian/scripts/test-skip-validation.sh

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
PENDING_FILE="$CLAUDE_DIR/pending-promotion.txt"
SIGNAL_FILE="$CLAUDE_DIR/session-signals.jsonl"
METRICS_FILE="$CLAUDE_DIR/hook-metrics.jsonl"
SCRIPT="$CLAUDE_DIR/hooks/promotion-signal.js"
NODE="/c/Program Files/nodejs/node"
PASS=0
FAIL=0
TOTAL=0

green() { echo -e "\033[32m✓ $1\033[0m"; ((PASS++)); ((TOTAL++)); }
red()   { echo -e "\033[31m✗ $1\033[0m"; ((FAIL++)); ((TOTAL++)); }

backup() {
  cp "$PENDING_FILE" /tmp/pending-backup-sv.txt 2>/dev/null || true
  cp "$SIGNAL_FILE" /tmp/signals-backup-sv.jsonl 2>/dev/null || true
  cp "$METRICS_FILE" /tmp/metrics-backup-sv.jsonl 2>/dev/null || true
}

restore() {
  rm -f "$PENDING_FILE" "$SIGNAL_FILE"
  cp /tmp/pending-backup-sv.txt "$PENDING_FILE" 2>/dev/null || true
  cp /tmp/signals-backup-sv.jsonl "$SIGNAL_FILE" 2>/dev/null || true
  cp /tmp/metrics-backup-sv.jsonl "$METRICS_FILE" 2>/dev/null || true
}

make_pending() {
  echo "[ ] ERROR: test-skip-validation-item" > "$PENDING_FILE"
  echo "<!-- source_project: D:\projects\Obsidian -->" >> "$PENDING_FILE"
}

echo "=== SKIP Reason Validation E2E Tests ==="
echo ""
backup

# ────────────────────────────────────────────
# Section A: 화이트리스트 검증 — 유효 reason
# ────────────────────────────────────────────
echo "--- Section A: 유효 reason 수락 ---"

VALID_REASONS=("코드실수" "환경문제-인프라" "환경문제-한계" "질문/설명" "단순Read→Edit" "단순설치" "기록대상아님" "프로젝트자체기록" "이전세션잔여" "테스트부산물")

for reason in "${VALID_REASONS[@]}"; do
  make_pending
  echo "{\"reason\":\"$reason\"}" | "$NODE" "$SCRIPT" bulk-skip > /dev/null 2>&1
  if [ ! -f "$PENDING_FILE" ]; then
    green "A: '$reason' 수락 → pending 삭제됨"
  else
    red "A: '$reason' 수락되어야 하는데 pending 남아있음"
    rm -f "$PENDING_FILE"
  fi
done

# "환경문제-인프라 — npm 타임아웃" 같은 상세 설명 형식
make_pending
echo '{"reason":"환경문제-인프라 — npm 타임아웃"}' | "$NODE" "$SCRIPT" bulk-skip > /dev/null 2>&1
if [ ! -f "$PENDING_FILE" ]; then
  green "A: '환경문제-인프라 — 상세설명' 수락"
else
  red "A: '환경문제-인프라 — 상세설명' 거부됨 (수락되어야 함)"
  rm -f "$PENDING_FILE"
fi

# ────────────────────────────────────────────
# Section B: 화이트리스트 검증 — 무효 reason
# ────────────────────────────────────────────
echo ""
echo "--- Section B: 무효 reason 거부 ---"

INVALID_REASONS=("환경문제" "아무거나" "그냥" "환경" "SKIP" "없음" "환경문제 npm충돌")

for reason in "${INVALID_REASONS[@]}"; do
  make_pending
  RESULT=$(echo "{\"reason\":\"$reason\"}" | "$NODE" "$SCRIPT" bulk-skip 2>&1)
  if [ -f "$PENDING_FILE" ]; then
    # reason 거부 메시지 확인
    if echo "$RESULT" | grep -q "거부"; then
      green "B: '$reason' 거부 + 에러 메시지 반환"
    else
      green "B: '$reason' 거부 (pending 유지)"
    fi
    rm -f "$PENDING_FILE"
  else
    red "B: '$reason' 거부되어야 하는데 pending 삭제됨"
  fi
done

# ────────────────────────────────────────────
# Section C: "환경문제" 단독 사용 시 구체적 에러 메시지
# ────────────────────────────────────────────
echo ""
echo "--- Section C: 환경문제 단독 사용 에러 메시지 ---"

make_pending
RESULT=$(echo '{"reason":"환경문제"}' | "$NODE" "$SCRIPT" bulk-skip 2>&1)
if echo "$RESULT" | grep -q "하위 유형 명시"; then
  green "C: '환경문제' 거부 시 '하위 유형 명시' 안내 포함"
else
  red "C: '환경문제' 거부 메시지에 '하위 유형 명시' 안내 없음"
fi
rm -f "$PENDING_FILE"

if echo "$RESULT" | grep -q "환경문제-인프라"; then
  green "C: 거부 메시지에 '환경문제-인프라' 대안 포함"
else
  red "C: 거부 메시지에 '환경문제-인프라' 대안 없음"
fi

# ────────────────────────────────────────────
# Section D: 개별 사유 모드 (skips 배열) 검증
# ────────────────────────────────────────────
echo ""
echo "--- Section D: 개별 사유 모드 ---"

# 유효 + 무효 혼재 시 유효만 처리, 무효는 거부
echo -e "[ ] ERROR: item-1\n[ ] REQUEST: item-2\n<!-- source_project: D:\projects\Obsidian -->" > "$PENDING_FILE"
RESULT=$(echo '{"skips":[{"line":"ERROR","reason":"코드실수"},{"line":"REQUEST","reason":"환경문제"}]}' | "$NODE" "$SCRIPT" bulk-skip 2>&1)
CONTENT=$(cat "$PENDING_FILE" 2>/dev/null || echo "")
if echo "$CONTENT" | grep -q "SKIP: 코드실수"; then
  green "D: 유효 reason '코드실수' 적용됨"
else
  red "D: 유효 reason '코드실수' 적용 안 됨"
fi
if echo "$CONTENT" | grep -q "^\[ \] REQUEST"; then
  green "D: 무효 reason '환경문제' 거부 → REQUEST 항목 유지"
else
  red "D: 무효 reason '환경문제'가 수락됨 (거부되어야 함)"
fi
rm -f "$PENDING_FILE"

# ────────────────────────────────────────────
# Section E: analyze 모드 — 체크리스트 텍스트 검증
# ────────────────────────────────────────────
echo ""
echo "--- Section E: 체크리스트 텍스트 내용 ---"

# error 시그널 생성 (non-Claudian 디렉토리에서 실행해야 analyze가 skip 안 됨)
rm -f "$SIGNAL_FILE" "$PENDING_FILE"
echo '{"type":"error","ts":"2026-03-26T00:00:00Z","tool":"Read","input":"test-file.js"}' > "$SIGNAL_FILE"

# analyze 모드 실행 — /tmp에서 실행 (isClaudianSession 우회)
echo '{}' | (cd /tmp && "$NODE" "$SCRIPT" analyze) > /dev/null 2>&1

if [ -f "$PENDING_FILE" ]; then
  PEND=$(cat "$PENDING_FILE")

  # E1: 의사결정 트리 포함
  if echo "$PEND" | grep -q "몰라서 실패"; then
    green "E1: 의사결정 트리 포함 ('X를 몰라서 실패?')"
  else
    red "E1: 의사결정 트리 미포함"
  fi

  # E2: 화이트리스트 안내 포함
  if echo "$PEND" | grep -q "화이트리스트"; then
    green "E2: SKIP reason 화이트리스트 안내 포함"
  else
    red "E2: SKIP reason 화이트리스트 안내 미포함"
  fi

  # E3: "환경문제" 단독 사용 금지 안내
  if echo "$PEND" | grep -q "단독.*금지\|단독 사용 금지"; then
    green "E3: '환경문제 단독 사용 금지' 안내 포함"
  else
    red "E3: '환경문제 단독 사용 금지' 안내 미포함"
  fi

  # E4: promotion-log.md 경로 명시
  if echo "$PEND" | grep -q "memory/promotion-log.md"; then
    green "E4: promotion-log.md 경로(~/.claude/memory/) 명시됨"
  else
    red "E4: promotion-log.md 경로 미명시"
  fi

  # E5: 기본값=기록 안내
  if echo "$PEND" | grep -q "기본값.*기록\|확실하지 않으면.*기록"; then
    green "E5: '확실하지 않으면 기록' 기본값 안내 포함"
  else
    red "E5: '확실하지 않으면 기록' 기본값 안내 미포함"
  fi
else
  red "E: analyze 후 pending 파일 미생성"
fi

# ────────────────────────────────────────────
# Section F: inject 모드 — 경로 명시 검증
# ────────────────────────────────────────────
echo ""
echo "--- Section F: inject 모드 경로 명시 ---"

# pending에 미처리 항목 설정 — /d/projects/profile에서 실행 (non-Claudian + 실제 경로)
INJECT_DIR="/d/projects/profile"
if [ -d "$INJECT_DIR" ]; then
  INJECT_SRC="D:\\projects\\profile"
  echo -e "[ ] ERROR: test-inject\n<!-- source_project: $INJECT_SRC -->" > "$PENDING_FILE"
  INJECT_RESULT=$(cd "$INJECT_DIR" && echo '{"prompt":"테스트"}' | "$NODE" "$SCRIPT" inject 2>&1)
else
  # fallback: source_project 없이 테스트
  echo -e "[ ] ERROR: test-inject" > "$PENDING_FILE"
  INJECT_RESULT=$(cd /tmp && echo '{"prompt":"테스트"}' | "$NODE" "$SCRIPT" inject 2>&1)
fi

if echo "$INJECT_RESULT" | grep -q "memory/promotion-log.md"; then
  green "F1: inject 메시지에 promotion-log.md 경로 명시됨"
else
  red "F1: inject 메시지에 promotion-log.md 경로 미명시"
fi

if echo "$INJECT_RESULT" | grep -q "화이트리스트\|허용된사유"; then
  green "F2: inject 메시지에 SKIP reason 화이트리스트 안내 포함"
else
  red "F2: inject 메시지에 SKIP reason 화이트리스트 안내 미포함"
fi

# ────────────────────────────────────────────
# 정리 및 결과
# ────────────────────────────────────────────
echo ""
restore

echo "==========================="
echo "Results: $PASS/$TOTAL PASS, $FAIL/$TOTAL FAIL"
if [ "$FAIL" -eq 0 ]; then
  echo -e "\033[32m★ ALL TESTS PASSED\033[0m"
else
  echo -e "\033[31m★ $FAIL TESTS FAILED\033[0m"
fi
