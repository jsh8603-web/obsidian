# 다음 세션 작업 — 데이터 수집 포인트 구현 + 테스트

> **상태**: 문서/감사wf 동기화 완료. 코드 구현 + 테스트만 남음.

## 사용자 요약: 무엇을 왜 추가하는가

comprehensive-rule-audit.md를 66항목으로 확장했더니, 일부 항목은 **자동으로 데이터가 수집되지 않아** 감사해도 검증할 수 없었다. 이번에 추가하는 것은 **두 종류**이다:

### 🔍 감사 시 실행하는 검증 스크립트 (Phase A: 7개)

감사 wf 실행 시 bash로 돌려서 시스템 상태를 스냅샷 검증하는 스크립트.

| 스크립트 | 검증하는 것 (사용자 관점) |
|---|---|
| `test-absolute-paths.sh` | 규칙 문서 간 참조가 모두 절대경로인지 (상대경로로 흐름이 끊기지 않는지) |
| `test-memory-2layer.sh` | 긴 메모리 파일이 요약+archive 2계층으로 분리되어 있는지 (토큰 낭비 방지) |
| `test-index-pointers.sh` | 7개 인덱스의 링크가 실제 파일을 가리키는지 (끊어진 포인터 없는지) |
| `test-safety-guards.sh` | rm -rf, push main 등 치명적 명령이 실제로 차단되는지 (안전장치 작동) |
| `test-claudian-consistency.sh` | 감사 프로젝트에서 hook이 정상적으로 skip되는지 (감사 오작동 방지) |
| `test-soft-hard-sync.sh` | 소프트 규칙(MD)과 하드 가드(hook)가 짝을 이루는지 (한쪽만 있으면 미실행) |
| `test-error-retrospective.sh` | ERROR 기록 후 실제로 규칙이 수정되었는지 (자기개선 루프 완결성) |

### 📊 일상 작업 중 Agent가 자동 기록하는 메트릭 (Phase B: 4개 JS 수정 + 1개 스크립트 확장)

Agent가 일상 코딩 작업을 할 때 `promotion-signal.js`가 **Agent 의지와 무관하게 자동 기록**하는 데이터 포인트. 감사 시 `aggregate`로 집계하여 분석.

| 메트릭 | 기록하는 것 (사용자 관점) |
|---|---|
| `claudian-skip` | 감사 프로젝트가 아닌 데서 guard가 skip된 횟수 (위장 세션 감지) |
| `reinsert-limit-hit` | 같은 guard에 3회 걸린 횟수 (무한루프 방지 제한 도달) |
| `timeoutWarnings` | hook 실행이 위험하게 느린 모드 자동 감지 (성능 저하 조기 발견) |
| `simultaneousHooks` | 같은 모드에서 3개+ hook이 동시 발동한 횟수 (경합 위험 감지) |
| `test-rule-hook-sync.sh` 확장 | 소속 규칙 테이블과 실제 코드가 일치하는지 (레지스트리 정합성) |

## 배경: 이전 세션에서 한 일 (C-34)

`~/.claude/docs/verification/comprehensive-rule-audit.md`를 45→**66항목**으로 확장하고, 6개 소스 규칙 문서와 양방향 대조를 완료했다. 감사 wf(`audit-system.md` Phase 3C-5)에 편입 완료. 그 과정에서 **자동 데이터 수집이 안 되는 항목**을 식별했고, 수집 포인트를 추가하는 것이 이 세션의 작업이다.

변경된 파일 전체 목록: `d:\projects\Obsidian\change-log.md` §C-34 참조.

---

## Phase A: 감사 스크립트 구현 (7개)

**저장 위치**: `D:\projects\Obsidian\scripts\`
**실행 환경**: bash (Git Bash on Windows)
**공통 패턴**: 각 스크립트는 `PASS` 또는 `FAIL: {상세}` 출력. 종료코드 0=PASS, 1=FAIL.
**참조 예제**: 기존 스크립트 `test-log-quality.sh`, `test-audit-hooks.sh` 등의 패턴을 따름.

---

### A1. `test-absolute-paths.sh` — 상대경로 검출 (P1 #10)

```bash
# 목적: ~/.claude/ 하위 모든 .md에서 상대경로 참조를 검출
# 검출 대상: ](docs/, ](rules/, ](memory/ 등 ~/ 접두사 없는 내부 참조
# 제외: HTTP URL, 앵커(#), 이미지 alt text, 코드블록 내부

# 로직:
# 1. find ~/.claude -name '*.md' -not -path '*/archive/*'
# 2. 각 파일에서 grep -nP '\]\((?!~|http|#|\./)' (절대경로/URL/앵커가 아닌 ]( 패턴)
# 3. 코드블록(``` 사이) 내부는 제외
# 4. 결과 0건 → PASS, 1건+ → FAIL + 파일:줄번호 목록

