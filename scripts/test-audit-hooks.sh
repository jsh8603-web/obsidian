#!/bin/bash
# 감사 wf 확장 Hook E2E 테스트 (audit.coverage~audit.signal-loss + aggregate 확장)
# 사용법: cd /d/projects/hook-test && bash /d/projects/Obsidian/scripts/test-audit-hooks.sh
#
# 판정 기준:
#   - 각 Hook이 3회 연속 적합한 품질로 동작해야 PASS (준수 판정)
#   - inject 3회 실패 시 guard 승격 대상으로 플래그
#
# 테스트 항목:
#   Phase L: audit.coverage 시그널 커버리지 (aggregate 확장)
#   Phase M: audit.compliance 준수율 감사 (aggregate 확장)
#   Phase N: audit.false-pos Guard 오탐 메트릭 (aggregate 확장)
#   Phase O: audit.signal-loss 시그널 유실 감지 (SessionStart)
#   Phase P: A5 성능 통계 (duration 포함 aggregate)
#   Phase Q: 통합 aggregate 출력 검증

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
SIGNAL_FILE="$CLAUDE_DIR/session-signals.jsonl"
PENDING_FILE="$CLAUDE_DIR/pending-promotion.txt"
METRICS_FILE="$CLAUDE_DIR/hook-metrics.jsonl"
DEBUG_LOG="$CLAUDE_DIR/promotion-debug.log"
SCRIPT="$CLAUDE_DIR/hooks/promotion-signal.js"
PASS=0
FAIL=0
ROUND=0

green() { echo -e "\033[32m✓ $1\033[0m"; }
red()   { echo -e "\033[31m✗ $1\033[0m"; }
yellow() { echo -e "\033[33m⚠ $1\033[0m"; }

check() {
  local desc="$1" file="$2" pattern="$3"
  if grep -q "$pattern" "$file" 2>/dev/null; then
    green "$desc"
    ((PASS++))
  else
    red "$desc — pattern '$pattern' not found in $file"
    ((FAIL++))
  fi
}

check_json() {
  local desc="$1" json="$2" jq_expr="$3"
  # jq 없으면 node로 대체
  local result
  result=$(node -e "const d=$json; try{console.log(eval('d.$jq_expr'))}catch{console.log('FAIL')}" 2>/dev/null)
  if [ "$result" != "FAIL" ] && [ "$result" != "undefined" ] && [ -n "$result" ]; then
    green "$desc (=$result)"
    ((PASS++))
  else
    red "$desc — expr '$jq_expr' returned '$result'"
    ((FAIL++))
  fi
}

run_3x() {
  # 동일 테스트를 3회 실행하여 3회 연속 PASS 확인
  local test_func="$1" desc="$2"
  local pass_count=0
  for i in 1 2 3; do
    ROUND=$i
    if $test_func; then
      ((pass_count++))
    fi
  done
  if [ "$pass_count" -eq 3 ]; then
    green "★ $desc — 3/3 준수 PASS"
    ((PASS++))
  else
    red "★ $desc — $pass_count/3 (3회 연속 미충족)"
    ((FAIL++))
  fi
}

echo "═══════════════════════════════════════════"
echo " 감사 wf 확장 Hook 테스트 (audit.coverage~audit.signal-loss)"
echo " 판정: 3회 연속 적합 품질 = PASS"
echo "═══════════════════════════════════════════"
echo ""

# 백업
cp "$METRICS_FILE" /tmp/metrics-backup.jsonl 2>/dev/null || true
cp "$SIGNAL_FILE" /tmp/signals-backup.jsonl 2>/dev/null || true

# ══════════════════════════════════════════
# Phase L: audit.coverage 시그널 커버리지
# ══════════════════════════════════════════

echo "── Phase L: audit.coverage 시그널 커버리지 (3회) ──"

test_h19() {
  > "$METRICS_FILE"
  # 다양한 이벤트 시딩
  echo '{"ts":"2026-03-25T10:00:00Z","event":"inject-fire","detail":"session-restore","dur":12}' >> "$METRICS_FILE"
  echo '{"ts":"2026-03-25T10:00:01Z","event":"unlock","detail":"all-checked","dur":8}' >> "$METRICS_FILE"
  echo '{"ts":"2026-03-25T10:00:02Z","event":"agent-review","detail":"len=100","dur":45}' >> "$METRICS_FILE"

  local out
  out=$(echo '{}' | node "$SCRIPT" aggregate 2>/dev/null)

  # coverage.missing에 guard-deny가 포함되어야 (시딩 안 했으므로)
  local missing
  missing=$(node -e "const d=$out;console.log(JSON.stringify(d.coverage.missing))" 2>/dev/null)
  if echo "$missing" | grep -q "guard-deny"; then
    return 0
  else
    return 1
  fi
}

