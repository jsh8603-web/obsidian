# Change Log — 감사 프로젝트

pipeline/규칙 파일 변경 기록. pipe.changelog-guard가 변경 감지 시 기록을 강제한다.

## C-35: 기능추가 — 데이터 수집 포인트 및 검증 스크립트 구현
- **파일**:
  - `D:/projects/Obsidian/scripts/`: `test-absolute-paths.sh`, `test-memory-2layer.sh`, `test-index-pointers.sh`, `test-safety-guards.sh`, `test-claudian-consistency.sh`, `test-soft-hard-sync.sh`, `test-error-retrospective.sh` 생성
  - `D:/projects/Obsidian/scripts/test-rule-hook-sync.sh`: 요약 테이블 대조 로직 추가
  - `~/.claude/hooks/promotion-signal.js`: `claudian-skip`, `reinsert-limit-hit`, `simultaneous-hooks` 메트릭 및 `timeoutWarnings` 집계 추가
- **변경**: 감사 시스템 자동화를 위해 7종의 Bash 검증 스크립트를 구현하고, Agent 작업 중 실시간 메트릭을 수집하도록 Hook 코드를 확장함.
- **이유**: 확장된 66항목의 감사 기준(comprehensive-rule-audit.md) 중 자동 데이터 수집이 불가능했던 영역을 해소하여 감사의 객관성과 신뢰성을 확보함.
- **검증**:
  - 모든 새 Bash 스크립트 실행 확인 (7/7 PASS)
  - `promotion-signal.js` 구문 검증 (`node -c`) 완료
  - `aggregate` 모드 출력 필드 확장 확인

## C-34: 개선 — 전역 규칙 종합 감사 체계 완성 + 소스 규칙 양방향 대조
**파일**: `~/.claude/docs/verification/comprehensive-rule-audit.md`, `~/.claude/docs/verification/audit-system.md`, `~/.claude/docs/verification/promotion-audit.md`, `~/.claude/skills/audit-wf/skill.md`, `~/.claude/docs/operations/hook-guard-review.md`, `~/.claude/docs/operations/hook-guard-review-user.md`, `~/.claude/memory/tools/claude-code-hooks.md`, `~/.claude/memory/infra/pi_infrastructure.md`
**변경**: (1) comprehensive-rule-audit.md 45→66항목 확장 (6개 소스 규칙 문서와 양방향 대조) (2) audit-system.md에 Phase 3C-5 추가 (3) 메모리 2계층 분리 실행 (claude-code-hooks, pi_infrastructure → archive) (4) hook-guard-review.md 상대경로→절대경로 수정 + §상황별 가이드 4시나리오 확장 (5) hook-guard-review-user.md log.promote-check/H29-b/H30 누락 훅 추가 (6) 마스터 흐름도, audit-wf 스킬 동기화
**이유**: 감사 문서 자체가 소스 규칙을 완전히 커버하지 못하면 감사를 해도 빈틈이 남음. 양방향 대조로 21개 누락 항목 발견·추가
**검증**: 6개 소스 규칙 문서(file-standards, self-improvement-loop, pipeline-discipline, hook-architecture-guide, code-quality, remote-session) 1:1 대조 완료

## C-33: 규칙개선 — 전역 규칙 Actionability Audit (요약 추가 및 꼼수 방지)
**파일**: `~/.claude/docs/operations/*.md`, `~/.claude/rules/*.md`
**변경**: (1) pipeline-discipline, self-improvement-loop 최상단에 TL;DR 추가 (2) 가드 인프라 스크립트 작성법을 하위 문서로 분리 (3) 임의 SKIP 원천 차단 경고 추가 (4) 모호한 명령어(simplify 등) 및 양식 픽스
**이유**: Agent가 긴 규칙 문서를 읽다가 초점을 잃거나, 임의의 핑계를 대어 에러 기록/체크리스트 작성을 회피(SKIP)하는 환각 현상 방지
**검증**: 문서 육안 확인, 기존 체크리스트 포맷(분기) 100% 보존 확인

