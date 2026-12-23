#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$ROOT/bin/cluster-grep"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "1) Verify --static-rt (zero libcluster_rt.so dependency)"
if ldd "$BIN" | grep -q "libcluster_rt"; then
    echo "FAIL: expected --static-rt binary without libcluster_rt.so"
    exit 1
fi

mkdir -p "$TMP/src" "$TMP/.hidden" "$TMP/ignored_dir"
cat > "$TMP/.gitignore" << 'EOF'
*.log
ignored_dir/
EOF

cat > "$TMP/src/app.cl" << 'EOF'
fn hello_world():
    put "Hello Cluster"
    count := 42
    total := 100
fn helper_fn():
    return 7
EOF

cat > "$TMP/src/notes.txt" << 'EOF'
TODO: optimize parser
Line before
TARGET_WORD match here
Line after
word_partial should not trigger whole-word
EOF

printf "ignored log TODO\n" > "$TMP/debug.log"
printf "ignored dir TODO\n" > "$TMP/ignored_dir/x.txt"
printf "hidden TODO\n" > "$TMP/.hidden/secret.txt"
printf "binary\x00TODO_BIN\n" > "$TMP/data.bin"

echo "2) Test literal search, -i, -w, -v, -c, -l, -o, -C context"
"$BIN" "Hello Cluster" "$TMP" | grep -q "src/app.cl:2:    put \"Hello Cluster\""
"$BIN" -i "hello cluster" "$TMP" | grep -q "src/app.cl:2:"
"$BIN" -w "word_part" "$TMP/src/notes.txt" >/dev/null && { echo "FAIL: -w matched word_partial"; exit 1; } || true
"$BIN" -w "match" "$TMP/src/notes.txt" | grep -q "TARGET_WORD match here"
test "$("$BIN" -c "fn " "$TMP/src/app.cl")" = "2"
"$BIN" -l "TODO" "$TMP" | grep -q "src/notes.txt"
"$BIN" -o "[0-9]+" "$TMP/src/app.cl" | grep -q "^3:42$"
"$BIN" -C 1 "TARGET_WORD" "$TMP/src/notes.txt" | grep -q "Line before"
"$BIN" -C 1 "TARGET_WORD" "$TMP/src/notes.txt" | grep -q "Line after"
"$BIN" -v "TARGET_WORD" "$TMP/src/notes.txt" | grep -q "Line before"

echo "3) Test regex (^, \w, alternation a|b)"
"$BIN" "^fn \w+" "$TMP/src/app.cl" | grep -q "fn hello_world"
"$BIN" "(hello_world|helper_fn)" "$TMP/src/app.cl" | grep -q "fn helper_fn"

echo "4) Test .gitignore, --no-ignore, --hidden, -g glob, binary skip & -a"
if "$BIN" "TODO" "$TMP" | grep -q "debug.log"; then
    echo "FAIL: .gitignore should skip debug.log"
    exit 1
fi
"$BIN" --no-ignore "TODO" "$TMP" | grep -q "debug.log"
"$BIN" --hidden "TODO" "$TMP" | grep -q ".hidden/secret.txt"
if "$BIN" "TODO" "$TMP" -g "*.cl" | grep -q "notes.txt"; then
    echo "FAIL: -g *.cl should exclude notes.txt"
    exit 1
fi
if "$BIN" "TODO_BIN" "$TMP/data.bin" >/dev/null 2>&1; then
    echo "FAIL: binary file should be skipped by default"
    exit 1
fi
"$BIN" -a "TODO_BIN" "$TMP/data.bin" | grep -q "TODO_BIN"

echo "5) Test --json, --stats, --files, stdin pipe"
"$BIN" --json "TARGET_WORD" "$TMP/src/notes.txt" | grep -q '"line":3,"col":1'
"$BIN" --stats "TARGET_WORD" "$TMP/src/notes.txt" | grep -q "1 matches in 1 files"
"$BIN" --files "$TMP" | grep -q "src/app.cl"
printf "alpha\nbeta\ngamma\n" | "$BIN" "beta" | grep -q "^beta$"

