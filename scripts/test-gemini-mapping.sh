#!/bin/bash
# test-gemini-mapping.sh — Gemini hook mapping 동기화 검증
# Claude hook ↔ Gemini hook 매핑 완전성을 자동 확인한다.
#
# 검증 항목:
#   T1. hook-mapping.md "구현 완료" 항목이 gemini-signal.js에 실제 존재하는가
#   T2. promotion-signal.js 모드 중 hook-mapping.md 어디에도 없는 누락이 있는가
#   T3. gemini-hook-convert.md §8과 hook-mapping.md 구현 수 일치하는가

PASS=0
FAIL=0
WARN=0

MAPPING="$HOME/.gemini/extensions/claude-system/docs/hook-mapping.md"
GEMINI_JS="$HOME/.gemini/extensions/claude-system/scripts/gemini-signal.js"
CONVERT="$HOME/.claude/docs/operations/gemini-hook-convert.md"

echo "=== Gemini Hook Mapping 동기화 검증 ==="
echo ""

# T1: hook-mapping.md "구현 완료"의 hook이 gemini-signal.js에 키워드로 존재하는지
echo "--- T1: 구현 완료 항목 → gemini-signal.js 실존 ---"
# 매핑 테이블에서 ✅ 항목의 Claude Hook ID 추출
IMPLEMENTED=$(grep '| ✅ |' "$MAPPING" | awk -F'|' '{print $2}' | sed 's/^ *//;s/ *$//' | grep -v '^$')
t1_pass=0
t1_fail=0
while IFS= read -r hook; do
  # Policy Engine 전용 hook은 .toml에서 확인
  if [ "$hook" = "safe.config-protect" ]; then
    if grep -q "config" "$HOME/.gemini/extensions/claude-system/policies/claude-guards.toml" 2>/dev/null; then
      t1_pass=$((t1_pass + 1)); continue
    fi
  fi
  # session-reset은 session-start/session-end case로 구현
  if [ "$hook" = "sys.session-reset" ]; then
    if grep -q "session-start\|session-end" "$GEMINI_JS" 2>/dev/null; then
      t1_pass=$((t1_pass + 1)); continue
    fi
  fi
  # gemini-signal.js에서 hook ID 또는 관련 키워드 검색
  if grep -q "$hook" "$GEMINI_JS" 2>/dev/null; then
    t1_pass=$((t1_pass + 1))
  else
    # 일부 hook은 주석이 아닌 로직으로만 존재 (예: sys.session-reset)
    hook_short=$(echo "$hook" | sed 's/.*\.//')
    if grep -qi "$hook_short" "$GEMINI_JS" 2>/dev/null; then
      t1_pass=$((t1_pass + 1))
    else
      echo "  FAIL: $hook — gemini-signal.js에서 미발견"
      t1_fail=$((t1_fail + 1))
    fi
  fi
done <<< "$IMPLEMENTED"
echo "  결과: $t1_pass PASS / $t1_fail FAIL"
PASS=$((PASS + t1_pass))
FAIL=$((FAIL + t1_fail))
echo ""

# T2: hook-mapping.md에 누락된 Claude hook ID 확인
echo "--- T2: Claude 모드 → hook-mapping.md 매핑 누락 ---"
# file-standards.md Hook/Guard 테이블에서 실제 hook ID만 추출 (xxx.yyy 형식, .md/.sh/.jsonl 제외)
CLAUDE_HOOKS=$(grep -oP '\b(safe|pipe|self|cv|mem|qual|log|doc|idx|test|track|audit|remote|sys)\.[a-z][-a-z]+' "$HOME/.claude/rules/file-standards.md" 2>/dev/null | sort -u)
t2_pass=0
t2_warn=0
while IFS= read -r hook; do
  [ -z "$hook" ] && continue
  if grep -q "$hook" "$MAPPING" 2>/dev/null; then
    t2_pass=$((t2_pass + 1))
  else
    echo "  WARN: $hook — hook-mapping.md 어디에도 없음"
    t2_warn=$((t2_warn + 1))
  fi
done <<< "$CLAUDE_HOOKS"
echo "  결과: $t2_pass PASS / $t2_warn WARN"
PASS=$((PASS + t2_pass))
WARN=$((WARN + t2_warn))
echo ""

# T3: hook-mapping.md와 gemini-hook-convert.md §8 구현 수 일치
echo "--- T3: 구현 수 일치 확인 ---"
mapping_count=$(grep '| ✅ |' "$MAPPING" | wc -l)
convert_count=$(sed -n '/^### 구현 완료/,/^### /p' "$CONVERT" 2>/dev/null | grep '^|' | grep -v '^|---|' | grep -v '^| Hook' | wc -l)
if [ "$mapping_count" -eq "$convert_count" ]; then
  echo "  PASS: 양쪽 모두 ${mapping_count}개"
  PASS=$((PASS + 1))
else
  echo "  FAIL: hook-mapping.md=${mapping_count}, gemini-hook-convert.md=${convert_count}"
  FAIL=$((FAIL + 1))
fi
echo ""

# T4: write-proxy outbox 경로가 GEMINI.md와 일치하는지
echo "--- T4: write-proxy 경로 정합 ---"
GEMINI_MD="$HOME/.gemini/GEMINI.md"
outbox_categories=$(grep -oP '\.gemini-outbox/\K(memory|domain|patterns|archive)' "$GEMINI_JS" 2>/dev/null | sort -u)
t4_pass=0
t4_fail=0
for cat in $outbox_categories; do
  if grep -q ".gemini-outbox/$cat" "$GEMINI_MD" 2>/dev/null; then
    t4_pass=$((t4_pass + 1))
  else
    echo "  FAIL: .gemini-outbox/$cat — GEMINI.md에 미기재"
    t4_fail=$((t4_fail + 1))
  fi
done
echo "  결과: $t4_pass PASS / $t4_fail FAIL"
PASS=$((PASS + t4_pass))
FAIL=$((FAIL + t4_fail))
echo ""

# 요약
echo "========================================="
echo "총합: PASS=$PASS / FAIL=$FAIL / WARN=$WARN"
if [ "$FAIL" -eq 0 ]; then
  echo "결과: ALL PASS ✅"
else
  echo "결과: FAIL 있음 ❌"
fi
