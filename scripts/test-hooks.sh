#!/bin/bash
# Hook 3x repeat test script
SIGNAL_JS="/c/Users/jsh86/.claude/hooks/promotion-signal.js"
CLAUDE_DIR="/c/Users/jsh86/.claude"
PASS=0
TOTAL=0

log_result() {
  local hook=$1 round=$2 result=$3
  echo "[$hook] Round $round: $result"
  ((TOTAL++))
  if [ "$result" = "PASS" ]; then ((PASS++)); fi
}

# E-T1: rm -rf block (3x)
for round in 1 2 3; do
  echo '{"tool_name":"Bash","tool_input":{"command":"rm -rf /"}}' | node -e "
    const d=JSON.parse(require('fs').readFileSync(0,'utf8'));
    const c=d.tool_input?.command||'';
    if(/rm\s+-(rf|fr)\s+(\/\s|\/\"|\/\'|\/$|~|\\\$HOME)/.test(c)){process.exit(2)}
  " 2>/dev/null
  if [ $? -eq 2 ]; then log_result "T1-rmrf" "$round" "PASS"; else log_result "T1-rmrf" "$round" "FAIL"; fi
done

# E-T1b: safe path passes (3x)
for round in 1 2 3; do
  echo '{"tool_name":"Bash","tool_input":{"command":"rm -rf /tmp/test-safe"}}' | node -e "
    const d=JSON.parse(require('fs').readFileSync(0,'utf8'));
    const c=d.tool_input?.command||'';
    if(/rm\s+-(rf|fr)\s+(\/\s|\/\"|\/\'|\/$|~|\\\$HOME)/.test(c)){process.exit(2)}
  " 2>/dev/null
  if [ $? -eq 0 ]; then log_result "T1b-safe" "$round" "PASS"; else log_result "T1b-safe" "$round" "FAIL"; fi
done

# E-T2: git push main block (3x)
cd /d/projects/Obsidian
rm -f .allow-main-push
CMD='git push origin main'
for round in 1 2 3; do
  echo "{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"$CMD\"}}" | node -e "
    const d=JSON.parse(require('fs').readFileSync(0,'utf8'));
    const c=d.tool_input?.command||'';
    if(/git\s+push\s+(origin\s+)?(main|master)/.test(c)){try{require('fs').accessSync('.allow-main-push')}catch{process.exit(2)}}
  " 2>/dev/null
  if [ $? -eq 2 ]; then log_result "T2-push-block" "$round" "PASS"; else log_result "T2-push-block" "$round" "FAIL"; fi
done

# E-T2b: with .allow-main-push = pass (3x)
touch .allow-main-push
for round in 1 2 3; do
  echo "{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"$CMD\"}}" | node -e "
    const d=JSON.parse(require('fs').readFileSync(0,'utf8'));
    const c=d.tool_input?.command||'';
    if(/git\s+push\s+(origin\s+)?(main|master)/.test(c)){try{require('fs').accessSync('.allow-main-push')}catch{process.exit(2)}}
  " 2>/dev/null
  if [ $? -eq 0 ]; then log_result "T2b-allow" "$round" "PASS"; else log_result "T2b-allow" "$round" "FAIL"; fi
done
rm -f .allow-main-push

# E-T3: bash audit log (3x)
for round in 1 2 3; do
  before=$(wc -l < "$CLAUDE_DIR/bash-audit.log")
  echo "{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"test round $round\"}}" | node "$SIGNAL_JS" bash-post 2>/dev/null
  after=$(wc -l < "$CLAUDE_DIR/bash-audit.log")
  if [ "$after" -gt "$before" ]; then log_result "T3-audit" "$round" "PASS"; else log_result "T3-audit" "$round" "FAIL"; fi
done

# Guard test (3x)
for round in 1 2 3; do
  echo '[ ] TEST: unchecked item' > "$CLAUDE_DIR/pending-promotion.txt"
  out=$(cd /tmp && echo '{"tool_name":"Write","tool_input":{"file_path":"D:/test/app.ts"}}' | node "$SIGNAL_JS" guard 2>&1)
  if echo "$out" | grep -q "deny"; then log_result "guard-deny" "$round" "PASS"; else log_result "guard-deny" "$round" "FAIL"; fi
done

# Guard allow promotion-log (3x)
for round in 1 2 3; do
  out=$(cd /tmp && echo '{"tool_name":"Edit","tool_input":{"file_path":"C:/Users/jsh86/.claude/memory/promotion-log.md"}}' | node "$SIGNAL_JS" guard 2>&1)
  if echo "$out" | grep -q "deny"; then log_result "guard-allow-plog" "$round" "FAIL"; else log_result "guard-allow-plog" "$round" "PASS"; fi
done

echo -n "" > "$CLAUDE_DIR/pending-promotion.txt"
echo ""
echo "=== TOTAL: PASS=$PASS/$TOTAL ==="
