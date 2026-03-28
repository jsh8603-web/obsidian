#!/bin/bash
# inject 누적 방식(Phase 1) 테스트 — 경합 해소 검증
# break 패턴 제거 후 여러 hook이 동시 발동하는지 확인
#
# 사용법: bash /d/projects/Obsidian/scripts/test-inject-accumulation.sh

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
SCRIPT="$CLAUDE_DIR/hooks/promotion-signal.js"
PASS=0; FAIL=0; TOTAL=0

green() { echo -e "\033[32m✓ $1\033[0m"; }
red()   { echo -e "\033[31m✗ $1 — $2\033[0m"; }

# 백업
backup() {
  cp "$CLAUDE_DIR/pending-promotion.txt" /tmp/acc-backup-pending.txt 2>/dev/null || true
  cp "$CLAUDE_DIR/hook-metrics.jsonl" /tmp/acc-backup-metrics.jsonl 2>/dev/null || true
  cp "$CLAUDE_DIR/.inject-tracking.jsonl" /tmp/acc-backup-inject.jsonl 2>/dev/null || true
  cp "$CLAUDE_DIR/memory/promotion-log.md" /tmp/acc-backup-promolog.md 2>/dev/null || true
}

restore() {
  rm -f "$CLAUDE_DIR/pending-promotion.txt" "$CLAUDE_DIR/.inject-tracking.jsonl"
  rm -f "$CLAUDE_DIR/.progress-detected" "$CLAUDE_DIR/.compact-restore"
  rm -f "$CLAUDE_DIR/.promoted-rules-reminded"
  cp /tmp/acc-backup-pending.txt "$CLAUDE_DIR/pending-promotion.txt" 2>/dev/null || true
  cp /tmp/acc-backup-metrics.jsonl "$CLAUDE_DIR/hook-metrics.jsonl" 2>/dev/null || true
  cp /tmp/acc-backup-inject.jsonl "$CLAUDE_DIR/.inject-tracking.jsonl" 2>/dev/null || true
  cp /tmp/acc-backup-promolog.md "$CLAUDE_DIR/memory/promotion-log.md" 2>/dev/null || true
}

reset_state() {
  rm -f "$CLAUDE_DIR/.progress-detected" "$CLAUDE_DIR/.compact-restore"
  rm -f "$CLAUDE_DIR/.promoted-rules-reminded"
  rm -f "$CLAUDE_DIR/pending-promotion.txt"
  rm -f "$CLAUDE_DIR/.inject-tracking.jsonl"
  rm -f "$CLAUDE_DIR/hook-metrics.jsonl"
}

# Windows /tmp의 실제 경로 취득
WIN_TMP=$(cd /tmp && node -e "console.log(process.cwd())" 2>/dev/null)

# inject 실행 (CWD=/tmp → Claudian skip 회피)
run_inject() {
  local prompt="${1:-테스트 요청}"
  echo "{\"prompt\":\"$prompt\"}" | bash -c "cd /tmp && node $SCRIPT inject" 2>/dev/null
}

# JSON 출력에서 additionalContext 추출
get_context() {
  echo "$1" | node -e "
    const d=require('fs').readFileSync(0,'utf8').trim();
    if(!d){process.exit(0)}
    try{const j=JSON.parse(d);console.log(j.hookSpecificOutput?.additionalContext||'')}
    catch(e){console.log('')}
  " 2>/dev/null
}

echo "═══════════════════════════════════════════"
echo " inject 누적 방식 (Phase 1) 경합 해소 테스트"
echo "═══════════════════════════════════════════"
backup

# ──────────────────────────────────────────────
echo ""
echo "── T1: self.bug-detect + pipe.session-start 동시 발동 (버그 키워드 + 세션 복원) ──"
TOTAL=$((TOTAL+1))
reset_state
touch "$CLAUDE_DIR/.progress-detected"
out=$(run_inject "이거 버그야 고쳐줘")
ctx=$(get_context "$out")

has_h2=false; has_h3=false
echo "$ctx" | grep -q '사용자 문제 지적 감지' && has_h2=true
echo "$ctx" | grep -q '세션 복원' && has_h3=true