run_3x test_h19 "audit.coverage 커버리지 — missing 모드 감지"

echo ""

# ══════════════════════════════════════════
# Phase M: audit.compliance 준수율 감사
# ══════════════════════════════════════════

echo "── Phase M: audit.compliance 준수율 (3회) ──"

test_h20() {
  > "$METRICS_FILE"
  # unlock 3건, guard-reinsert 1건 시딩
  echo '{"ts":"2026-03-25T10:00:00Z","event":"unlock","detail":"all-checked","dur":5}' >> "$METRICS_FILE"
  echo '{"ts":"2026-03-25T10:00:01Z","event":"unlock","detail":"all-checked","dur":6}' >> "$METRICS_FILE"
  echo '{"ts":"2026-03-25T10:00:02Z","event":"unlock","detail":"all-checked","dur":7}' >> "$METRICS_FILE"
  echo '{"ts":"2026-03-25T10:00:03Z","event":"guard-reinsert","detail":"promotion-log-not-edited","dur":3}' >> "$METRICS_FILE"

  local out
  out=$(echo '{}' | node "$SCRIPT" aggregate 2>/dev/null)

  local rate
  rate=$(node -e "const d=$out;console.log(d.compliance.reinsertRate)" 2>/dev/null)
  # reinsert 1/4 = 25%
  if [ "$rate" = "25%" ]; then
    return 0
  else
    echo "    (expected 25%, got $rate)" >&2
    return 1
  fi
}

run_3x test_h20 "audit.compliance 준수율 — reinsert 비율 정확"

echo ""

# ══════════════════════════════════════════
# Phase N: audit.false-pos Guard 오탐 메트릭
# ══════════════════════════════════════════

echo "── Phase N: audit.false-pos Guard 오탐 분석 (3회) ──"

test_h21() {
  > "$METRICS_FILE"
  # guard-deny 시딩 (다양한 도구)
  echo '{"ts":"2026-03-25T10:00:00Z","event":"guard-deny","detail":"Read:/some/file.ts","dur":2}' >> "$METRICS_FILE"
  echo '{"ts":"2026-03-25T10:00:01Z","event":"guard-deny","detail":"Write:/some/other.ts","dur":3}' >> "$METRICS_FILE"
  echo '{"ts":"2026-03-25T10:00:02Z","event":"guard-deny","detail":"Read:/another.md","dur":2}' >> "$METRICS_FILE"
  echo '{"ts":"2026-03-25T10:00:03Z","event":"guard-deny","detail":"Bash:npm test","dur":4}' >> "$METRICS_FILE"

  local out
  out=$(echo '{}' | node "$SCRIPT" aggregate 2>/dev/null)

  local totalDeny readDeny
  totalDeny=$(node -e "const d=$out;console.log(d.guardAnalysis.totalDeny)" 2>/dev/null)
  readDeny=$(node -e "const d=$out;console.log(d.guardAnalysis.byTool.Read)" 2>/dev/null)

  if [ "$totalDeny" = "4" ] && [ "$readDeny" = "2" ]; then
    return 0
  else
    echo "    (expected total=4,Read=2, got total=$totalDeny,Read=$readDeny)" >&2
    return 1
  fi
}

run_3x test_h21 "audit.false-pos 오탐 — deny 패턴 분류 정확"

echo ""

# ══════════════════════════════════════════
# Phase O: audit.signal-loss 시그널 유실 감지
# ══════════════════════════════════════════

echo "── Phase O: audit.signal-loss 시그널 유실 감지 (3회) ──"

test_h22() {
  > "$METRICS_FILE"
  > "$DEBUG_LOG"
  # 이전 세션 시그널 잔존 시뮬레이션
  echo '{"type":"output","ts":"2026-03-25T09:00:00Z","tool":"Write","path":"old.ts"}' > "$SIGNAL_FILE"
  echo '{"type":"error","ts":"2026-03-25T09:00:01Z","tool":"Bash","input":"fail"}' >> "$SIGNAL_FILE"

  # SessionStart audit.signal-loss hook 직접 실행
  # (settings.json의 inline node 명령과 동일 로직)
  node -e "
    const fs=require('fs');
    const f=require('path').join(require('os').homedir(),'.claude');
    const s=fs.readFileSync(f+'/session-signals.jsonl','utf8').trim().split('\n').filter(Boolean).length;
    const l=JSON.stringify({ts:new Date().toISOString(),event:'signal-orphan',detail:'lines='+s});
    fs.appendFileSync(f+'/hook-metrics.jsonl',l+'\n');
    fs.appendFileSync(f+'/promotion-debug.log',new Date().toISOString()+' [session-start] audit.signal-loss: orphan signals detected: '+s+' lines\n');
  " 2>/dev/null

  if grep -q "signal-orphan" "$METRICS_FILE" && grep -q "orphan signals detected: 2" "$DEBUG_LOG"; then
    return 0
  else
    return 1
  fi
}

