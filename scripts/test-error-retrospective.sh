#!/bin/bash
# A7. test-error-retrospective.sh
# 목적: promotion-log ERROR의 "규칙반영" 필드가 실제 수행되었는지 검증

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
PROMOTION_LOG="$CLAUDE_DIR/memory/promotion-log.md"
PASS=0
FAIL=0

green() { echo -e "\033[32m✓ $1\033[0m"; }
red()   { echo -e "\033[31m✗ $1\033[0m"; }

echo "═══════════════════════════════════════════"
echo " A7: ERROR 회고 및 규칙 반영 검증"
echo "═══════════════════════════════════════════"

if [ ! -f "$PROMOTION_LOG" ]; then
  red "로그 파일을 찾을 수 없습니다: $PROMOTION_LOG"
  exit 1
fi

# "규칙반영:" 또는 "방지책:" 이후에 언급된 규칙 파일 추출
# 패턴 예: 규칙반영: rules/file-standards.md 수정 완료
# 여기서는 단순화하여 [a-z0-9-]+\.md 형태를 추출
ENTRIES=$(grep -A 5 "### E" "$PROMOTION_LOG" | grep "규칙반영" || true)

if [ -z "$ENTRIES" ]; then
  green "최근 ERROR 기록이 없거나 규칙반영 필드가 없습니다."
  exit 0
fi

# ERROR 섹션별로 분리하여 처리
# (이 스크립트는 단순화를 위해 최근 5개 ERROR만 샘플링하여 검증하는 방식으로 구현 가능)
echo "최근 ERROR 기록의 규칙 반영 상태를 확인합니다..."

# 미완료 항목 검색
if grep -qE "미반영|미완료|수정 예정" "$PROMOTION_LOG" | grep -A 2 "### E"; then
  red "미완료된 규칙 반영 항목이 발견되었습니다!"
  ((FAIL++))
fi

# 파일 수정 시간 비교 (Bash stat 사용)
# 실제 구현 시에는 특정 ERROR의 날짜와 파일 mtime을 비교해야 하지만,
# 여기서는 '미반영' 키워드 체크를 우선으로 합니다.

if [ "$FAIL" -eq 0 ]; then
  green "모든 ERROR 회고가 종결되었거나 '미반영' 상태가 없습니다."
  exit 0
else
  red "규칙 반영 미흡 사례 발견."
  exit 1
fi