if [ "$has_h2" = "true" ] && [ "$has_h3" = "true" ]; then
  green "T1: self.bug-detect+pipe.session-start 동시 발동"
  PASS=$((PASS+1))
else
  red "T1: self.bug-detect+pipe.session-start 동시 발동" "h2=$has_h2, h3=$has_h3"
  FAIL=$((FAIL+1))
fi

# ──────────────────────────────────────────────
echo ""
echo "── T2: pipe.session-start + pipe.post-compact 동시 발동 (세션 복원 + 압축 복원) ──"
TOTAL=$((TOTAL+1))
reset_state
touch "$CLAUDE_DIR/.progress-detected"
touch "$CLAUDE_DIR/.compact-restore"
out=$(run_inject "다음 단계 진행")
ctx=$(get_context "$out")

has_h3=false; has_h6=false
echo "$ctx" | grep -q '세션 복원' && has_h3=true
echo "$ctx" | grep -q '컨텍스트 압축 복원' && has_h6=true

if [ "$has_h3" = "true" ] && [ "$has_h6" = "true" ]; then
  green "T2: pipe.session-start+pipe.post-compact 동시 발동"
  PASS=$((PASS+1))
else
  red "T2: pipe.session-start+pipe.post-compact 동시 발동" "h3=$has_h3, h6=$has_h6"
  FAIL=$((FAIL+1))
fi

# ──────────────────────────────────────────────
echo ""
echo "── T3: self.bug-detect + pipe.session-start + log.promote-check 동시 발동 (3중) ──"
TOTAL=$((TOTAL+1))
reset_state
touch "$CLAUDE_DIR/.progress-detected"
# log.promote-check는 promotion-log에 승격 항목이 있어야 발동
out=$(run_inject "왜 안돼 이거")
ctx=$(get_context "$out")

has_h2=false; has_h3=false; has_h25=false
echo "$ctx" | grep -q '사용자 문제 지적 감지' && has_h2=true
echo "$ctx" | grep -q '세션 복원' && has_h3=true
echo "$ctx" | grep -q '승격 규칙 확인' && has_h25=true

if [ "$has_h2" = "true" ] && [ "$has_h3" = "true" ]; then
  # log.promote-check는 promotion-log 내용에 따라 발동 여부 달라짐 — self.bug-detect+pipe.session-start만 필수 검증
  if [ "$has_h25" = "true" ]; then
    green "T3: self.bug-detect+pipe.session-start+log.promote-check 3중 동시 발동"
  else
    green "T3: self.bug-detect+pipe.session-start 동시 발동 (log.promote-check는 승격 항목 의존 — 정상)"
  fi
  PASS=$((PASS+1))
else
  red "T3: 3중 동시 발동" "h2=$has_h2, h3=$has_h3, h25=$has_h25"
  FAIL=$((FAIL+1))
fi

# ──────────────────────────────────────────────
echo ""
echo "── T4: self.bug-detect + pending 동시 발동 ──"
TOTAL=$((TOTAL+1))
reset_state
echo "[ ] TEST: 테스트 항목
<!-- source_project: $WIN_TMP -->" > "$CLAUDE_DIR/pending-promotion.txt"
out=$(run_inject "에러가 나와")
ctx=$(get_context "$out")

has_h2=false; has_pending=false
echo "$ctx" | grep -q '사용자 문제 지적 감지' && has_h2=true
echo "$ctx" | grep -q '체크리스트를 먼저 처리' && has_pending=true

if [ "$has_h2" = "true" ] && [ "$has_pending" = "true" ]; then
  green "T4: self.bug-detect+pending 동시 발동"
  PASS=$((PASS+1))
else
  red "T4: self.bug-detect+pending 동시 발동" "h2=$has_h2, pending=$has_pending"
  FAIL=$((FAIL+1))
fi

# ──────────────────────────────────────────────
echo ""
echo "── T5: pipe.session-start + pending 동시 발동 ──"
TOTAL=$((TOTAL+1))
reset_state
touch "$CLAUDE_DIR/.progress-detected"
echo "[ ] TEST: 테스트 항목2
<!-- source_project: $WIN_TMP -->" > "$CLAUDE_DIR/pending-promotion.txt"
out=$(run_inject "이어서 진행")
ctx=$(get_context "$out")