run_3x test_h22 "audit.signal-loss 유실 감지 — orphan 시그널 카운트"

echo ""

# ══════════════════════════════════════════
# Phase P: A5 성능 통계
# ══════════════════════════════════════════

echo "── Phase P: A5 성능 통계 (3회) ──"

test_a5() {
  > "$METRICS_FILE"
  echo '{"ts":"2026-03-25T10:00:00Z","event":"inject-fire","detail":"test","dur":10}' >> "$METRICS_FILE"
  echo '{"ts":"2026-03-25T10:00:01Z","event":"inject-fire","detail":"test","dur":20}' >> "$METRICS_FILE"
  echo '{"ts":"2026-03-25T10:00:02Z","event":"inject-fire","detail":"test","dur":30}' >> "$METRICS_FILE"

  local out
  out=$(echo '{}' | node "$SCRIPT" aggregate 2>/dev/null)

  local avg max
  avg=$(node -e "const d=$out;console.log(d.performance.byEvent['inject-fire'].avg)" 2>/dev/null)
  max=$(node -e "const d=$out;console.log(d.performance.byEvent['inject-fire'].max)" 2>/dev/null)

  if [ "$avg" = "20" ] && [ "$max" = "30" ]; then
    return 0
  else
    echo "    (expected avg=20,max=30, got avg=$avg,max=$max)" >&2
    return 1
  fi
}

run_3x test_a5 "A5 성능 — avg/max 정확"

echo ""

# ══════════════════════════════════════════
# Phase Q: 통합 aggregate 출력 구조 검증
# ══════════════════════════════════════════

echo "── Phase Q: 통합 aggregate 구조 (3회) ──"

test_aggregate_structure() {
  > "$METRICS_FILE"
  echo '{"ts":"2026-03-25T10:00:00Z","event":"unlock","detail":"all-checked","dur":5}' >> "$METRICS_FILE"
  echo '{"ts":"2026-03-25T10:00:01Z","event":"guard-deny","detail":"Read:x","dur":3}' >> "$METRICS_FILE"
  echo '{"ts":"2026-03-25T10:00:02Z","event":"signal-orphan","detail":"lines=5","dur":1}' >> "$METRICS_FILE"

  local out
  out=$(echo '{}' | node "$SCRIPT" aggregate 2>/dev/null)

  # 6개 최상위 키 존재 확인
  local keys
  keys=$(node -e "const d=$out;console.log(Object.keys(d).sort().join(','))" 2>/dev/null)
  if [ "$keys" = "compliance,coverage,eventCounts,guardAnalysis,orphanSessions,perHookResponseRate,performance" ]; then
    return 0
  else
    echo "    (expected 7 keys, got: $keys)" >&2
    return 1
  fi
}

run_3x test_aggregate_structure "통합 aggregate — 7개 키 구조"

echo ""

# ══════════════════════════════════════════
# 복원
# ══════════════════════════════════════════

if [ -f /tmp/metrics-backup.jsonl ]; then
  cp /tmp/metrics-backup.jsonl "$METRICS_FILE"
else
  > "$METRICS_FILE"
fi
if [ -f /tmp/signals-backup.jsonl ]; then
  cp /tmp/signals-backup.jsonl "$SIGNAL_FILE"
else
  > "$SIGNAL_FILE"
fi

# ══════════════════════════════════════════
# 최종 결과
# ══════════════════════════════════════════

echo "═══════════════════════════════════════════"
echo " 최종: PASS=$PASS, FAIL=$FAIL"
echo ""
echo " 판정 기준: 각 Hook 3회 연속 PASS = 준수"
echo " inject 3회 실패 → guard 승격 검토 대상"
echo ""
if [ "$FAIL" -eq 0 ]; then
  green "ALL PASS — 전체 준수"
else
  red "$FAIL 건 실패 — 미준수 항목 확인 필요"
fi
echo "═══════════════════════════════════════════"
