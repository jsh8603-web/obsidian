# Obsidian — 감사 프로젝트

> [!CAUTION]
> **[전역 시스템 첫 관문]**
> 작업을 시작하기 전, 반드시 먼저 `~/.claude/rules/file-standards.md` 의 **[전역 인덱스 열람 및 기록 의무]** 표를 숙지하십시오. 시스템의 모든 작업(설계, 메모리, 운영, 도메인 등)은 지정된 인덱스를 거쳐야 하며, 이를 어길 시 시스템 레벨의 Guard(H29, H10-b)에 의해 즉각 차단됩니다!

Claude Code 설정 시스템(`~/.claude/`)의 **감사 전담 프로젝트**.

## 역할

- Claudian 감사 워크플로우 (promotion-audit.md Phase 0.5~6.7)
- Hook/Guard 구현·검토·테스트 관리
- 자기강화감사 루프 (프로세스/규칙 자체 개선 → 체크리스트 → 검증)

## Auto Triggers

| 트리거 | 실행 |
|--------|------|
| `감사 wf` / `정기 감사` | audit-wf 전체 (3개 순차: 승격→hook→시스템) |
| `승격 리뷰` | audit-promotion.md (Phase 0.5+1+2+3M) |
| `hook 검증` / `hook 테스트` | audit-hook-verify.md (발동+행동+성능) |
| `시스템 점검` | audit-system.md (연결+정리+자기강화) |
| `hook 구현` | hook-guard-review.md 미구현 항목 구현 |

## 참조 포인터

| 상황 | 참조 대상 |
|------|----------|
| 감사 마스터 | `~/.claude/docs/verification/promotion-audit.md` (포인터) |
| hook 검증 상세 | `~/.claude/docs/verification/audit-hook-verify.md` |
| 승격 감사 상세 | `~/.claude/docs/verification/audit-promotion.md` |
| 시스템 정리 상세 | `~/.claude/docs/verification/audit-system.md` |
| hook 레지스트리 | `~/.claude/docs/operations/hook-guard-review.md` |
| hook E2E 테스트 | `~/.claude/skills/cross-verify/e2e-hook-testing.md` |
| 기록 기준/예시 | `~/.claude/memory/promotion-log.md` |
| hook 구조 노하우 | `~/.claude/memory/tools/claude-code-hooks.md` |

## 감사 프로젝트 예외 규칙

이 프로젝트는 `~/.claude/` 파일을 직접 수정하는 것이 주 작업이므로:

1. **guard/inject/analyze skip**: `promotion-signal.js`에서 `projects/Obsidian` 경로 감지 시 자동 skip
2. **시그널 필터**: `~/.claude/` 파일 Write/Edit은 output 시그널로 수집하지 않음
3. **런타임 파일 직접 조작 가능**: `pending-promotion.txt`, `session-signals.jsonl` 등 (테스트용)
4. **안전 가드는 유지**: rm-rf, push main 차단은 어디서든 동작
5. **Phase 게이트(H7)**: 이 프로젝트의 `settings.local.json`에만 등록 (전역 영향 없음)
6. **hook 테스트 시 의도적 시그널/guard 발동은 정상** — 테스트 목적임을 인지
