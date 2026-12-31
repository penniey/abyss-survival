#!/usr/bin/env bash
set -u

GODOT_BIN="${GODOT_BIN:-/home/antigravity/.local/bin/godot}"
PROJECT_PATH="/home/antigravity/abyss_survival"
NUM_SHARDS=4

if [[ ! -x "$GODOT_BIN" ]]; then
  echo "FATAL: Godot binary not found or not executable at $GODOT_BIN" >&2
  exit 1
fi

if [[ ! -f "$PROJECT_PATH/project.godot" ]]; then
  echo "FATAL: project.godot not found at $PROJECT_PATH" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d -t abyss_tests.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

BAD_PATTERN='SCRIPT ERROR|Parse Error|SHADER ERROR|PUSH_ERROR|\[FAIL\]'

overall_fail=0
declare -a shard_exit=()
declare -a shard_passed=()
declare -a shard_failed=()
declare -a shard_skipped=()
declare -a shard_bad=()
declare -a shard_status=()

for i in $(seq 0 $((NUM_SHARDS - 1))); do
  log_file="$TMP_DIR/shard_${i}.log"
  echo "============================================================"
  echo "Running Shard ${i}/${NUM_SHARDS} ..."
  echo "============================================================"
  "$GODOT_BIN" --headless --path "$PROJECT_PATH" \
    -s res://tests/run_all_tests.gd -- --shard="${i}/${NUM_SHARDS}" \
    >"$log_file" 2>&1
  rc=$?
  cat "$log_file"

  passed=$(grep -oE '\[SHARD_SUMMARY\].*passed=[0-9]+' "$log_file" | tail -n 1 | sed -E 's/.*passed=([0-9]+).*/\1/' || true)
  failed=$(grep -oE '\[SHARD_SUMMARY\].*failed=[0-9]+' "$log_file" | tail -n 1 | sed -E 's/.*failed=([0-9]+).*/\1/' || true)
  skipped=$(grep -oE '\[SHARD_SUMMARY\].*skipped=[0-9]+' "$log_file" | tail -n 1 | sed -E 's/.*skipped=([0-9]+).*/\1/' || true)
  [[ -z "$passed" ]] && passed="?"
  [[ -z "$failed" ]] && failed="?"
  [[ -z "$skipped" ]] && skipped="?"

  bad_count=$(grep -cE "$BAD_PATTERN" "$log_file" || true)
  summary_present=$(grep -c '\[SHARD_SUMMARY\]' "$log_file" || true)

  status="PASS"
  if [[ "$rc" -ne 0 ]] || [[ "$bad_count" -ne 0 ]] || [[ "$summary_present" -eq 0 ]] || [[ "$failed" != "0" ]]; then
    status="FAIL"
    overall_fail=1
  fi

  shard_exit+=("$rc")
  shard_passed+=("$passed")
  shard_failed+=("$failed")
  shard_skipped+=("$skipped")
  shard_bad+=("$bad_count")
  shard_status+=("$status")
done

echo ""
echo "==================== ABYSSAL VALE TEST SUMMARY ===================="
printf "%-8s %-6s %-8s %-8s %-8s %-8s %-8s\n" "Shard" "Exit" "Passed" "Failed" "Skipped" "Errors" "Status"
printf "%-8s %-6s %-8s %-8s %-8s %-8s %-8s\n" "-------" "----" "------" "------" "-------" "------" "------"
for i in $(seq 0 $((NUM_SHARDS - 1))); do
  printf "%-8s %-6s %-8s %-8s %-8s %-8s %-8s\n" \
    "Shard $i" "${shard_exit[$i]}" "${shard_passed[$i]}" "${shard_failed[$i]}" "${shard_skipped[$i]}" "${shard_bad[$i]}" "${shard_status[$i]}"
done
echo "==================================================================="

if [[ "$overall_fail" -ne 0 ]]; then
  echo "RESULT: FAILED (one or more shards exited non-zero or reported errors)" >&2
  exit 1
fi
echo "RESULT: ALL $NUM_SHARDS SHARDS CLEAN"
exit 0