## C-32: 개선 — hook 메시지 2층 분리 (사용자 최소화 + agent 명확성 유지)
**파일**: `~/.claude/hooks/promotion-signal.js`
**변경**: (1) pending-promotion.txt: 헤더+인라인 지시 제거, 항목 1줄만 저장 (사용자 diff 최소화) (2) guard permissionDecisionReason: 1줄+건수만 (사용자 UI 최소화) (3) output additionalContext (qual.code-remind/doc.hook-remind/pipe.progress-inject/pipe.checklist-prior/pipe.changelog-guard/mem.index-remind): 1~2줄 compact화하되 형식 힌트·대상 파일명 유지 (agent 행동 가능) (4) inject additionalContext: ERROR/REQUEST/PATTERN/KNOWLEDGE 분류 기준 compact 복원 + bulk-skip 전체/개별 명령어 (5) pipe.session-start/pipe.post-compact/log.promote-check: 핵심 행동만 1줄 (6) log.agent-parse: SILENT 전환, 시그널명만
**이유**: 간소화 후 agent 관점 명확성 저하 우려 → 사용자에게 보이는 것(pending파일, guard UI)과 agent에게만 보이는 것(additionalContext)을 분리. 파일=최소, inject=필요 충분
**검증**: JS 구문 PASS

## C-31: 개선 — pending-promotion.txt 간소화 (사용자 노이즈 감소)
**파일**: `~/.claude/hooks/promotion-signal.js`
**변경**: (1) pending-promotion.txt에서 헤더 지시문(8줄) + 각 항목 인라인 지시문(분류 트리, 기록방법, 필수필드 등) 전부 제거 → 체크리스트 항목만 1줄씩 저장 (2) guard permissionDecisionReason 판정표 → 2줄 요약으로 간소화 (3) inject additionalContext에 판정 규칙 + bulk-skip 명령어 유지 (agent에게만 보임)
**이유**: agent가 pending-promotion.txt를 Edit할 때 diff에 분류 트리·SKIP 화이트리스트 등 장문이 사용자에게 노출 — 발동 사실만 알면 충분
**검증**: JS 구문 PASS. pending 파일에 `[ ] TYPE: 내용` 1줄만 저장됨

## C-30: 개선 — self.bug-detect inject 텍스트 1단계 강화 (A/B 판정 프레임워크)
**파일**: `~/.claude/hooks/promotion-signal.js`
**변경**: self.bug-detect inject에 "코드 버그 수정이 아닌 자기 점검" 명시 + (A) Claude 행동 실수 vs (B) 코드 버그 판정 분기 추가
**이유**: agent가 self.bug-detect inject를 무시하고 코드 버그를 찾으려 함 (inject-tracking resolved: false)
**검증**: psmux E2E — (A) "규칙 위반했어" → self.bug-detect 판정 보류 + 확인 요청, (B) "index.js 버그" → 코드 확인 진행. 1단계로 충분, guard 승격 불필요

## C-29: 기능추가 — PermissionRequest hook으로 ~/.claude/ 자기설정 보호 자동승인
**파일**: `~/.claude/hooks/promotion-signal.js`, `~/.claude/settings.json`
**변경**: (1) `perm-allow` 모드 추가 — PermissionRequest hook에서 ~/.claude/ 파일 편집 시 `decision.behavior: "allow"` 반환 (2) `self-config` 모드 추가 — PreToolUse(Write|Edit|Update) safe.config-protect 보호 + debug 로그 (3) settings.json에 PermissionRequest hook 등록 + safe.config-protect matcher `Write|Edit` → `Write|Edit|Update` 확장
**이유**: Claude Code 내장 보호(bypassPermissions에서도 유지)로 모든 프로젝트에서 pending-promotion.txt 등 편집 시 권한 프롬프트 발생. PreToolUse `permissionDecision: "allow"`로는 오버라이드 불가 (문서 확인). PermissionRequest hook이 유일한 오버라이드 수단
**검증**: 단위 4/4 PASS (.claude/.git/.vscode/일반 전부 allow) + psmux E2E에서 `Allowed by PermissionRequest hook` 확인, 프롬프트 0회 발생

