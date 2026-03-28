#!/usr/bin/env bash
# Phase Gate (pipe.phase-gate + pipe.issue-gate + pipe.changelog) JS 로직 테스트
# phase-gate.js 단독 실행 — progress.md 조건별 deny/allow 검증
# 판정: 3회 연속 PASS

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
GATE="$SCRIPT_DIR/phase-gate.js"
PASS=0; FAIL=0; TOTAL=0
TMPDIR_BASE=$(mktemp -d)

cleanup() { rm -rf "$TMPDIR_BASE"; }
trap cleanup EXIT

run_test() {
  local name="$1" expect="$2" runs=3 ok=0
  TOTAL=$((TOTAL+1))
  for r in $(seq 1 $runs); do
    local tmpdir="$TMPDIR_BASE/t${TOTAL}_r${r}"
    mkdir -p "$tmpdir"
    # setup callback sets up progress.md and returns stdin JSON
    setup_fn "$tmpdir"
    local result
    result=$(cd "$tmpdir" && echo "$STDIN_JSON" | node "$GATE" 2>/dev/null) || true

    local pass=false
    case "$expect" in
      deny)
        echo "$result" | grep -q '"permissionDecision":"deny"' && pass=true ;;
      allow)
        # No deny output = allow
        if ! echo "$result" | grep -q '"permissionDecision":"deny"'; then pass=true; fi ;;
      context)
        echo "$result" | grep -q '"additionalContext"' && pass=true ;;
      context-no-deny)
        echo "$result" | grep -q '"additionalContext"' && \
        ! echo "$result" | grep -q '"permissionDecision":"deny"' && pass=true ;;
    esac

    $pass && ok=$((ok+1))
  done

  if [ $ok -eq $runs ]; then
    echo -e "\033[32m✓ ★ $name — $runs/$runs PASS\033[0m"
    PASS=$((PASS+1))
  else
    echo -e "\033[31m✗ $name — $ok/$runs FAIL\033[0m"
    FAIL=$((FAIL+1))
  fi
}

echo "═══════════════════════════════════════════"
echo " Phase Gate (pipe.phase-gate+pipe.issue-gate+pipe.changelog) JS 로직 테스트"
echo "═══════════════════════════════════════════"
echo ""

# ─── pipe.phase-gate: Phase 게이트 ───
echo "━━ pipe.phase-gate: Phase 게이트 ━━"

# H7-1: Phase 1 미완료 → Phase 2 파일 deny
setup_fn() {
  local d="$1"
  cat > "$d/progress.md" << 'PROG'
## Phase 1
- [ ] Setup environment
- [x] Init project

## Phase 2
- [ ] Implement feature (feature.js)
PROG
  STDIN_JSON='{"tool_name":"Write","tool_input":{"file_path":"'"$d"'/feature.js","content":"code"}}'
}
run_test "H7-1: Phase1 미완료 → Phase2 파일 deny" "deny"

# H7-2: Phase 1 완료 → Phase 2 파일 allow
setup_fn() {
  local d="$1"
  cat > "$d/progress.md" << 'PROG'
## Phase 1
- [x] Setup environment
- [x] Init project

## Phase 2
- [ ] Implement feature (feature.js)
PROG
  STDIN_JSON='{"tool_name":"Write","tool_input":{"file_path":"'"$d"'/feature.js","content":"code"}}'
}
run_test "H7-2: Phase1 완료 → Phase2 파일 allow" "allow"

# H7-3: 전체 Phase 완료 → 어떤 파일이든 allow
setup_fn() {
  local d="$1"
  cat > "$d/progress.md" << 'PROG'
## Phase 1
- [x] Setup environment

## Phase 2
- [x] Implement feature (feature.js)
PROG
  STDIN_JSON='{"tool_name":"Edit","tool_input":{"file_path":"'"$d"'/feature.js","old_string":"a","new_string":"b"}}'
}
run_test "H7-3: 전체 완료 → allow" "allow"

# H7-4: Phase 1 미완료 → Phase 1 파일 allow (현재 Phase 파일은 허용)
setup_fn() {
  local d="$1"
  cat > "$d/progress.md" << 'PROG'
## Phase 1
- [ ] Fix bug in app.js
- [x] Init project

## Phase 2
- [ ] Deploy
PROG
  STDIN_JSON='{"tool_name":"Edit","tool_input":{"file_path":"'"$d"'/app.js","old_string":"a","new_string":"b"}}'
}
run_test "H7-4: Phase1 미완료 → Phase1 파일 allow" "allow"

# H7-5: progress.md 없음 → allow (no-op)
setup_fn() {
  local d="$1"
  # No progress.md
  STDIN_JSON='{"tool_name":"Write","tool_input":{"file_path":"'"$d"'/anything.js","content":"code"}}'
}
run_test "H7-5: progress.md 없음 → allow" "allow"

# H7-6: Phase 2 미완료 → Phase 3 파일 deny
setup_fn() {
  local d="$1"
  cat > "$d/progress.md" << 'PROG'
## Phase 1
- [x] Done

## Phase 2
- [x] Partially done
- [ ] Not done yet

## Phase 3
- [ ] Deploy (deploy.sh)
PROG
  STDIN_JSON='{"tool_name":"Write","tool_input":{"file_path":"'"$d"'/deploy.sh","content":"#!/bin/bash"}}'
}
run_test "H7-6: Phase2 미완료 → Phase3 파일 deny" "deny"