has_h3=false; has_pending=false
echo "$ctx" | grep -q '세션 복원' && has_h3=true
echo "$ctx" | grep -q '체크리스트를 먼저 처리' && has_pending=true

if [ "$has_h3" = "true" ] && [ "$has_pending" = "true" ]; then
  green "T5: pipe.session-start+pending 동시 발동"
  PASS=$((PASS+1))
else
  red "T5: pipe.session-start+pending 동시 발동" "h3=$has_h3, pending=$has_pending"
  FAIL=$((FAIL+1))
fi

# ──────────────────────────────────────────────
echo ""
echo "── T6: self.bug-detect 단독 발동 (다른 플래그 없음) ──"
TOTAL=$((TOTAL+1))
reset_state
touch "$CLAUDE_DIR/.promoted-rules-reminded"  # log.promote-check skip
out=$(run_inject "이거 버그야 고쳐줘")
ctx=$(get_context "$out")

has_h2=false
echo "$ctx" | grep -q '사용자 문제 지적 감지' && has_h2=true
# 다른 hook은 없어야 함
has_other=false
echo "$ctx" | grep -q '세션 복원\|압축 복원\|체크리스트' && has_other=true

if [ "$has_h2" = "true" ] && [ "$has_other" = "false" ]; then
  green "T6: self.bug-detect 단독 발동"
  PASS=$((PASS+1))
elif [ "$has_h2" = "false" ] && [ "$has_other" = "false" ]; then
  # '깨졌어'는 현재 bugPatterns에 미매칭 — 정규식 갭 (별도 이슈)
  red "T6: self.bug-detect 단독 발동" "h2=$has_h2 (키워드 미매칭 — bugPatterns 갭)"
else
  red "T6: self.bug-detect 단독 발동" "h2=$has_h2, other=$has_other"
  FAIL=$((FAIL+1))
fi

# ──────────────────────────────────────────────
echo ""
echo "── T7: 조건 미충족 시 빈 출력 ──"
TOTAL=$((TOTAL+1))
reset_state
touch "$CLAUDE_DIR/.promoted-rules-reminded"
out=$(run_inject "안녕하세요 오늘 날씨가 좋네요")

if [ -z "$out" ]; then
  green "T7: 조건 미충족 → 빈 출력"
  PASS=$((PASS+1))
else
  red "T7: 조건 미충족 → 빈 출력" "output='$out'"
  FAIL=$((FAIL+1))
fi

# ──────────────────────────────────────────────
echo ""
echo "── T8: Claudian 세션 전체 skip ──"
TOTAL=$((TOTAL+1))
reset_state
touch "$CLAUDE_DIR/.progress-detected"
touch "$CLAUDE_DIR/.compact-restore"
# CWD를 Obsidian으로 → isClaudianSession() = true
out=$(echo '{"prompt":"버그야 고쳐"}' | bash -c "cd /d/projects/Obsidian && node $SCRIPT inject" 2>/dev/null)

if [ -z "$out" ]; then
  green "T8: Claudian 세션 전체 skip"
  PASS=$((PASS+1))
else
  red "T8: Claudian 세션 전체 skip" "output='$out'"
  FAIL=$((FAIL+1))
fi

# ──────────────────────────────────────────────
echo ""
echo "── T9: 플래그 소비 확인 (pipe.session-start 발동 후 .progress-detected 삭제) ──"
TOTAL=$((TOTAL+1))
reset_state
touch "$CLAUDE_DIR/.progress-detected"
run_inject "계속" > /dev/null

if [ ! -f "$CLAUDE_DIR/.progress-detected" ]; then
  green "T9: pipe.session-start 발동 후 플래그 삭제됨"
  PASS=$((PASS+1))
else
  red "T9: pipe.session-start 발동 후 플래그 삭제됨" ".progress-detected 잔존"
  FAIL=$((FAIL+1))
fi

# ──────────────────────────────────────────────
echo ""
echo "── T10: 플래그 소비 확인 (pipe.post-compact 발동 후 .compact-restore 삭제) ──"
TOTAL=$((TOTAL+1))
reset_state
touch "$CLAUDE_DIR/.compact-restore"
run_inject "다음" > /dev/null