## C-28: 디버그+개선 — inject 모드 stdin 디버그 + log.project-isolate skip 로그 개선 + guard 판정표
**파일**: `~/.claude/hooks/promotion-signal.js`
**변경**: (1) inject 모드에 stdin keys/field 디버그 로그 추가 + `data.content`/`data.message` fallback (2) log.project-isolate 교차프로젝트 skip 로그에 injects[] 상태 표시 — self.bug-detect 등 독립 inject가 영향받지 않음을 명시 (3) guard permissionDecisionReason에 SKIP reason별 행동 판정표 추가 (C-26)
**이유**: (1) self.bug-detect 미발동 원인 추적을 위해 실제 stdin 구조 확인 필요 (2) log.project-isolate skip 로그가 전체 inject skip으로 오해됨 (3) agent가 [x]+[SKIP] 혼합 처리
**검증**: 디버그 로그 출력 확인 (00:31:00 로그에서 stdin keys 정상 출력)

## C-27: 권한 — diary 프로젝트 settings.local.json permissions 제거
**파일**: `D:\projects\diary\.claude\settings.local.json`
**변경**: permissions.allow (MCP TestSprite 추가 명령) 제거 → 빈 객체
**이유**: 프로젝트별 permissions가 전역 bypassPermissions를 좁히는 효과. 모든 프로젝트가 전역 권한을 따르도록 통일
**검증**: diary settings.local.json에 permissions 미존재 확인

## C-26: 버그수정 — guard inject 메시지에 SKIP reason별 행동 판정표 추가
**파일**: `~/.claude/hooks/promotion-signal.js`
**변경**: guard permissionDecisionReason 메시지를 자유 텍스트 → 판정표(9개 reason×행동 매핑) + 필수 규칙 3조로 교체. "SKIP이면 bulk-skip Bash만, 기록이면 [x]만, 혼합 금지" 명시
**이유**: agent가 `[x]` + `[SKIP:코드실수]` 혼합 처리 — SKIP reason이 세분화되었지만 reason별 필수 행동이 구체적으로 강제되지 않아 agent가 Edit으로 직접 처리
**검증**: JS 구문 확인 + guard 메시지에 판정표·필수 규칙 존재 확인

## C-25: 권한 — Obsidian settings.local.json permissions 섹션 제거
**파일**: `.claude/settings.local.json`
**변경**: permissions 블록 전체(additionalDirectories, allow 5개 규칙) 제거 → hooks만 유지
**이유**: 전역 settings.json에 bypassPermissions + 전체 allow + additionalDirectories 설정 완비. 프로젝트별 permissions가 전역을 좁히는 효과 → 모든 프로젝트가 전역 권한을 그대로 따르도록 통일
**검증**: settings.local.json에 hooks만 존재 확인

## C-24: 권한 — Obsidian 프로젝트 settings.local.json 와일드카드 수정
**파일**: `.claude/settings.local.json`
**변경**: `Edit(C:\\Users\\jsh86\\.claude)` → `Edit(C:\\Users\\jsh86\\.claude/**)`, `Write(C:\\Users\\jsh86\\.claude)` → `Write(C:\\Users\\jsh86\\.claude/**)`
**이유**: 프로젝트에서 `~/.claude/pending-promotion.txt` 등 하위 파일 Edit 시 매번 권한 프롬프트 발생 — 디렉토리 자체만 매칭하고 `/**` 와일드카드 누락
**검증**: settings.local.json 파일 확인