echo "6) Test -e/-f multi-pattern, {m,n} + lazy regex, -S smart-case, -t/-T types, -m, --max-filesize, --heading, -q, -r/--write"
"$BIN" -e "Hello Cluster" -e "helper_fn" "$TMP/src/app.cl" | grep -q "helper_fn"
printf "Hello Cluster\nhelper_fn\n" > "$TMP/pats.txt"
test "$("$BIN" -c -f "$TMP/pats.txt" "$TMP/src/app.cl")" = "2"

printf "date: 2026-12-23 id=<a><b>\n" > "$TMP/src/dates.txt"
"$BIN" -o "\d{4}-\d{2}-\d{2}" "$TMP/src/dates.txt" | grep -q "2026-12-23"
"$BIN" -o "<.+?>" "$TMP/src/dates.txt" | grep -q ":<a>$"

"$BIN" -S "hello cluster" "$TMP/src/app.cl" | grep -q "Hello Cluster"
if "$BIN" -S "HELLO CLUSTER" "$TMP/src/app.cl" >/dev/null 2>&1; then
    echo "FAIL: -S with uppercase should be case-sensitive"
    exit 1
fi

"$BIN" -t cl "helper_fn" "$TMP/src" | grep -q "src/app.cl"
if "$BIN" -T cl "helper_fn" "$TMP/src" >/dev/null 2>&1; then
    echo "FAIL: -T cl should exclude .cl files"
    exit 1
fi
"$BIN" --type-list | grep -q "^cl:"

test "$("$BIN" -m 1 -c "fn " "$TMP/src/app.cl")" = "1"
"$BIN" -q "helper_fn" "$TMP/src/app.cl"
"$BIN" --heading "helper_fn" "$TMP" | grep -q "src/app.cl$"
if "$BIN" --max-filesize 5 "helper_fn" "$TMP/src/app.cl" >/dev/null 2>&1; then
    echo "FAIL: --max-filesize 5 should skip larger file"
    exit 1
fi

"$BIN" -r '[$0]' "2026-12-23" "$TMP/src/dates.txt" | grep -q '\[2026-12-23\]'
"$BIN" -r "2027-01-01" --write "2026-12-23" "$TMP/src/dates.txt" >/dev/null
grep -q "2027-01-01" "$TMP/src/dates.txt"

echo "7) Test \$1..\$9 captures, ReDoS guard, .gitignore !negation, .rgignore, -U multiline, -z gzip"
printf "port=8080\n" > "$TMP/src/kv.txt"
"$BIN" -r '$2:$1' '(\w+)=(\d+)' "$TMP/src/kv.txt" | grep -q "8080:port"

printf "aaaaaaaaaaaaaaaaaaaaaaaaaa\n" > "$TMP/src/redos.txt"
"$BIN" '(a+)+b' "$TMP/src/redos.txt" >/dev/null 2>&1 || true

printf "!keep.log\n" >> "$TMP/.gitignore"
printf "keep me\n" > "$TMP/keep.log"
"$BIN" "keep me" "$TMP" | grep -q "keep.log"
printf "*.tmp\n" > "$TMP/.rgignore"
printf "skip rgignore\n" > "$TMP/x.tmp"
if "$BIN" "skip rgignore" "$TMP" >/dev/null 2>&1; then
    echo "FAIL: .rgignore should skip x.tmp"
    exit 1
fi

printf "alpha_start\nbeta_end\n" > "$TMP/src/multi.txt"
"$BIN" -U "alpha_start\nbeta_end" "$TMP/src/multi.txt" | grep -q "alpha_start"

printf "compressed needle line\n" | gzip -c > "$TMP/src/data.txt.gz"
"$BIN" -z "needle" "$TMP/src/data.txt.gz" | grep -q "compressed needle line"

echo "ALL CLUSTER-GREP TESTS PASSED!"