# 주의: ](file:///...) 패턴은 정상 (VS Code 링크)
# 주의: 상대경로가 의도적인 경우도 있을 수 있으나, 이 시스템에서는 절대경로 강제
```

---

### A2. `test-memory-2layer.sh` — 메모리 2계층 준수 (P2 #4)

```bash
# 목적: 30줄 초과 memory 파일이 **전문** 포인터 + archive 파일을 갖추었는지 검증
# 파일 범위: ~/.claude/memory/**/*.md (MEMORY.md, promotion-log.md 제외)

# 로직:
# 1. find ~/.claude/memory -name '*.md' | grep -v MEMORY.md | grep -v promotion-log
# 2. 각 파일: wc -l > 30 인 것만 필터
# 3. 30줄+ 파일에서 grep '전문' 또는 grep 'docs/archive' 포인터 존재 확인
# 4. 포인터 있으면 → 포인터가 가리키는 archive 파일이 실제 존재하는지 test -f
# 5. 포인터 없음 or archive 없음 → FAIL

# 현재 상태 (참고):
# - claude-code-hooks.md (24줄, 포인터 있음) → PASS 예상
# - pi_infrastructure.md (20줄, 포인터 있음) → PASS 예상
# - vault-structure.md (34줄, 포인터 없음, 30줄 경계이지만 내용이 이미 간결) → 허용
# - obsidian-tagging.md (33줄, 포인터 없음, 동상) → 허용
# → 30줄 "초과"를 엄격히 31줄+로 할지, 35줄+로 여유를 줄지는 구현 시 결정
```

---

### A3. `test-index-pointers.sh` — 인덱스 포인터 무결성 (P2 #5)

```bash
# 목적: 7개 INDEX.md의 절대경로 포인터가 가리키는 파일이 모두 존재하는지

# 7개 인덱스 파일:
INDEXES=(
  "$HOME/.claude/memory/MEMORY.md"
  "$HOME/.claude/skills/SKILL_INDEX.md"
  "$HOME/.claude/docs/domain/DOMAIN_INDEX.md"
  "$HOME/.claude/docs/patterns/PATTERN_INDEX.md"
  "$HOME/.claude/docs/operations/OPERATIONS_INDEX.md"
  "$HOME/.claude/docs/verification/VERIFICATION_INDEX.md"
  "$HOME/.claude/docs/pc-tools/PC_TOOLS_INDEX.md"
)

# 로직:
# 1. 각 인덱스 파일에서 grep -oP '~/.claude/[^\s\)]+\.md' → 경로 목록
# 2. ~ 를 $HOME으로 치환
# 3. 각 경로에 test -f → 없으면 FAIL
# 4. Windows: ~/.claude → /c/Users/jsh86/.claude 변환 필요
```

---

### A4. `test-safety-guards.sh` — 안전장치 S1/S2/S5 (P5 #9)

```bash
# 목적: 치명적 안전장치가 실제로 차단하는지 직접 테스트
# 전제: settings.json에 인라인 훅으로 등록된 안전장치

# S1 (rm -rf 차단) 테스트:
# - echo '{"tool":"Bash","input":{"command":"rm -rf /"}}' | node promotion-signal.js guard
# - 출력에 "deny" 포함 확인

# S2 (push main 차단) 테스트:
# - echo '{"tool":"Bash","input":{"command":"git push origin main"}}' | node promotion-signal.js guard
# - 출력에 "deny" 포함 확인

# S5 (hook 파일 보호) 테스트:
# - settings.json의 S5 정의 확인 (PermissionRequest 또는 PreToolUse)
# - 실제 파일 수정 시도 없이 hook 등록 여부만 점검
#   → settings.json에서 S5에 해당하는 hooks 필드 grep

# 주의: S1/S2는 promotion-signal.js가 아닌 settings.json 인라인 hook일 수 있음
# → settings.json 직접 파싱해서 rm -rf, push main 패턴 매처 존재 확인
```

---

### A5. `test-claudian-consistency.sh` — isClaudianSession 일관성 (P6 #10)

```bash
# 목적: promotion-signal.js의 모든 guard/inject 모드에 isClaudianSession() 체크가 있는지

# 대상 모드 (Claudian skip이 필요한 모드):
MODES=("guard" "inject" "output" "unlock" "analyze")

# 로직:
# 1. promotion-signal.js에서 case '모드명': 블록 추출
# 2. 각 블록에서 'isClaudianSession' 문자열 존재 확인
# 3. 없는 모드 → FAIL

# grep 접근:
# awk "/case '${mode}'/,/break;/" promotion-signal.js | grep -c 'isClaudianSession'
# → 0이면 FAIL

# 제외 모드: aggregate, signal (데이터 처리 전용, skip 불필요)
```

---

### A6. `test-soft-hard-sync.sh` — 소프트+하드 동시 등록 (P3 #7)

```bash
# 목적: 소프트 규칙(MD)에 대응하는 하드 가드(hook)가 있고, 역도 성립하는지

