#!/usr/bin/env bash
# Runs each device test in its own instrumentation, clearing app data between them. Android Test
# Orchestrator does the same job, but on these emulators it sometimes stops between tests and never resumes.
# Usage: tests-one-at-a-time.sh <comma separated test classes, or "all"> [-e name value]...
# LIST_ARGS, such as "-e numShards 4 -e shardIndex 0", chooses which of them this run takes.
classes=$1; shift
./gradlew :app:installDebug :app:installDebugAndroidTest || exit 1
line=$(adb shell pm list instrumentation </dev/null | tr -d '\r' | grep TiviateTestRunner) || { echo "Test app not installed"; exit 1; }
runner=$(sed 's/^instrumentation:\([^ ]*\).*/\1/' <<<"$line")
app=$(sed 's/.*(target=\(.*\))$/\1/' <<<"$line")
only=(-e class "$classes"); [ "$classes" = all ] && only=()
tests=$(adb shell am instrument -w -r -e log true $LIST_ARGS "${only[@]}" "$@" "$runner" </dev/null | tr -d '\r' | awk '
  /^INSTRUMENTATION_STATUS: class=/ { sub(/.*class=/, ""); c = $0 }
  /^INSTRUMENTATION_STATUS: test=/  { sub(/.*test=/, ""); t = $0 }
  /^INSTRUMENTATION_STATUS_CODE:/   { if (c != "" && t != "" && !seen[c "#" t]++) print c "#" t; c = t = "" }')
total=$(grep -c '#' <<<"$tests")
[ "$total" -gt 0 ] || { echo "No tests found"; exit 1; }
n=0; failed=0
for t in $tests; do
  n=$((n + 1))
  for attempt in 1 2; do
    adb shell pm clear "$app" </dev/null >/dev/null
    out=$(set -o pipefail; timeout "${TEST_TIMEOUT:-300}" adb shell am instrument -w -e class "$t" "$@" "$runner" </dev/null | tr -d '\r')
    [ $? -eq 124 ] && [ "$attempt" -eq 1 ] || break
    echo "$n/$total no result in time, trying once more: $t"
  done
  if grep -q '^OK (0 tests)' <<<"$out"; then
    echo "$n/$total skipped $t"
  elif grep -q '^OK (1 test)' <<<"$out"; then
    echo "$n/$total passed $t"
  else
    failed=$((failed + 1)); echo "$n/$total FAILED $t"; echo "$out" | tail -n 40
    adb shell dumpsys window </dev/null | grep -E "mCurrentFocus|mFocusedApp" # what was in front
  fi
done
echo "$((total - failed))/$total passed"
[ "$failed" -eq 0 ]
