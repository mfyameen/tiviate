#!/usr/bin/env bash
# Checks tests-one-at-a-time.sh against a stand-in adb. The status keys come in no fixed order.
here=$(cd "$(dirname "$0")" && pwd); t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
cat > "$t/adb" <<'ADB'
#!/bin/sh
status() { for kv in "$@"; do printf 'INSTRUMENTATION_STATUS: %s\r\n' "$kv"; done; }
code() { printf 'INSTRUMENTATION_STATUS_CODE: %s\r\n' "$1"; }
case "$*" in
  *"pm list"*) printf 'instrumentation:app.x.test/app.tiviate.TiviateTestRunner (target=app.x)\r\n';;
  *"log true"*)
    status class=a.B test=one; code 1; status class=a.B test=one; code 0
    status test=two class=c.D; code 1; status test=two class=c.D; code 0;;
  *"class c.D#two "*) # hangs the first time, as the emulator sometimes does
    if [ -e hung ]; then printf 'OK (1 test)\r\n'; else : > hung; sleep 5; fi;;
  *"class a.B#one "*) printf 'OK (1 test)\r\n';;
  *) printf 'OK (0 tests)\r\n';;
esac
ADB
sed -i 's/^case "\$\*" in/echo "$*" >> calls\ncase "$*" in/' "$t/adb"
printf '#!/bin/sh\n' > "$t/gradlew"; chmod +x "$t/adb" "$t/gradlew"
out=$(cd "$t" && PATH="$t:$PATH" TEST_TIMEOUT=1 bash "$here/tests-one-at-a-time.sh" a.B,c.D -e cable true)
status=$?
want=$'1/2 passed a.B#one\n2/2 no result in time, trying once more: c.D#two\n2/2 passed c.D#two\n2/2 passed'
[ "$status" -eq 0 ] && [ "$out" = "$want" ] || { printf 'FAILED (exit %s)\n%s\n' "$status" "$out"; exit 1; }

# The whole suite in shards: only the listing is sharded, and an ignored test counts as skipped.
rm -f "$t/calls"
sed -i 's/\*"class c.D#two "\*) # hangs/*"class c.D#two "*) printf "OK (0 tests)\\r\\n";;\n  *"never"*) # hangs/' "$t/adb"
out=$(cd "$t" && PATH="$t:$PATH" LIST_ARGS="-e numShards 2 -e shardIndex 1" bash "$here/tests-one-at-a-time.sh" all)
status=$?
want=$'1/2 passed a.B#one\n2/2 skipped c.D#two\n2/2 passed'
[ "$status" -eq 0 ] && [ "$out" = "$want" ] &&
  grep -q 'log true -e numShards 2 -e shardIndex 1 ' "$t/calls" && ! grep -q 'class all' "$t/calls" &&
  ! grep 'class a.B#one' "$t/calls" | grep -q numShards && { echo ok; exit 0; }
printf 'FAILED sharded (exit %s)\n%s\n' "$status" "$out"; cat "$t/calls"; exit 1
