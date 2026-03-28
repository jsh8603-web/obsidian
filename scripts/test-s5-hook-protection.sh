#!/bin/bash
# safe.config-protect: 전역 hook/guard 파일 보호 테스트
# settings.json PreToolUse(Write|Edit) 인라인 가드

PASS=0; FAIL=0; TOTAL=0

# safe.config-protect guard 로직을 별도 JS로 추출 (escaping 문제 방지)
cat > /tmp/test-s5-guard.js << 'JSEOF'
const d = JSON.parse(require('fs').readFileSync(0, 'utf8'));
const f = d.file_path || '';
const p = d.cwd || '';

// home 경로 기반 판별
const h = require('os').homedir().replace(/\\/g, '/');
const fn = f.replace(/\\/g, '/');

// ~/.claude/hooks/* 또는 ~/.claude/settings.json만 보호
if (!fn.startsWith(h + '/.claude/hooks/') && fn !== h + '/.claude/settings.json') {
  console.log('allow');
  process.exit(0);
}

// CWD가 Obsidian 프로젝트인지
if (/projects[\\/\\\\]Obsidian/i.test(p) || /obsidian_logan/i.test(p)) {
  console.log('allow');
  process.exit(0);
}

console.log('deny');
JSEOF

run_test() {
  local desc="$1" file_path="$2" cwd="$3" expect="$4"
  TOTAL=$((TOTAL+1))

  local actual
  actual=$(printf '{"file_path":"%s","cwd":"%s"}' "$file_path" "$cwd" | node /tmp/test-s5-guard.js)

  if [ "$actual" = "$expect" ]; then
    echo "  ✅ $desc"
    PASS=$((PASS+1))
  else
    echo "  ❌ $desc (expected=$expect actual=$actual)"
    FAIL=$((FAIL+1))
  fi
}

echo "=== safe.config-protect: 전역 hook/guard 파일 보호 ==="

# deny 케이스: 타 프로젝트에서 hooks/ 수정
run_test "hooks/promotion-signal.js — 타 프로젝트 deny" \
  'C:/Users/jsh86/.claude/hooks/promotion-signal.js' \
  'D:/projects/SomeOther' "deny"

# deny 케이스: 타 프로젝트에서 settings.json 수정
run_test "settings.json — 타 프로젝트 deny" \
  'C:/Users/jsh86/.claude/settings.json' \
  'D:/projects/SomeOther' "deny"

# deny 케이스: Windows 백슬래시 경로
run_test "hooks/ Windows 경로 — 타 프로젝트 deny" \
  'C:\\Users\\jsh86\\.claude\\hooks\\promotion-signal.js' \
  'D:/projects/SomeOther' "deny"

# allow 케이스: Obsidian에서 hooks/ 수정
run_test "hooks/ — Obsidian allow" \
  'C:/Users/jsh86/.claude/hooks/promotion-signal.js' \
  'D:/projects/Obsidian' "allow"

# allow 케이스: Obsidian에서 settings.json 수정
run_test "settings.json — Obsidian allow" \
  'C:/Users/jsh86/.claude/settings.json' \
  'D:/projects/Obsidian' "allow"

# allow 케이스: obsidian_logan
run_test "hooks/ — obsidian_logan allow" \
  'C:/Users/jsh86/.claude/hooks/promotion-signal.js' \
  'G:/obsidian_logan' "allow"

# allow 케이스: 일반 docs 파일
run_test "docs/ 파일 — 타 프로젝트 allow" \
  'C:/Users/jsh86/.claude/docs/operations/hook-guard-review.md' \
  'D:/projects/SomeOther' "allow"

# allow 케이스: rules 파일
run_test "rules/ 파일 — 타 프로젝트 allow" \
  'C:/Users/jsh86/.claude/rules/file-standards.md' \
  'D:/projects/SomeOther' "allow"

# allow 케이스: 프로젝트 로컬 settings.local.json
run_test "settings.local.json — 타 프로젝트 allow" \
  'D:/projects/SomeOther/.claude/settings.local.json' \
  'D:/projects/SomeOther' "allow"

# allow 케이스: settings/ 폴더 (존재하지 않으나, settings.json만 보호)
run_test "settings/ 폴더 내 파일 — 타 프로젝트 allow" \
  'C:/Users/jsh86/.claude/settings/custom.json' \
  'D:/projects/SomeOther' "allow"

echo ""
echo "=== 결과: $PASS/$TOTAL PASS, $FAIL FAIL ==="
[ $FAIL -eq 0 ] && echo "ALL PASS ✅" || echo "FAILURES ❌"

rm -f /tmp/test-s5-guard.js