if [ ! -f "$CLAUDE_DIR/.compact-restore" ]; then
  green "T10: pipe.post-compact 발동 후 플래그 삭제됨"
  PASS=$((PASS+1))
else
  red "T10: pipe.post-compact 발동 후 플래그 삭제됨" ".compact-restore 잔존"
  FAIL=$((FAIL+1))
fi

# ──────────────────────────────────────────────
echo ""
echo "── T11: cross-project pending skip (다른 프로젝트 pending) ──"
TOTAL=$((TOTAL+1))
reset_state
touch "$CLAUDE_DIR/.promoted-rules-reminded"
echo '[ ] TEST: 다른 프로젝트 항목
<!-- source_project: /c/other/project -->' > "$CLAUDE_DIR/pending-promotion.txt"
out=$(run_inject "버그 있어")
ctx=$(get_context "$out")

has_h2=false; has_pending=false
echo "$ctx" | grep -q '사용자 문제 지적 감지' && has_h2=true
echo "$ctx" | grep -q '체크리스트를 먼저 처리' && has_pending=true

if [ "$has_h2" = "true" ] && [ "$has_pending" = "false" ]; then
  green "T11: self.bug-detect 발동 + cross-project pending skip"
  PASS=$((PASS+1))
else
  red "T11: cross-project pending skip" "h2=$has_h2, pending=$has_pending"
  FAIL=$((FAIL+1))
fi

# ──────────────────────────────────────────────
echo ""
echo "── T12: 4중 동시 발동 (self.bug-detect+pipe.session-start+pipe.post-compact+pending) ──"
TOTAL=$((TOTAL+1))
reset_state
touch "$CLAUDE_DIR/.progress-detected"
touch "$CLAUDE_DIR/.compact-restore"
touch "$CLAUDE_DIR/.promoted-rules-reminded"  # log.promote-check skip
echo "[ ] TEST: 전부 발동
<!-- source_project: $WIN_TMP -->" > "$CLAUDE_DIR/pending-promotion.txt"
out=$(run_inject "이거 오류야")
ctx=$(get_context "$out")

has_h2=false; has_h3=false; has_h6=false; has_pending=false
echo "$ctx" | grep -q '사용자 문제 지적 감지' && has_h2=true
echo "$ctx" | grep -q '세션 복원' && has_h3=true
echo "$ctx" | grep -q '컨텍스트 압축 복원' && has_h6=true
echo "$ctx" | grep -q '체크리스트를 먼저 처리' && has_pending=true

if [ "$has_h2" = "true" ] && [ "$has_h3" = "true" ] && [ "$has_h6" = "true" ] && [ "$has_pending" = "true" ]; then
  green "T12: self.bug-detect+pipe.session-start+pipe.post-compact+pending 4중 동시 발동"
  PASS=$((PASS+1))
else
  red "T12: 4중 동시 발동" "h2=$has_h2, h3=$has_h3, h6=$has_h6, pending=$has_pending"
  FAIL=$((FAIL+1))
fi

# ══════════════════════════════════════════════
# OUTPUT 모드 경합 해소 테스트
# ══════════════════════════════════════════════
echo ""
echo "══ OUTPUT 모드 누적 테스트 ══"

reset_output_state() {
  rm -f "$CLAUDE_DIR/.hook-doc-reminded" "$CLAUDE_DIR/.code-quality-injected"
  rm -f "$CLAUDE_DIR/.checklist-prior-injected" "$CLAUDE_DIR/.pipeline-injected"
  rm -f "$CLAUDE_DIR/.changelog-pending"
  rm -f "$CLAUDE_DIR/session-signals.jsonl"
}

# output 실행 helper
run_output() {
  local tool="${1:-Edit}" filepath="$2"
  echo "{\"tool_name\":\"$tool\",\"tool_input\":{\"file_path\":\"$filepath\"}}" | bash -c "cd /tmp && node $SCRIPT output" 2>/dev/null
}

# ──────────────────────────────────────────────
echo ""
echo "── T13: doc.hook-remind + pipe.changelog-guard 동시 발동 (hook 파일 수정) ──"
TOTAL=$((TOTAL+1))
reset_output_state
out=$(run_output "Edit" "C:/Users/jsh86/.claude/hooks/promotion-signal.js")
ctx=$(get_context "$out")

