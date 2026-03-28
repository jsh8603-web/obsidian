#!/bin/bash
# inject→action 추적 (track.inject-action~track.hook-rate) E2E 테스트
# 판정 기준: 각 항목 3회 연속 적합 = PASS
#
# 사용법: bash /d/projects/Obsidian/scripts/test-inject-tracking.sh

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
SIGNAL_FILE="$CLAUDE_DIR/session-signals.jsonl"
PENDING_FILE="$CLAUDE_DIR/pending-promotion.txt"
METRICS_FILE="$CLAUDE_DIR/hook-metrics.jsonl"
INJECT_TRACKING="$CLAUDE_DIR/.inject-tracking.jsonl"
GUARD_TRACKING="$CLAUDE_DIR/.guard-tracking.jsonl"
SCRIPT="$CLAUDE_DIR/hooks/promotion-signal.js"
PASS=0
FAIL=0

green() { echo -e "\033[32m✓ $1\033[0m"; }
red()   { echo -e "\033[31m✗ $1\033[0m"; }

run_3x() {
  local test_func="$1" desc="$2"
  local pass_count=0
  for i in 1 2 3; do
    if $test_func; then
      ((pass_count++))
    fi
  done
  if [ "$pass_count" -eq 3 ]; then
    green "★ $desc — 3/3 준수 PASS"
    ((PASS++))
  else
    red "★ $desc — ${pass_count}/3 준수 FAIL"
    ((FAIL++))
  fi
}

backup() {
  cp "$PENDING_FILE" /tmp/pending-backup-it.txt 2>/dev/null || true
  cp "$SIGNAL_FILE" /tmp/signals-backup-it.jsonl 2>/dev/null || true
  cp "$METRICS_FILE" /tmp/metrics-backup-it.jsonl 2>/dev/null || true
  cp "$INJECT_TRACKING" /tmp/inject-tracking-backup.jsonl 2>/dev/null || true
  cp "$GUARD_TRACKING" /tmp/guard-tracking-backup.jsonl 2>/dev/null || true
}

restore() {
  rm -f "$PENDING_FILE" "$SIGNAL_FILE" "$METRICS_FILE" "$INJECT_TRACKING" "$GUARD_TRACKING"
  cp /tmp/pending-backup-it.txt "$PENDING_FILE" 2>/dev/null || true
  cp /tmp/signals-backup-it.jsonl "$SIGNAL_FILE" 2>/dev/null || true
  cp /tmp/metrics-backup-it.jsonl "$METRICS_FILE" 2>/dev/null || true
  cp /tmp/inject-tracking-backup.jsonl "$INJECT_TRACKING" 2>/dev/null || true
  cp /tmp/guard-tracking-backup.jsonl "$GUARD_TRACKING" 2>/dev/null || true
  rm -f "$CLAUDE_DIR/.code-quality-injected" "$CLAUDE_DIR/.pipeline-injected"
  rm -f "$CLAUDE_DIR/.checklist-prior-injected" "$CLAUDE_DIR/.hook-doc-reminded" "$CLAUDE_DIR/.changelog-pending"
}

reset_state() {
  rm -f "$PENDING_FILE" "$SIGNAL_FILE" "$METRICS_FILE" "$INJECT_TRACKING" "$GUARD_TRACKING"
  rm -f "$CLAUDE_DIR/.code-quality-injected" "$CLAUDE_DIR/.pipeline-injected"
  rm -f "$CLAUDE_DIR/.checklist-prior-injected" "$CLAUDE_DIR/.hook-doc-reminded" "$CLAUDE_DIR/.changelog-pending"
}

echo "═══════════════════════════════════════════"
echo " inject→action 추적 (track.inject-action~track.hook-rate) E2E 테스트"
echo " 판정: 3회 연속 적합 품질 = PASS"
echo "═══════════════════════════════════════════"
backup

# ──────────────────────────────────────────────
echo ""
echo "── V1a: pipe.session-start 세션복원 inject → tracking 엔트리 기록 ──"

test_v1a_h3_tracking() {
  reset_state
  touch "$CLAUDE_DIR/.progress-detected"
  (cd /tmp && echo '{"prompt":"테스트"}' | node "$SCRIPT" inject 2>/dev/null > /dev/null)
  [ -f "$INJECT_TRACKING" ] && grep -q '"hookId":"session-restore"' "$INJECT_TRACKING" && grep -q '"expectedTarget":"progress.md"' "$INJECT_TRACKING"
}
run_3x test_v1a_h3_tracking "V1a: pipe.session-start inject → tracking 기록"

# ──────────────────────────────────────────────
echo ""
echo "── V1b: pipe.post-compact 압축복원 inject → tracking 엔트리 기록 ──"

