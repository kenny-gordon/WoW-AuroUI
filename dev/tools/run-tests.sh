#!/usr/bin/env bash
# Runs every offline test suite in dev/tests (helpers excluded), the ones that
# can load AuroBars alongside a second time with "both", prints PASS or FAIL
# for each and a summary, and exits non-zero if any suite fails.
#
# Usage: dev/tools/run-tests.sh [-v]    (-v: print every suite's output)
# The Lua to run them with is $LUA if set, else the newest LuaLS install in
# ~/.vscode/extensions (it runs scripts as plain Lua), else lua on PATH.

cd "$(dirname "$0")/../.." || exit 2

verbose=0
if [ "$1" = "-v" ]; then
    verbose=1
fi

# Files in dev/tests that are not suites themselves.
skip=" comm-harness "
# Suites that run a second time with AuroBars loaded too.
withBoth=" frames bars click groups "

lua="$LUA"
if [ -z "$lua" ]; then
    lua=$(ls -d "$HOME"/.vscode/extensions/sumneko.lua-*/server/bin/lua-language-server* 2>/dev/null \
        | grep -E 'lua-language-server(\.exe)?$' | sort -V | tail -n 1)
fi
if [ -z "$lua" ] && command -v lua >/dev/null 2>&1; then
    lua=lua
fi
if [ -z "$lua" ]; then
    echo "No Lua found: set LUA to a Lua 5.1 or 5.4 interpreter or the LuaLS executable." >&2
    exit 2
fi

passed=0
failed=()

runSuite() {
    local label="$1"
    shift
    local output status
    output=$("$lua" "$@" 2>&1)
    status=$?
    if [ $status -eq 0 ]; then
        passed=$((passed + 1))
        echo "PASS  $label"
        if [ $verbose -eq 1 ]; then
            echo "$output" | sed 's/^/      /'
        fi
    else
        failed+=("$label")
        echo "FAIL  $label"
        if [ $verbose -eq 1 ]; then
            echo "$output" | sed 's/^/      /'
        else
            echo "$output" | tail -n 20 | sed 's/^/      /'
        fi
    fi
}

for path in dev/tests/*.lua; do
    name=$(basename "$path" .lua)
    case "$skip" in *" $name "*) continue ;; esac
    runSuite "$name" "$path"
    case "$withBoth" in *" $name "*) runSuite "$name both" "$path" both ;; esac
done

total=$((passed + ${#failed[@]}))
echo
if [ ${#failed[@]} -eq 0 ]; then
    echo "All $total suites passed."
    exit 0
fi
echo "${#failed[@]} of $total suites failed: ${failed[*]}"
exit 1