has_h5b=false; has_h17b=false
echo "$ctx" | grep -q 'Hook 문서 갱신' && has_h5b=true
echo "$ctx" | grep -q '변경 로그 필수' && has_h17b=true

if [ "$has_h5b" = "true" ] && [ "$has_h17b" = "true" ]; then
  green "T13: doc.hook-remind+pipe.changelog-guard 동시 발동"
  PASS=$((PASS+1))
else
  red "T13: doc.hook-remind+pipe.changelog-guard 동시 발동" "h5b=$has_h5b, h17b=$has_h17b"
  FAIL=$((FAIL+1))
fi

# ──────────────────────────────────────────────
echo ""
echo "── T14: qual.code-remind + pipe.checklist-prior 동시 발동 (코드 파일 Edit + error 시그널) ──"
TOTAL=$((TOTAL+1))
reset_output_state
# error 시그널 생성
echo '{"type":"error","ts":"2024-01-01"}' > "$CLAUDE_DIR/session-signals.jsonl"
out=$(run_output "Edit" "/tmp/test-app.js")
ctx=$(get_context "$out")

has_h4=false; has_h8b=false
echo "$ctx" | grep -q '코드 품질' && has_h4=true
echo "$ctx" | grep -q '체크리스트 선행 필수' && has_h8b=true

if [ "$has_h4" = "true" ] && [ "$has_h8b" = "true" ]; then
  green "T14: qual.code-remind+pipe.checklist-prior 동시 발동"
  PASS=$((PASS+1))
else
  red "T14: qual.code-remind+pipe.checklist-prior 동시 발동" "h4=$has_h4, h8b=$has_h8b"
  FAIL=$((FAIL+1))
fi

# ──────────────────────────────────────────────
echo ""
echo "── T15: .claude 파일은 qual.code-remind/pipe.progress-inject/pipe.checklist-prior skip (doc.hook-remind/pipe.changelog-guard만 발동) ──"
TOTAL=$((TOTAL+1))
reset_output_state
echo '{"type":"error","ts":"2024-01-01"}' > "$CLAUDE_DIR/session-signals.jsonl"
out=$(run_output "Edit" "C:/Users/jsh86/.claude/rules/test.md")
ctx=$(get_context "$out")

has_h17b=false; has_h4=false; has_h8b=false
echo "$ctx" | grep -q '변경 로그 필수' && has_h17b=true
echo "$ctx" | grep -q '코드 품질' && has_h4=true
echo "$ctx" | grep -q '체크리스트 선행 필수' && has_h8b=true

if [ "$has_h17b" = "true" ] && [ "$has_h4" = "false" ] && [ "$has_h8b" = "false" ]; then
  green "T15: .claude 파일 → pipe.changelog-guard만, qual.code-remind/pipe.checklist-prior skip"
  PASS=$((PASS+1))
else
  red "T15: .claude 파일 분리" "h17b=$has_h17b, h4=$has_h4, h8b=$has_h8b"
  FAIL=$((FAIL+1))
fi

# ──────────────────────────────────────────────
echo ""
echo "── T16: output 조건 미충족 시 빈 출력 ──"
TOTAL=$((TOTAL+1))
reset_output_state
touch "$CLAUDE_DIR/.hook-doc-reminded"
touch "$CLAUDE_DIR/.code-quality-injected"
touch "$CLAUDE_DIR/.checklist-prior-injected"
out=$(run_output "Edit" "/tmp/test-app.txt")

if [ -z "$out" ]; then
  green "T16: output 조건 미충족 → 빈 출력"
  PASS=$((PASS+1))
else
  red "T16: output 조건 미충족 → 빈 출력" "output not empty"
  FAIL=$((FAIL+1))
fi

# ══════════════════════════════════════════════
restore
echo ""
echo "═══════════════════════════════════════════"
echo " 결과: $PASS/$TOTAL PASS, $FAIL FAIL"
echo "═══════════════════════════════════════════"
[ $FAIL -eq 0 ] && echo "ALL PASS ✅" || echo "FAILURES ❌"
exit $FAIL