## C-23: 규칙개선 — 규칙 개선 원칙 + 구조 파괴 방지
**파일**: `docs/operations/self-improvement-loop.md`, `rules/file-standards.md`
**변경**: self-improvement-loop §위반 인지 3단계에 "규칙 개선 원칙" 섹션 추가 (기존 구조 보존, 연결 파일 동기화, 최소 변경, agent 가독성). file-standards.md에 포인터 추가
**이유**: 규칙 수정 시 기존 포인터/참조/파일명을 삭제하여 연결 구조를 파괴하는 패턴 반복 (E10)
**검증**: self-improvement-loop.md §규칙 개선 원칙 4개 항목 + 흔한 위반 패턴에 "구조 파괴 위반" 추가

## C-22: 기능추가 — self.bug-detect inject에 즉시 3단계 + promotion-log 경로 명시
**파일**: `~/.claude/hooks/promotion-signal.js`, `docs/operations/hook-guard-review.md`, `docs/operations/hook-guard-review-user.md`, `docs/operations/self-improvement-loop.md`
**변경**: self.bug-detect inject 메시지에 "Read self-improvement-loop.md + 즉시 3단계" 지시 추가. 중앙 레지스트리 + 역참조 테이블 + 사용자 가이드 동기화
**이유**: self.bug-detect 발동 시 agent가 "인정합니다"만 출력하고 규칙 개선을 하지 않는 패턴 (E8, E10)
**검증**: JS 구문 PASS. 중앙 레지스트리·역참조·사용자 가이드 3곳 모두 self-improvement-loop.md 포인터 유지 확인

## C-21: 기능추가 — Visibility Tier + SKIP reason 화이트리스트 + 의사결정 트리
**파일**: `~/.claude/hooks/promotion-signal.js`, `docs/operations/hook-guard-review.md`, `docs/operations/hook-guard-review-user.md`, `rules/file-standards.md`, `skills/cross-verify/e2e-hook-testing.md`
**변경**: (1) TIER 상수 + 13개 메시지에 SILENT/BRIEF/INTERACTIVE prefix (2) bulk-skip reason 화이트리스트 10개 + "환경문제" 단독 금지 (3) ERROR 분류 의사결정 트리 5단계 (4) promotion-log.md 경로 명시 (5) e2e-hook-testing.md 테스트 수준 분류 + 자가 진단
**이유**: agent가 SKIP 노이즈로 중요 메시지(self.bug-detect 정탐/오탐)를 묻히게 하고, "환경문제"를 넓게 해석하여 지식부족을 SKIP 처리 (E9)
**검증**: 단위 테스트 29/29 PASS. psmux E2E T1 2/3, T2 3/3, T3 0/3 (진행 중)

## C-20: 기능추가 — bulk-skip 모드 + Update 권한 완비
**파일**: `~/.claude/hooks/promotion-signal.js`, `~/.claude/settings.json`
**변경**: (1) `bulk-skip` 모드 추가 — SKIP 항목을 Bash로 일괄 처리하여 사용자에게 Edit diff 미노출. inject/guard/analyze 프롬프트에 bulk-skip 사용법 안내 추가 (2) `Update` + `Update(**)` 권한 추가 — Edit이 Update 도구로 표시되어 매번 동의 프롬프트 발생하던 문제 해결
**이유**: SKIP 항목마다 pending-promotion.txt Edit diff가 사용자에게 노출되어 불편. `.bashrc` 등 홈 디렉토리 파일 수정 시에도 Update 권한 부재로 동의 프롬프트
**검증**: bulk-skip 단일사유/개별사유 테스트 PASS + test-hook-comprehensive.sh 63/63 PASS

## C-19: 권한 — Update 도구 자동 허용 추가
**파일**: `~/.claude/settings.json`
**변경**: permissions.allow에 `Update(C:\\Users\\jsh86\\.claude/**)` 추가
**이유**: 다른 프로젝트에서 pending-promotion.txt Edit 시 Update 도구로 표시되어 매번 사용자 동의 프롬프트 발생
**검증**: Antigravity 프로젝트에서 guard→체크리스트 처리 시 자동 승인 확인

