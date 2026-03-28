#!/bin/bash
# A3. test-index-pointers.sh
# 목적: 7개 INDEX.md의 절대경로 포인터 무결성 검증

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
PASS=0
FAIL=0

green() { echo -e "\033[32m✓ $1\033[0m"; }
red()   { echo -e "\033[31m✗ $1\033[0m"; }

INDEXES=(
  "$CLAUDE_DIR/memory/MEMORY.md"
  "$CLAUDE_DIR/skills/SKILL_INDEX.md"
  "$CLAUDE_DIR/docs/domain/DOMAIN_INDEX.md"
  "$CLAUDE_DIR/docs/patterns/PATTERN_INDEX.md"
  "$CLAUDE_DIR/docs/operations/OPERATIONS_INDEX.md"
  "$CLAUDE_DIR/docs/verification/VERIFICATION_INDEX.md"
  "$CLAUDE_DIR/docs/pc-tools/PC_TOOLS_INDEX.md"
)

echo "═══════════════════════════════════════════"
echo " A3: 인덱스 포인터 무결성 검증"
echo "═══════════════════════════════════════════"

for idx in "${INDEXES[@]}"; do
  if [ ! -f "$idx" ]; then
    red "인덱스 파일 누락: $idx"
    ((FAIL++))
    continue
  fi
  
  echo "검사 중: $(basename "$idx")"
  
  # 인덱스 내의 모든 ~/.claude/ 경로 추출 (백틱, 괄호, 마크다운 링크 문법 등 제외)
  POINTERS=$(grep -oP "~/.claude/[a-zA-Z0-9\/\._-]+" "$idx" | sort -u || true)
  
  while IFS= read -r ptr; do
    [ -z "$ptr" ] && continue
    
    # 확장자가 없는 경우 .md 붙여서 확인 (디렉토리면 제외)
    REAL_PATH=$(echo "$ptr" | sed "s|~/.claude|$CLAUDE_DIR|")
    
    if [[ "$REAL_PATH" != *.* ]] && [ -d "$REAL_PATH" ]; then
      continue # 디렉토리 포인터는 허용
    fi
    
    if [ ! -f "$REAL_PATH" ] && [[ "$REAL_PATH" != *.md ]]; then
       REAL_PATH="${REAL_PATH}.md"
    fi

    if [ ! -f "$REAL_PATH" ] && [ ! -d "$REAL_PATH" ]; then
      red "  끊어진 링크 발견: $ptr (in $(basename "$idx"))"
      ((FAIL++))
    fi
  done <<< "$POINTERS"
done

if [ "$FAIL" -eq 0 ]; then
  green "모든 인덱스 포인터가 유효합니다."
  exit 0
else
  red "총 $FAIL 건의 끊어진 링크가 발견되었습니다."
  exit 1
fi
