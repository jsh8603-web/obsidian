#!/bin/bash
# A6. test-soft-hard-sync.sh
# 목적: 소프트 규칙(MD)과 하드 가드(hook)의 동기화 상태 검증

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
RULES_DIR="$CLAUDE_DIR/rules"
SETTINGS="$CLAUDE_DIR/settings.json"
REVIEW_FILE="$CLAUDE_DIR/docs/operations/hook-guard-review.md"
PASS=0
FAIL=0
WARN=0

green() { echo -e "\033[32m✓ $1\033[0m"; }
red()   { echo -e "\033[31m✗ $1\033[0m"; }
yellow(){ echo -e "\033[33m! $1\033[0m"; }

echo "═══════════════════════════════════════════"
echo " A6: 소프트(MD) + 하드(Hook) 동기화 검증"
echo "═══════════════════════════════════════════"

# 방향 1: 규칙 문서에 Hook 테이블 존재 여부
echo "--- 방향 1: 규칙 문서 내 Hook 테이블 점검 ---"
for rule in "$RULES_DIR"/*.md; do
  [ -e "$rule" ] || continue
  if ! grep -qE "Hook/Guard|자동 강제" "$rule"; then
    yellow "Hook 테이블 누락(권장): $(basename "$rule")"
    ((WARN++))
  else
    green "Hook 테이블 존재: $(basename "$rule")"
    ((PASS++))
  fi
done

# 방향 2: Hook 레지스트리와 실제 파일 연결
echo "--- 방향 2: Hook 레지스트리(hook-guard-review.md) 점검 ---"
if [ -f "$REVIEW_FILE" ]; then
  # 레지스트리에 언급된 규칙 파일들이 실제 존재하는지 확인
  REFERENCED_RULES=$(grep -oP "[a-z0-9-]+\.md" "$REVIEW_FILE" | sort -u)
  for rfile in $REFERENCED_RULES; do
    # 경로가 생략된 경우 rules/ 또는 operations/ 에서 찾음
    if [ ! -f "$RULES_DIR/$rfile" ] && [ ! -f "$CLAUDE_DIR/docs/operations/$rfile" ]; then
      red "레지스트리에 존재하지 않는 규칙 참조됨: $rfile"
      ((FAIL++))
    fi
  done
else
  red "레지스트리 파일 누락: $REVIEW_FILE"
  ((FAIL++))
fi

echo ""
if [ "$FAIL" -eq 0 ]; then
  green "동기화 검증 완료 (경고 $WARN 건)."
  exit 0
else
  red "동기화 오류 $FAIL 건 발견."
  exit 1
fi
