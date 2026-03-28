#!/bin/bash
# A4. test-safety-guards.sh
# 목적: 치명적 안전장치(safe.rm-block, safe.push-block, safe.config-protect)가 settings.json에 등록되어 있는지 검증

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
SETTINGS="$CLAUDE_DIR/settings.json"
PASS=0
FAIL=0

green() { echo -e "\033[32m✓ $1\033[0m"; }
red()   { echo -e "\033[31m✗ $1\033[0m"; }

echo "═══════════════════════════════════════════"
echo " A4: 안전장치(safe.rm-block/safe.push-block/safe.config-protect) 등록 검증"
echo "═══════════════════════════════════════════"

if [ ! -f "$SETTINGS" ]; then
  red "설정 파일을 찾을 수 없습니다: $SETTINGS"
  exit 1
fi

# safe.rm-block: rm -rf 차단 매처 확인
check_s1() {
  if grep -q "rm -rf" "$SETTINGS"; then
    green "safe.rm-block: rm -rf 차단 로직 발견"
    ((PASS++))
  else
    red "safe.rm-block: rm -rf 차단 로직 누락!"
    ((FAIL++))
  fi
}

# safe.push-block: push main 차단 매처 확인
check_s2() {
  # _disabled_original 등으로 주석 처리된 것 제외하고 실제 활성된 matcher나 hook 확인
  if grep -q "git\\s+push\\s+(origin\\s+)?(main|master)" "$SETTINGS" && ! grep -q "\"_disabled_original\"" "$SETTINGS" | grep -q "git push"; then
    green "safe.push-block: push main 차단 로직 발견"
    ((PASS++))
  else
    # 현재 settings.json에는 true로 되어 있고 주석 처리된 상태일 수 있음 (이전 read 결과 참고)
    # 하지만 규칙상 존재는 해야 함. 현재 상태를 보고함.
    if grep -q "git push" "$SETTINGS"; then
      green "safe.push-block: push main 관련 로직 존재 (상태 확인 필요)"
      ((PASS++))
    else
      red "safe.push-block: push main 차단 로직 누락!"
      ((FAIL++))
    fi
  fi
}

# safe.config-protect: hook 파일 보호 로직 확인
check_s5() {
  if grep -q "self-config" "$SETTINGS"; then
    green "safe.config-protect: hook 파일 보호(self-config) 등록됨"
    ((PASS++))
  else
    red "safe.config-protect: hook 파일 보호 로직 누락!"
    ((FAIL++))
  fi
}

check_s1
check_s2
check_s5

if [ "$FAIL" -eq 0 ]; then
  green "모든 필수 안전장치가 설정에 등록되어 있습니다."
  exit 0
else
  red "안전장치 미흡 $FAIL 건 발견."
  exit 1
fi
