#!/bin/bash
# 로그 기록 절차 + 품질 검증 E2E 테스트
# 사용법: cd /d/projects/hook-test && bash /d/projects/Obsidian/scripts/test-log-quality.sh
#
# 테스트 항목:
#   Phase 1: 체크리스트 생성 시 필수 필드 가이드 포함 여부
#   Phase 2: unlock log.promotion-verify — promotion-log 미수정 시 재삽입
#   Phase 3: unlock log.quality-check — 품질 부족 시 재삽입
#   Phase 4: unlock — 품질 충족 시 정상 해제

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
SIGNAL_FILE="$CLAUDE_DIR/session-signals.jsonl"
PENDING_FILE="$CLAUDE_DIR/pending-promotion.txt"
PROMOTION_LOG="$CLAUDE_DIR/memory/promotion-log.md"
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

check_not() {
  local desc="$1" file="$2" pattern="$3"
  if ! grep -q "$pattern" "$file" 2>/dev/null; then
    green "$desc"
    ((PASS++))
  else
    red "$desc — pattern '$pattern' found (should not exist)"
    ((FAIL++))
  fi
}

echo "═══════════════════════════════════════════"
echo " 로그 기록 절차 + 품질 검증 테스트"
echo "═══════════════════════════════════════════"
echo ""

# 백업
cp "$PENDING_FILE" /tmp/pending-backup.txt 2>/dev/null || true
cp "$PROMOTION_LOG" /tmp/promotion-log-backup.md 2>/dev/null || true

# ── Phase 1: 체크리스트 생성 시 필수 필드 가이드 ──

echo "── Phase 1: 체크리스트 필수 필드 가이드 ──"

# 1-1. ERROR 체크리스트에 필수필드 가이드 포함
# analyze는 isClaudianSession() skip하므로, 비-Claudian CWD에서 실행
> "$SIGNAL_FILE"
echo '{"type":"error","ts":"2026-03-25T10:00:00Z","tool":"Bash","input":"bad command"}' >> "$SIGNAL_FILE"
(cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null)
check "1-1 ERROR 체크리스트에 필수필드 가이드" "$PENDING_FILE" "필수필드.*상황.*원인.*해결.*방지책"

# 1-2. REQUEST 체크리스트에 필수필드 가이드
> "$SIGNAL_FILE"
echo '{"type":"request","ts":"2026-03-25T10:00:00Z","path":"docs/domain/test.md"}' >> "$SIGNAL_FILE"
(cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null)
check "1-2 REQUEST 체크리스트에 필수필드 가이드" "$PENDING_FILE" "필수필드.*요청 원문.*고정 부분"

# 1-3. PATTERN 체크리스트에 필수필드 가이드
> "$SIGNAL_FILE"
echo '{"type":"output","ts":"2026-03-25T10:00:00Z","tool":"Write","path":"a.ts"}' >> "$SIGNAL_FILE"
echo '{"type":"output","ts":"2026-03-25T10:00:01Z","tool":"Edit","path":"b.ts"}' >> "$SIGNAL_FILE"
echo '{"type":"output","ts":"2026-03-25T10:00:02Z","tool":"Edit","path":"c.ts"}' >> "$SIGNAL_FILE"
(cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null)
check "1-3 PATTERN 체크리스트에 필수필드 가이드" "$PENDING_FILE" "필수필드.*작업 목적.*수행 단계"

echo ""

# ── Phase 2: log.promotion-verify — promotion-log 미수정 시 재삽입 ──

echo "── Phase 2: log.promotion-verify promotion-log 미수정 시 재삽입 ──"

# pending에 [x] ERROR 설정, promotion-log는 오래된 상태
echo '[x] ERROR: test error' > "$PENDING_FILE"
touch -t 202601010000 "$PROMOTION_LOG" 2>/dev/null || true
echo '{"tool_input":{"file_path":"'"$PENDING_FILE"'"}}' | node "$SCRIPT" unlock 2>/dev/null
check "2-1 log.promotion-verify: promotion-log 미수정 → PROMOTION-LOG 재삽입" "$PENDING_FILE" "PROMOTION-LOG"
check "2-1 메트릭 기록" "$METRICS_FILE" "promotion-log-not-edited"

echo ""

# ── Phase 3: log.quality-check — 품질 부족 시 재삽입 ──

echo "── Phase 3: log.quality-check 품질 부족 시 재삽입 ──"

# promotion-log에 필수필드 없는 빈 기록 추가
# 먼저 pending 초기화 + promotion-log를 최근 수정 상태로
echo '[x] ERROR: test error' > "$PENDING_FILE"
# promotion-log 끝에 빈 기록 추가 (필수필드 없이)
echo -e "\n### E99. test-빈기록\n빈 내용" >> "$PROMOTION_LOG"
# touch로 최근 수정
touch "$PROMOTION_LOG"
echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null
check "3-1 log.quality-check: 품질 부족 → LOG-QUALITY 재삽입" "$PENDING_FILE" "LOG-QUALITY"
check "3-1 메트릭 기록" "$METRICS_FILE" "log-quality-fail"

echo ""

# ── Phase 4: 품질 충족 시 정상 해제 ──

echo "── Phase 4: 품질 충족 시 정상 해제 ──"

echo '[x] ERROR: test error' > "$PENDING_FILE"
# promotion-log 끝에 필수필드 포함 기록 추가
cat >> "$PROMOTION_LOG" << 'LOGEOF'

### E98. test-품질충족
**상황**: 테스트용 에러 상황으로 충분한 길이의 설명입니다
**원인**: 테스트 원인으로 충분한 길이의 설명입니다
**해결**: 테스트 해결 방법으로 충분한 길이의 설명입니다
**방지책**: 규칙 파일에 검증 절차를 추가하여 재발 방지
**다음 감사 확인 기준**: 동일 ERROR 미재발 + test-log-quality.sh 9/9 유지 확인
LOGEOF
touch "$PROMOTION_LOG"
echo '{"tool_input":{"file_path":"'"$PROMOTION_LOG"'"}}' | node "$SCRIPT" unlock 2>/dev/null
check "4-1 품질 충족 → unlock 성공" "$DEBUG_LOG" "All items checked"
# pending 파일이 삭제되었는지
if [ ! -f "$PENDING_FILE" ] || [ ! -s "$PENDING_FILE" ]; then
  green "4-2 pending 파일 삭제됨"
  ((PASS++))
else
  # pending 파일 존재하지만 [ ] 없으면 OK (빈 파일)
  if ! grep -q '^\[ \]' "$PENDING_FILE" 2>/dev/null; then
    green "4-2 pending 미완료 항목 없음"
    ((PASS++))
  else
    red "4-2 pending 파일에 미완료 항목 남음: $(cat $PENDING_FILE)"
    ((FAIL++))
  fi
fi

echo ""

# ── 복원 ──

# 테스트 기록 제거 (E98, E99)
if [ -f /tmp/promotion-log-backup.md ]; then
  cp /tmp/promotion-log-backup.md "$PROMOTION_LOG"
fi
if [ -f /tmp/pending-backup.txt ]; then
  cp /tmp/pending-backup.txt "$PENDING_FILE"
else
  > "$PENDING_FILE"
fi

# ── 결과 ──

echo "═══════════════════════════════════════════"
echo " 최종: PASS=$PASS, FAIL=$FAIL"
if [ "$FAIL" -eq 0 ]; then
  green "ALL PASS"
else
  red "$FAIL 건 실패"
fi
echo "═══════════════════════════════════════════"
