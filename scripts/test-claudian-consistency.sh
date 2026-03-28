#!/bin/bash
# A5. test-claudian-consistency.sh
# 목적: promotion-signal.js의 주요 모드에 isClaudianSession() 체크가 있는지 검증

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
SCRIPT="$CLAUDE_DIR/hooks/promotion-signal.js"
PASS=0
FAIL=0

green() { echo -e "\033[32m✓ $1\033[0m"; }
red()   { echo -e "\033[31m✗ $1\033[0m"; }

# Claudian skip이 반드시 필요한 모드들
MODES=("guard" "inject" "analyze" "agent-review")

echo "═══════════════════════════════════════════"
echo " A5: Claudian 세션 스킵 일관성 검증"
echo "═══════════════════════════════════════════"

if [ ! -f "$SCRIPT" ]; then
  red "스크립트 파일을 찾을 수 없습니다: $SCRIPT"
  exit 1
fi

for mode in "${MODES[@]}"; do
  # awk를 사용하여 case 'mode': 부터 break; 또는 case 까지의 블록 추출
  # 블록 내에서 isClaudianSession 문자열이 있는지 확인
  HAS_CHECK=$(awk "/case '${mode}':/,/break;/" "$SCRIPT" | grep -c "isClaudianSession" || true)
  
  if [ "$HAS_CHECK" -gt 0 ]; then
    green "모드 '${mode}': isClaudianSession() 체크 포함됨"
    ((PASS++))
  else
    red "모드 '${mode}': isClaudianSession() 체크 누락!"
    ((FAIL++))
  fi
done

if [ "$FAIL" -eq 0 ]; then
  green "모든 필수 모드에 세션 스킵 로직이 구현되어 있습니다."
  exit 0
else
  red "준수 위반 $FAIL 건 발견."
  exit 1
fi