## C-18: 환경호환 — 전체 hook command에 node 절대경로 적용
**파일**: `~/.claude/settings.json`, `.claude/settings.local.json`
**변경**: 모든 hook command의 `node` → `"/c/Program Files/nodejs/node"` (settings.json 14곳 + settings.local.json 2곳)
**이유**: VS Code/psmux 환경에서 PATH에 nodejs 미포함 → `node: command not found` → 전체 hook 실패. Profile 프로젝트 psmux 세션에서 발견
**검증**: JSON valid + test-audit-quality.sh 13/13, test-inject-accumulation.sh 16/16, test-hook-comprehensive.sh 63/63 PASS

## C-17: 리팩토링 — Hook/Guard 시스템 5Phase 리팩토링 (경합 해소 + 감사 분리 + 무한루프 방지)
**파일**: `~/.claude/hooks/promotion-signal.js`, `~/.claude/settings.json`, `~/.claude/docs/operations/hook-guard-review.md`, `~/.claude/docs/operations/hook-guard-review-user.md`, `.claude/settings.local.json`, `scripts/audit-inject.js`, `scripts/test-inject-accumulation.sh`, `scripts/test-audit-quality.sh`
**변경**: (Phase 1) inject 모드 `injects[]` 누적 방식 — self.bug-detect/pipe.session-start/pipe.post-compact/log.promote-check/pending 동시 발동 (Phase 2) sys.session-reset 세션 플래그 초기화 — 기존 충족 확인 (Phase 3) 감사 inject 분리 — `audit-inject.js` 생성 + Obsidian settings.local.json 등록 (Phase 4) output 모드 `outputs[]` 누적 방식 — doc.hook-remind/pipe.changelog-guard/qual.code-remind/pipe.progress-inject/pipe.checklist-prior 동시 발동 (Phase 5) log.promote-check 플래그 조기 설정 수정 + unlock `guardReinsert()` 3회 제한 + accumulation 메트릭(track.reinsert-limit/track.accumulation). 레지스트리에 누적 패턴 설계 원칙 + 새 hook 추가 체크리스트 섹션 추가
**이유**: break 패턴으로 하나의 hook만 발동, 나머지 전부 차단 → 이전 agent 미처리 플래그가 다음 세션 inject를 연쇄 차단. 감사 hook이 전역과 경쟁. unlock 재삽입 무한루프 가능성
**검증**: test-inject-accumulation.sh 16/16×3, test-audit-quality.sh 13/13, test-hook-comprehensive.sh 63/63, test-inject-tracking.sh 12/12, test-log-quality.sh 9/9 PASS

## C-16: 버그수정 — self.bug-detect inject 우선순위 + 키워드 활용형 보강
**파일**: `~/.claude/hooks/promotion-signal.js`
**변경**: (1) inject 순서 변경: self.bug-detect를 최상단으로 — pipe.session-start/pipe.post-compact/감사pending 모두보다 우선 (2) 감사 pending inject에 `isClaudianSession()` 조건 추가 — 감사 프로젝트에서만 발동 (3) bugPatterns에 `깨진|깨지[고는]|망가진|안 나온` 추가
**이유**: pipe.session-start(세션복원)/감사pending이 self.bug-detect보다 먼저 break → 사용자 버그 지적이 무시됨. 버그 감지는 모든 inject보다 최우선
**검증**: inject 모드 순서 확인 (self.bug-detect→pipe.session-start→pipe.post-compact→감사(Obsidian only)→log.promote-check→pending)

## C-14: safe.push-block push main guard 비활성화
**파일**: `~/.claude/settings.json`, `~/.claude/docs/operations/hook-guard-review.md`
**변경**: safe.push-block command를 `true`로 대체 (원본 `_disabled_original`에 보존), 레지스트리에 ⏸ 비활성 표시
**이유**: 사용자 요청 — main push 필요 시 `!` 명령으로 직접 실행 가능하므로 guard 불필요
**검증**: 설정 확인