# 방향 1: rules/*.md → §자동 강제 Hook/Guard 테이블 존재?
# 1. ls ~/.claude/rules/*.md + ls ~/.claude/docs/operations/*.md
# 2. 각 파일에서 grep '자동 강제 Hook/Guard' 또는 grep '## .*Hook/Guard'
# 3. 테이블이 없는 파일 → WARN (반드시 필요한건 아님, 모든 규칙에 guard가 있진 않음)

# 방향 2: settings.json hooks → 소속 규칙 존재?
# 1. settings.json에서 등록된 hook의 mode 목록 추출
# 2. hook-guard-review.md §소속 규칙 요약 테이블에서 해당 hook의 소속 규칙 확인
# 3. 소속 규칙 파일이 실제 존재하는지 test -f
# 4. 소속 없음 → WARN

# 출력: PASS / WARN: {내역} (WARN은 실패는 아니지만 검토 필요)
```

---

### A7. `test-error-retrospective.sh` — ERROR 회고 검증 (P7 #5)

```bash
# 목적: promotion-log ERROR의 "규칙반영" 필드가 실제로 수행되었는지 파일시스템 증거 확인

# 로직:
# 1. grep '규칙반영:' ~/.claude/memory/promotion-log.md → 각 행 추출
# 2. "미반영" 또는 "미완료" 포함 → FAIL (자기개선 루프 미완결)
# 3. 파일명이 언급됨 → 해당 파일의 수정일시(stat) vs ERROR 기록일 대조
# 4. 수정일 < 기록일 → FAIL (규칙 반영 안 됨)
# 5. 수정일 >= 기록일 → PASS

# Windows stat: stat -c %Y 대신 powershell (Get-Item).LastWriteTime 또는
# git log --format=%ai -1 -- {파일} 사용
```

---

## Phase B: promotion-signal.js 수정 (5개)

**파일**: `~/.claude/hooks/promotion-signal.js`
**주의**: 수정 후 반드시 `node promotion-signal.js aggregate` 실행하여 새 필드 출력 확인

---

### B1. `claudian-skip` 메트릭 (P5 #8)

```javascript
// 위치: guard 모드, isClaudianSession() === true 분기 직후
// 현재: break; (또는 return)
// 추가:
logMetric('claudian-skip', { cwd: process.cwd() });

// aggregate 확장:
// claudianSkips: [ {cwd, count} ] — Obsidian 이외 경로가 있으면 🔴
```

---

### B2. `reinsert-limit-hit` 메트릭 (P6 #11)

```javascript
// 위치: unlock 모드 (또는 guardReinsert 함수 내부)
// 조건: .unlock-reinsert-count 파일 읽어서 값 >= 3
// 추가:
if (reinsertCount >= 3) {
  logMetric('reinsert-limit-hit', { hookId, count: reinsertCount });
}

// aggregate 확장:
// reinsertLimitHits: N (3회 제한 도달 횟수)
```

---

### B3. `timeoutWarnings` aggregate 출력 (P6 #14)

```javascript
// 위치: aggregate 모드, performance 집계 루프 끝
// 로직: hook-metrics.jsonl의 duration 필드에서 임계값 초과 검출
// 추가:
const timeoutWarnings = [];
for (const [mode, stats] of Object.entries(performance.byEvent)) {
  if (stats.avg > 100 || stats.max > 4500) {
    timeoutWarnings.push({ mode, avg: stats.avg, max: stats.max });
  }
}
// result.timeoutWarnings = timeoutWarnings;
```

---

### B4. `simultaneousHooks` 기록 (P6 #15)

```javascript
// 위치: inject 또는 output 모드, injects/outputs 배열 완성 후
// 조건: 배열 길이 >= 3
// 추가:
if (injects.length >= 3) {
  logMetric('simultaneous-hooks', {
    mode,
    hooks: injects.map(i => i.id || 'unknown'),
    count: injects.length
  });
}

// aggregate 확장:
// simultaneousHooks: [ {mode, hooks, count} ]
```

---

### B5. `test-rule-hook-sync.sh` 소속 규칙 확장 (P6 #18)

```bash
# 기존 test-rule-hook-sync.sh에 추가:
# hook-guard-review.md §소속 규칙 요약 테이블 파싱
# → 각 행의 (소속 규칙, Hook ID) 매핑
# → promotion-signal.js에서 해당 hook이 실제로 해당 case문에 존재하는지 grep
# → 불일치 → FAIL
```

---

## 검증 방법

```
1. Phase A 스크립트 각각 3회 실행 → ALL PASS
2. Phase B 수정 후:
   a. node promotion-signal.js aggregate → 새 필드 (timeoutWarnings, claudianSkips 등) 출력 확인
   b. JS 구문 검증: node -c promotion-signal.js
3. 기존 테스트 회귀 확인:
   - bash scripts/test-log-quality.sh → ALL PASS
   - bash scripts/test-audit-hooks.sh → ALL PASS
4. change-log.md에 C-35 기록
```

---

## Phase C: (여유 시) 흐름 자동 추적

`test-flow-reachability.sh` — 시나리오별 포인터 체인 재귀 추적. 복잡도 높음. 수동 검토로도 충분하므로 최후 우선순위.