test_v1b_h6_tracking() {
  reset_state
  touch "$CLAUDE_DIR/.compact-restore"
  (cd /tmp && echo '{"prompt":"테스트"}' | node "$SCRIPT" inject 2>/dev/null > /dev/null)
  [ -f "$INJECT_TRACKING" ] && grep -q '"hookId":"compact-restore"' "$INJECT_TRACKING" && grep -q '"expectedTarget":"progress.md"' "$INJECT_TRACKING"
}
run_3x test_v1b_h6_tracking "V1b: pipe.post-compact inject → tracking 기록"

# ──────────────────────────────────────────────
echo ""
echo "── V1c: doc.hook-remind hook문서 inject → tracking 기록 ──"

test_v1c_h5b_tracking() {
  reset_state
  echo '{"tool_name":"Edit","tool_input":{"file_path":"C:/Users/jsh86/.claude/hooks/promotion-signal.js"}}' | node "$SCRIPT" output 2>/dev/null > /dev/null
  [ -f "$INJECT_TRACKING" ] && grep -q '"hookId":"hook-doc-reminder"' "$INJECT_TRACKING" && grep -q '"expectedTarget":"hook-guard-review.md"' "$INJECT_TRACKING"
}
run_3x test_v1c_h5b_tracking "V1c: doc.hook-remind inject → tracking 기록"

# ──────────────────────────────────────────────
echo ""
echo "── V1d: pipe.checklist-prior 체크리스트 선행 inject → tracking 기록 ──"

test_v1d_h8b_tracking() {
  reset_state
  echo '{"type":"error","ts":"t","tool":"Bash","input":"fail"}' > "$SIGNAL_FILE"
  touch "$CLAUDE_DIR/.code-quality-injected" "$CLAUDE_DIR/.pipeline-injected"
  echo '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/test-app.js"}}' | node "$SCRIPT" output 2>/dev/null > /dev/null
  [ -f "$INJECT_TRACKING" ] && grep -q '"hookId":"checklist-prior"' "$INJECT_TRACKING" && grep -q '"expectedTarget":"progress.md"' "$INJECT_TRACKING"
}
run_3x test_v1d_h8b_tracking "V1d: pipe.checklist-prior inject → tracking 기록"

# ──────────────────────────────────────────────
echo ""
echo "── V2: Read → inject tracking resolved ──"

test_v2_read_resolve() {
  reset_state
  # pipe.session-start inject 발동 → tracking 엔트리 생성
  touch "$CLAUDE_DIR/.progress-detected"
  (cd /tmp && echo '{"prompt":"테스트"}' | node "$SCRIPT" inject 2>/dev/null > /dev/null)
  # request 모드에서 progress.md Read → resolved
  echo '{"tool_input":{"file_path":"/tmp/project/progress.md"}}' | node "$SCRIPT" request 2>/dev/null
  grep -q '"resolved":true' "$INJECT_TRACKING"
}
run_3x test_v2_read_resolve "V2: Read progress.md → tracking resolved"

# ──────────────────────────────────────────────
echo ""
echo "── V3: Edit → inject tracking resolved ──"

test_v3_edit_resolve() {
  reset_state
  # doc.hook-remind inject 발동 → tracking 엔트리 생성
  echo '{"tool_name":"Edit","tool_input":{"file_path":"C:/Users/jsh86/.claude/hooks/promotion-signal.js"}}' | node "$SCRIPT" output 2>/dev/null > /dev/null
  # output 모드에서 hook-guard-review.md Edit → resolved
  echo '{"tool_name":"Edit","tool_input":{"file_path":"C:/Users/jsh86/.claude/docs/operations/hook-guard-review.md"}}' | node "$SCRIPT" output 2>/dev/null > /dev/null
  grep -q '"resolved":true' "$INJECT_TRACKING"
}
run_3x test_v3_edit_resolve "V3: Edit hook-guard-review.md → tracking resolved"

# ──────────────────────────────────────────────
echo ""
echo "── V5a: guard deny → guard tracking 기록 ──"

test_v5a_deny_tracking() {
  reset_state
  local real_tmp
  real_tmp=$(cd /tmp && node -e "console.log(process.cwd())")
  echo "[ ] ERROR: test
<!-- source_project: $real_tmp -->" > "$PENDING_FILE"
  (cd /tmp && echo '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/test.js"}}' | node "$SCRIPT" guard 2>/dev/null > /dev/null)
  [ -f "$GUARD_TRACKING" ] && grep -q '"tool":"Edit"' "$GUARD_TRACKING" && grep -q '"nextAction":null' "$GUARD_TRACKING"
}
run_3x test_v5a_deny_tracking "V5a: guard deny → tracking 기록"

# ──────────────────────────────────────────────
echo ""
echo "── V5b: guard allow → guard tracking resolved ──"