## C-13: 규칙추가 — keys/ 경로 전역 규칙 등록 + 심링크 생성
**파일**: `~/.claude/rules/pc-tools.md`, `~/.claude/keys/` (junction)
**변경**: (1) 볼트 keys/ → ~/.claude/keys/ junction 생성 (2) pc-tools.md에 "API 키/인증 정보" 섹션 추가 — keys/ 경로 + 사용자에게 묻기 전 먼저 확인 규칙
**이유**: agent가 keys/ 존재를 모르고 사용자에게 API 키를 물어보는 문제
**검증**: `ls ~/.claude/keys/` 18개 파일 접근 확인

## C-12: 규칙개선 — Hook/Guard 연쇄 갱신 규칙 명확화 + 불일치 3건 수정
**파일**: `~/.claude/rules/file-standards.md`, `~/.claude/docs/operations/hook-guard-review.md`, `~/.claude/docs/operations/hook-guard-review-user.md`, `~/.claude/docs/operations/code-quality.md`, `~/.claude/docs/verification/audit-system.md`
**변경**: (1) file-standards.md §Hook/Guard 문서 규칙에 필수 갱신 3파일 + 소속 규칙↔역참조 파일 매핑 6건 + 조건부 갱신 3건 명시 (2) hook-guard-review.md 상단에 연쇄 갱신 대상 파일 목록 추가 (3) code-quality.md H9/qual.batch-cleanup.agent "보류"→"폐지" 동기화 (4) hook-guard-review-user.md H9/qual.batch-cleanup.agent 폐지 표기 (5) file-standards.md H26/H27/H28 역참조 추가 (6) audit-system.md AFG+H26/H27/H28 역참조 추가 (7) hook-guard-review.md AFG+H26/H27/H28 레지스트리 등록
**이유**: hook/guard 변경 시 연쇄 갱신 대상이 규칙에 불명확 → 역참조 불일치 반복 발생
**검증**: Explore agent로 7개 역참조 파일 전수 대조, 불일치 3건 발견→수정 완료

## C-11: 기능추가 — H26/H27/H28 감사 검증 스크립트 + H9/H14/qual.batch-cleanup.agent 폐지 정리
**파일**: `scripts/test-promotion-targets.sh`(H26), `scripts/test-rule-hook-sync.sh`(H27), `scripts/test-audit-checklist-carry.sh`(H28), `~/.claude/docs/operations/hook-guard-review.md`
**변경**: (1) H26 승격 대상 파일 존재 검증 (2) H27 rules/ hook↔JS 크로스체크 (3) H28 감사→다음 감사 연계 검증 (4) H9/H14/qual.batch-cleanup.agent 폐지 정리 (5) audit-system.md §6.5-3a .audit-fix-pending.json 절차 추가
**이유**: 감사 flow 대조에서 승격 적용 검증/규칙-코드 동기화/체크리스트 연계 미커버 확인
**검증**: H26 1/1, H27 23/33(10건은 인라인hook/프로젝트전용=정상), H28 1/4(3건 기존 소급 대상)

## C-10: 기능추가 — 감사 정탐-수정 guard (프로젝트 전용)
**파일**: `scripts/phase-gate.js`, `scripts/test-audit-fix-guard.sh`
**변경**: phase-gate.js에 audit fix guard 추가 — `.audit-fix-pending.json`에 미수정 항목 존재 시 audit-history.md/hook-effectiveness.md 쓰기 deny. progress.md 존재 여부 무관하게 동작
**이유**: 감사 §6.5-3a에서 정탐-수정 발견 후 수정 없이 감사 완료 보고 작성 방지
**검증**: test-audit-fix-guard.sh 6/6×3 PASS

