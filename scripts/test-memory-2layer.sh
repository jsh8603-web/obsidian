#!/bin/bash
# A2. test-memory-2layer.sh
# 목적: 30줄 초과 memory 파일이 전문 포인터 + archive를 갖췄는지 검증
# 대상: ~/.claude/memory/**/*.md (MEMORY.md, promotion-log.md 제외)

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
MEM_DIR="$CLAUDE_DIR/memory"
PASS=0
FAIL=0

green() { echo -e "\033[32m✓ $1\033[0m"; }
red()   { echo -e "\033[31m✗ $1\033[0m"; }

echo "═══════════════════════════════════════════"
echo " A2: 메모리 2계층 준수 검증 (30줄+ 파일)"
echo "═══════════════════════════════════════════"

# 대상 파일 목록
FILES=$(find "$MEM_DIR" -name "*.md" | grep -vE "MEMORY.md|promotion-log.md")

for file in $FILES; do
  LCOUNT=$(wc -l < "$file")
  
  if [ "$LCOUNT" -gt 30 ]; then
    # 1. 전문/archive 포인터 확인
    POINTER=$(grep -E "전문|docs/archive" "$file" || true)
    if [ -z "$POINTER" ]; then
      red "내용 과다( ${LCOUNT}줄) & 포인터 없음: $(basename "$file")"
      ((FAIL++))
      continue
    fi
    
    # 2. archive 파일 존재 확인
    # 포인터에서 경로 추출 (~/.claude/...md)
    ARCH_PATH=$(echo "$POINTER" | grep -oP "~/.claude/[^\s\)]+\.md" | head -1 | sed "s|~/.claude|$CLAUDE_DIR|")
    
    if [ -n "$ARCH_PATH" ] && [ -f "$ARCH_PATH" ]; then
      green "통과: $(basename "$file") (${LCOUNT}줄, archive 연결됨)"
      ((PASS++))
    else
      red "archive 파일 누락: $(basename "$file") -> $ARCH_PATH"
      ((FAIL++))
    fi
  else
    # 30줄 이하는 통과
    ((PASS++))
  fi
done

if [ "$FAIL" -eq 0 ]; then
  green "모든 긴 메모리 파일이 2계층 구조를 준수합니다."
  exit 0
else
  red "준수 위반 $FAIL 건 발견."
  exit 1
fi