echo ""

# ─── pipe.issue-gate: 이슈 게이트 ───
echo "━━ pipe.issue-gate: 이슈 게이트 ━━"

# H16-1: 미완료 이슈 → 비관련 파일 deny
setup_fn() {
  local d="$1"
  cat > "$d/progress.md" << 'PROG'
## Phase 1
- [x] All done

### 이슈 #1
- [ ] Fix critical bug
- [x] Investigate root cause
PROG
  STDIN_JSON='{"tool_name":"Write","tool_input":{"file_path":"'"$d"'/feature.js","content":"code"}}'
}
run_test "H16-1: 미완료 이슈 → 비관련 파일 deny" "deny"

# H16-2: 미완료 이슈 → progress.md allow
setup_fn() {
  local d="$1"
  cat > "$d/progress.md" << 'PROG'
## Phase 1
- [x] All done

### 이슈 #1
- [ ] Fix critical bug
PROG
  STDIN_JSON='{"tool_name":"Edit","tool_input":{"file_path":"'"$d"'/progress.md","old_string":"a","new_string":"b"}}'
}
run_test "H16-2: 미완료 이슈 → progress.md allow" "allow"

# H16-3: 미완료 이슈 → change-log allow
setup_fn() {
  local d="$1"
  cat > "$d/progress.md" << 'PROG'
## Phase 1
- [x] All done

### 이슈 #1
- [ ] Fix critical bug
PROG
  STDIN_JSON='{"tool_name":"Edit","tool_input":{"file_path":"'"$d"'/change-log.md","old_string":"a","new_string":"b"}}'
}
run_test "H16-3: 미완료 이슈 → change-log allow" "allow"

# H16-4: 이슈 전체 완료 → allow
setup_fn() {
  local d="$1"
  cat > "$d/progress.md" << 'PROG'
## Phase 1
- [x] All done

### 이슈 #1
- [x] Fix critical bug
- [x] Investigate root cause
PROG
  STDIN_JSON='{"tool_name":"Write","tool_input":{"file_path":"'"$d"'/feature.js","content":"code"}}'
}
run_test "H16-4: 이슈 완료 → allow" "allow"

# H16-5: 이슈 없음 → allow
setup_fn() {
  local d="$1"
  cat > "$d/progress.md" << 'PROG'
## Phase 1
- [x] All done
PROG
  STDIN_JSON='{"tool_name":"Write","tool_input":{"file_path":"'"$d"'/feature.js","content":"code"}}'
}
run_test "H16-5: 이슈 없음 → allow" "allow"

echo ""

# ─── pipe.changelog: 변경 로그 ───
echo "━━ pipe.changelog: 변경 로그 ━━"

# H17-1: pipeline 파일 수정 → additionalContext inject
setup_fn() {
  local d="$1"
  cat > "$d/progress.md" << 'PROG'
## Phase 1
- [x] All done
PROG
  STDIN_JSON='{"tool_name":"Edit","tool_input":{"file_path":"'"$d"'/promotion-signal.js","old_string":"a","new_string":"b"}}'
}
run_test "H17-1: promotion-signal.js 수정 → context inject" "context-no-deny"

# H17-2: settings.json 수정 → context inject
setup_fn() {
  local d="$1"
  cat > "$d/progress.md" << 'PROG'
## Phase 1
- [x] All done
PROG
  STDIN_JSON='{"tool_name":"Edit","tool_input":{"file_path":"'"$d"'/settings.json","old_string":"a","new_string":"b"}}'
}
run_test "H17-2: settings.json 수정 → context inject" "context-no-deny"

# H17-3: phase-gate.js 수정 → context inject
setup_fn() {
  local d="$1"
  cat > "$d/progress.md" << 'PROG'
## Phase 1
- [x] All done
PROG
  STDIN_JSON='{"tool_name":"Edit","tool_input":{"file_path":"'"$d"'/phase-gate.js","old_string":"a","new_string":"b"}}'
}
run_test "H17-3: phase-gate.js 수정 → context inject" "context-no-deny"

# H17-4: 일반 파일 → context 미발동
setup_fn() {
  local d="$1"
  cat > "$d/progress.md" << 'PROG'
## Phase 1
- [x] All done
PROG
  STDIN_JSON='{"tool_name":"Write","tool_input":{"file_path":"'"$d"'/normal.js","content":"code"}}'
}
run_test "H17-4: 일반 파일 → context 미발동" "allow"

# H17-5: pipeline 파일 + Phase 미완료 → context + deny (복합)
setup_fn() {
  local d="$1"
  cat > "$d/progress.md" << 'PROG'
## Phase 1
- [ ] Not done

## Phase 2
- [ ] Edit promotion-signal.js
PROG
  STDIN_JSON='{"tool_name":"Edit","tool_input":{"file_path":"'"$d"'/promotion-signal.js","old_string":"a","new_string":"b"}}'
}
run_test "H17-5: pipeline + Phase 미완료 → context + deny" "deny"

echo ""
echo "═══════════════════════════════════════════"
echo ""
echo "결과: $PASS PASS / $FAIL FAIL (총 $TOTAL 건)"
echo ""
if [ $FAIL -eq 0 ]; then
  echo -e "\033[32m전체 통과! pipe.phase-gate+pipe.issue-gate+pipe.changelog PASS\033[0m"
else
  echo -e "\033[31m실패 있음 — 수정 필요\033[0m"
fi