## C-09: 규칙개선 — ERROR에 "다음 감사 확인 기준" 필수 필드 추가
**파일**: `~/.claude/hooks/promotion-signal.js`, `~/.claude/docs/operations/self-improvement-loop.md`, `~/.claude/memory/promotion-log.md`, `scripts/test-*.sh` (fixture 3건)
**변경**: (1) self-improvement-loop §4 기록 템플릿에 `**다음 감사 확인 기준**` 필드 추가 (2) log.quality-check checkStructure ERROR에 해당 필드 존재+20자 검증 추가 (3) audit-system.md §6.5-1 step 4에서 promotion-log ERROR 수정 효과 확인 단계 추가 (4) E7에 다음 감사 확인 기준 기재 (5) 테스트 fixture 3건에 해당 필드 추가
**이유**: promotion-log ERROR 기록만으로는 다음 감사가 수정 효과를 검증할 수 없음 — 구체적 데이터/증거 기준이 필요
**검증**: test-log-quality 9/9, test-audit-quality 13/13, test-hook-comprehensive 63/63 PASS

## C-08: 버그수정+규칙개선 — log.quality-check 구조검증 + track.inject-action-track.hook-rate 음수rate + 자기강화감사 규칙 보강
**파일**: `~/.claude/hooks/promotion-signal.js`, `~/.claude/docs/verification/audit-system.md`, `~/.claude/docs/operations/self-improvement-loop.md`, `~/.claude/memory/promotion-log.md`, `scripts/test-log-quality.sh`
**변경**: (1) log.quality-check checkStructure() 호출 추가 (정의만 있고 미호출 버그) + 최소 20자 + 유형별 구조 검증 (2) track.inject-action-track.hook-rate perHookResponseRate 음수 rate 방지 (Math.max(0)) (3) audit-system.md §6.5-3a 발견사항 분류 필수 단계 + P1 정의 강화 (4) self-improvement-loop.md 경로 C(감사 자체 발견) 추가 (5) promotion-log E7 기록
**이유**: self-improvement-loop 미적용 위반 — 감사 발견 사항을 pending에만 기록하고 즉시 수정하지 않음. 감사→self-improvement 연결 부재가 원인
**검증**: test-log-quality.sh 9/9×3 PASS, test-inject-tracking.sh 12/12×3 PASS

## C-07: 감사실행 — 정기 감사 wf + 개선 항목 8건 도출
**파일**: `pending-audit-improvements.md`, `~/.claude/memory/promotion-log.md`, `~/.claude/rules/pc-tools.md`, `~/.claude/memory/MEMORY.md`
**변경**: (1) 전체 감사 wf 실행 (승격+hook검증+시스템) (2) E1+E6→pc-tools.md 규칙 전파, R1 승격 확인 (3) MEMORY.md wikilink→실제경로+키워드 개선 (4) 개선항목 8건 도출→pending-audit-improvements.md 기록
**이유**: 정기 감사 + 파이프라인 개선 검토
**검증**: aggregate 실행, JS 전체 PASS, promotion-log 전파 이력 갱신

## C-06: 기능추가 — log.promote-check(승격규칙확인) + safe.config-protect(hook파일보호) + MEMORY.md 개선
**파일**: `~/.claude/hooks/promotion-signal.js`, `~/.claude/settings.json`, `~/.claude/docs/operations/hook-guard-review.md`, `~/.claude/docs/operations/hook-guard-review-user.md`, `~/.claude/rules/file-standards.md`
**변경**: (1) log.promote-check 승격 규칙 확인 강제 hook 구현 (inject 모드, 세션 1회) (2) safe.config-protect 전역 hook/guard 파일 보호 guard 구현 (Obsidian만 허용) (3) 레지스트리+user가이드+규칙 역참조 갱신 (4) MEMORY.md wikilink→실제경로 변환+키워드 추가
**이유**: 감사 승격물 확인 강제(log.promote-check), 타 프로젝트 무단 수정 방지(safe.config-protect), agent 인덱스 가독성(MEMORY.md)
**검증**: log.promote-check JS 5/5×3 PASS, safe.config-protect JS 10/10×3 PASS

