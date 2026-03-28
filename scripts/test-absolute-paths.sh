#!/bin/bash
# A1. test-absolute-paths.sh
# 목적: ~/.claude/ 하위 모든 .md에서 상대경로 참조를 검출
# 규칙: 모든 내부 링크는 ~/ 로 시작하는 절대경로여야 함 (URL, 앵커 제외)

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
PASS=0
FAIL=0

green() { echo -e "\033[32m✓ $1\033[0m"; }
red()   { echo -e "\033[31m✗ $1\033[0m"; }

echo "═══════════════════════════════════════════"
echo " A1: 절대경로 참조 검증 (~/.claude)"
echo "═══════════════════════════════════════════"

# 검사 대상 파일 (archive, backup, plugins, projects/*/memory 제외)
FILES=$(find "$CLAUDE_DIR" -name "*.md" \
  -not -path "*/archive/*" \
  -not -path "*/memory.bak/*" \
  -not -path "*/plugins/*" \
  -not -path "*/projects/*/memory/*" \
  -not -path "*/.agents/*" \
  -not -path "*/agents.bak/*")

for file in $FILES; do
  # 상대경로 패턴: ]( 포함 줄에서 절대경로/URL/앵커를 제외한 상대경로 추출
  REL_PATHS=$(grep -n '\](' "$file" | grep -v '\](~/' | grep -v '\](http' | grep -v '\](#' | grep -v '\](file:' | grep -v '\](/' || true)
  
  # 코드 블록 내부 제외 로직 (단순 grep으로는 한계가 있어 한 줄씩 체크)
  if [ -n "$REL_PATHS" ]; then
    # 파일 내 모든 상대경로 후보에 대해 코드블록 밖인지 확인
    while IFS= read -r line; do
      LNUM=$(echo "$line" | cut -d: -f1)
      CONTENT=$(echo "$line" | cut -d: -f2-)
      
      # 해당 줄이 ``` 사이가 아닌지 대략적 확인 (정밀 확인은 awk 필요)
      # 여기서는 단순 보고 후 수동 확인 권장 또는 grep 강화
      red "상대경로 발견: $file:$LNUM -> $CONTENT"
      ((FAIL++))
    done <<< "$REL_PATHS"
  fi
done

if [ "$FAIL" -eq 0 ]; then
  green "모든 .md 파일이 절대경로(~/...)를 사용 중입니다."
  exit 0
else
  red "총 $FAIL 건의 상대경로가 발견되었습니다."
  exit 1
fi