test_v5b_allow_resolve() {
  reset_state
  local real_tmp
  real_tmp=$(cd /tmp && node -e "console.log(process.cwd())")
  echo "[ ] ERROR: test
<!-- source_project: $real_tmp -->" > "$PENDING_FILE"
  # deny 발동
  (cd /tmp && echo '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/test.js"}}' | node "$SCRIPT" guard 2>/dev/null > /dev/null)
  # allow (promotion-log) → resolve
  (cd /tmp && echo '{"tool_name":"Edit","tool_input":{"file_path":"C:/Users/jsh86/.claude/memory/promotion-log.md"}}' | node "$SCRIPT" guard 2>/dev/null)
  grep -q '"correct":true' "$GUARD_TRACKING"
}
run_3x test_v5b_allow_resolve "V5b: guard allow promotion-log → tracking resolved correct"

# ──────────────────────────────────────────────
echo ""
echo "── V6a: analyze → inject-ignored 메트릭 ──"

test_v6a_inject_ignored() {
  reset_state
  # tracking에 미해결 엔트리 직접 생성
  echo '{"id":"test1","hookId":"session-restore","ts":"t","expectedAction":"Read","expectedTarget":"progress.md","resolved":false}' > "$INJECT_TRACKING"
  echo '{"type":"error","ts":"t","tool":"Bash","input":"fail"}' > "$SIGNAL_FILE"
  (cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null > /dev/null)
  grep -q '"inject-ignored"' "$METRICS_FILE" && grep -q '"session-restore"' "$METRICS_FILE"
}
run_3x test_v6a_inject_ignored "V6a: 미해결 tracking → inject-ignored 메트릭"

# ──────────────────────────────────────────────
echo ""
echo "── V6b: analyze → resolved는 inject-ignored 안 됨 ──"

test_v6b_resolved_no_ignored() {
  reset_state
  echo '{"id":"test2","hookId":"session-restore","ts":"t","expectedAction":"Read","expectedTarget":"progress.md","resolved":true}' > "$INJECT_TRACKING"
  echo '{"type":"error","ts":"t","tool":"Bash","input":"fail"}' > "$SIGNAL_FILE"
  (cd /tmp && echo '{}' | node "$SCRIPT" analyze 2>/dev/null > /dev/null)
  ! grep -q '"inject-ignored"' "$METRICS_FILE" 2>/dev/null
}
run_3x test_v6b_resolved_no_ignored "V6b: resolved tracking → inject-ignored 없음"

# ──────────────────────────────────────────────
echo ""
echo "── V6c: aggregate perHookResponseRate ──"

test_v6c_per_hook() {
  reset_state
  cat > "$METRICS_FILE" << 'EOF'
{"ts":"t","event":"inject-fire","detail":"session-restore","dur":5}
{"ts":"t","event":"inject-fire","detail":"session-restore","dur":5}
{"ts":"t","event":"inject-fire","detail":"hook-doc-reminder","dur":3}
{"ts":"t","event":"inject-ignored","detail":"session-restore","dur":1}
{"ts":"t","event":"unlock","detail":"all-checked","dur":10}
EOF
  local result
  result=$(echo '{}' | node "$SCRIPT" aggregate 2>/dev/null)
  echo "$result" | grep -q '"perHookResponseRate"' && echo "$result" | grep -q '"session-restore"'
}
run_3x test_v6c_per_hook "V6c: aggregate perHookResponseRate 출력"

# ──────────────────────────────────────────────
echo ""
echo "── V6d: aggregate guardResponseAccuracy ──"

test_v6d_guard_accuracy() {
  reset_state
  cat > "$METRICS_FILE" << 'EOF'
{"ts":"t","event":"guard-deny","detail":"Edit:/tmp/test.js","dur":2}
{"ts":"t","event":"unlock","detail":"all-checked","dur":10}
EOF
  echo '{"denyTs":"t","tool":"Edit","file":"test.js","pendingTypes":["ERROR"],"nextAction":{"tool":"Edit","file":"promotion-log.md","correct":true}}' > "$GUARD_TRACKING"
  local result
  result=$(echo '{}' | node "$SCRIPT" aggregate 2>/dev/null)
  echo "$result" | grep -q '"guardResponseAccuracy"' && echo "$result" | grep -q '"correct":1'
}
run_3x test_v6d_guard_accuracy "V6d: aggregate guardResponseAccuracy 출력"

# ──────────────────────────────────────────────
echo ""
echo "═══════════════════════════════════════════"
restore
rm -f /tmp/pending-backup-it.txt /tmp/signals-backup-it.jsonl /tmp/metrics-backup-it.jsonl
rm -f /tmp/inject-tracking-backup.jsonl /tmp/guard-tracking-backup.jsonl

echo ""
echo "결과: $PASS PASS / $FAIL FAIL (총 $((PASS + FAIL))건)"
echo ""
echo "판정 기준: 각 항목 3회 연속 PASS = 준수"
echo ""
if [ "$FAIL" -eq 0 ]; then
  echo -e "\033[32m모두 통과! 전체 준수\033[0m"
else
  echo -e "\033[31m실패 항목 존재\033[0m"
  exit 1
fi