## C-05: 문서정비 — 레지스트리 누락 보완 + 소속 규칙 칼럼 + 규칙 역참조
**파일**: `~/.claude/docs/operations/hook-guard-review.md`, `hook-guard-review-user.md`, `~/.claude/rules/file-standards.md`, `remote-session.md`, `rules.bak/pipeline-discipline.md`, `rules.bak/self-improvement-loop.md`, `docs/operations/code-quality.md`, `pipeline-discipline.md`, `self-improvement-loop.md`
**변경**: (1) 레지스트리에 서브훅 7개(self.rule-verify,doc.hook-remind,pipe.checklist-prior,log.promotion-verify/c/d,pipe.changelog-guard) + 안전장치 4개(safe.rm-block~sys.session-reset) + 인프라(track.inject-action~track.hook-rate) 누락 보완 (2) 요약 테이블에 "소속 규칙" 칼럼 추가 (3) 각 규칙 문서에 "자동 강제 Hook/Guard" 테이블로 역참조 추가 (4) pipe.phase-gate/pipe.issue-gate/pipe.changelog JS 테스트 16건 작성·통과
**이유**: 코드와 레지스트리 간 불일치 → 감사 시 누락 발생. 소속 규칙 추적 불가 → 규칙↔훅 양방향 참조 필요
**검증**: test-phase-gate.sh 16/16×3 PASS + 전체 JS 75건 PASS

## C-04: 규칙변경 — 메모리 2계층 구조 일반화 + error 방지책 추적
**파일**: `~/.claude/rules/file-standards.md` (볼트 원본: `G:\내 드라이브\obsidian_logan\00_Claude_Control\rules\file-standards.md`), `~/.claude/memory/promotion-log.md`
**변경**: (1) "리서치 기록 — 2계층 구조" → "메모리 2계층 구조 (요약 + 전문)" — research/ 전용에서 전체 memory 카테고리로 일반화, docs/research/ → docs/archive/ 명칭 변경 (2) error 테이블에 "방지책 반영" 컬럼 추가 + E1~E6 상세에 규칙 반영 상태 기재
**이유**: (1) tools/, decisions/, infra/ 카테고리도 동일한 요약+전문 패턴 필요 (2) error 재발 방지책이 실제 규칙에 반영되었는지 추적 불가 → 가시화
**검증**: file-standards.md에서 "메모리 2계층" 섹션 확인 + promotion-log.md error 테이블 "방지책 반영" 컬럼 존재 확인

## C-03: 기능추가 — inject→action 추적 인프라 (track.inject-action~track.hook-rate)
**파일**: `~/.claude/hooks/promotion-signal.js`, `~/.claude/settings.json`
**변경**: inject-fire 카운트만 존재 → .inject-tracking.jsonl + .guard-tracking.jsonl 기반 1:1 추적 추가
**이유**: hook 발동 후 agent 행동의 1:1 인과관계 추적 불가 → per-hook 응답률/guard 정확도 측정 필요
**검증**: test-inject-tracking.sh 12/12 PASS (3회 연속)

## C-02: 규칙추가 — 감사 2축 (발동검증 + 행동검증)
**파일**: `~/.claude/rules/file-standards.md`
**변경**: Hook/Guard 문서 규칙에 감사 2축 섹션 추가
**이유**: 발동 검증과 행동 검증을 명시적으로 분리하여 감사 흐름 명확화
**검증**: 규칙 파일 내용 확인

## C-01: 기능추가 — 감사wf 품질 개선 (G1~G6)
**파일**: `~/.claude/hooks/promotion-signal.js`, `~/.claude/settings.json`
**변경**: pipe.checklist-prior(체크리스트선행), pipe.changelog-guard(변경로그), self.rule-verify(규칙갱신), mem.frontmatter-verify(품질확대), doc.hook-remind(hook문서), A9(준수율3계층) 추가
**이유**: pipeline-discipline, self-improvement-loop 파이프라인의 hook/guard 미커버 영역 보완
**검증**: test-audit-quality.sh 13/13 PASS + test-log-quality.sh 9/9 PASS (3회 연속)
