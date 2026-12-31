#!/bin/sh
# smoke.sh — end-to-end check of bscreen against live blood-browser (page API :9223).
#   BIN=./target/bscreen scripts/smoke.sh
set -eu

BIN="${BIN:-./target/bscreen}"
URL="${SMOKE_URL:-https://example.com}"
OTHER='data:text/html,<h1>bscreen other page</h1><p>different pixels</p>'
TMP="${TMPDIR:-/tmp}/bscreen-smoke.$$"
mkdir -p "$TMP"
trap 'rm -rf "$TMP"' EXIT

fail() { echo "SMOKE FAIL: $*" >&2; exit 1; }

[ -x "$BIN" ] || fail "no binary at $BIN (build: blood build bscreen.main -o target/bscreen)"
BIN="$(cd "$(dirname "$BIN")" && pwd)/$(basename "$BIN")"

echo "[1] doctor: blood-browser page API"
"$BIN" doctor > "$TMP/doctor.txt" || fail "doctor failed: $(cat "$TMP/doctor.txt")"
grep -q 'OK' "$TMP/doctor.txt" || fail "doctor: $(cat "$TMP/doctor.txt")"

echo "[2] snap + diff: identical captures compare equal"
"$BIN" snap "$URL" -o "$TMP/a.png" --width 800 --height 600 | grep -q 'bytes PNG' || fail "snap a"
"$BIN" snap "$URL" -o "$TMP/b.png" --width 800 --height 600 | grep -q 'bytes PNG' || fail "snap b"
file "$TMP/a.png" | grep -q 'PNG image data, 800 x 600' || fail "snap a is not an 800x600 PNG"
"$BIN" diff "$TMP/a.png" "$TMP/b.png" > "$TMP/same.txt" || fail "identical images differ: $(cat "$TMP/same.txt")"
grep -q '0/480000 pixels differ (0.00%)' "$TMP/same.txt" || fail "same metrics: $(cat "$TMP/same.txt")"

echo "[3] diff: different pages report mismatches and write an overlay"
"$BIN" snap "$OTHER" -o "$TMP/c.png" --width 800 --height 600 | grep -q 'bytes PNG' || fail "snap c"
RC=0
"$BIN" diff "$TMP/a.png" "$TMP/c.png" --diff "$TMP/d.png" > "$TMP/diff.txt" || RC=$?
[ "$RC" -eq 1 ] || fail "diff exit code $RC, want 1"
grep -q 'pixels differ' "$TMP/diff.txt" || fail "diff metrics: $(cat "$TMP/diff.txt")"
grep -q 'max delta 255' "$TMP/diff.txt" || fail "max delta: $(cat "$TMP/diff.txt")"
grep -q 'diff image: ' "$TMP/diff.txt" || fail "diff image line: $(cat "$TMP/diff.txt")"
file "$TMP/d.png" | grep -q 'PNG image data, 800 x 600' || fail "diff overlay is not a PNG"

echo "[4] suite: first run writes baselines, second run passes"
cat > "$TMP/suite.toml" <<'EOF'
name = "smoke"
out = "snaps"

[[page]]
name = "example"
url = "https://example.com"
width = 800
height = 600

[[page]]
name = "other"
url = "data:text/html,<h1>bscreen other page</h1><p>different pixels</p>"
width = 400
height = 300
EOF
( cd "$TMP" && "$BIN" suite suite.toml --update --report report.md > "$TMP/upd.txt" ) || fail "suite --update failed"
grep -q '2 written, 0 failed' "$TMP/upd.txt" || fail "update summary: $(cat "$TMP/upd.txt")"
[ -s "$TMP/snaps/example.png" ] && [ -s "$TMP/snaps/other.png" ] || fail "baselines not written"
( cd "$TMP" && "$BIN" suite suite.toml --report report.md > "$TMP/pass.txt" ) || fail "second suite run failed: $(cat "$TMP/pass.txt")"
grep -q '2 ok, 0 written, 0 failed' "$TMP/pass.txt" || fail "pass summary: $(cat "$TMP/pass.txt")"
grep -q '| example | ok |' "$TMP/report.md" || fail "report.md: $(cat "$TMP/report.md")"

echo "[5] suite: a changed baseline is a FAIL with a diff image"
cp "$TMP/c.png" "$TMP/snaps/example.png"
RC=0
( cd "$TMP" && "$BIN" suite suite.toml --report report.md > "$TMP/fail.txt" ) || RC=$?
[ "$RC" -eq 1 ] || fail "failing suite exit code $RC, want 1"
grep -q '^FAIL  example' "$TMP/fail.txt" || fail "FAIL line: $(cat "$TMP/fail.txt")"
grep -q '1 ok, 0 written, 1 failed' "$TMP/fail.txt" || fail "fail summary: $(cat "$TMP/fail.txt")"
[ -s "$TMP/snaps/example.diff.png" ] || fail "diff image not written"
grep -q '| example | FAIL |' "$TMP/report.md" || fail "report.md FAIL: $(cat "$TMP/report.md")"

echo "[6] errors are explained"
RC=0
"$BIN" snap "$URL" > /dev/null 2> "$TMP/err" || RC=$?
[ "$RC" -eq 1 ] || fail "snap without -o exit $RC, want 1"
grep -q 'snap needs -o FILE' "$TMP/err" || fail "snap error: $(cat "$TMP/err")"
RC=0
"$BIN" diff "$TMP/a.png" "$TMP/missing.png" > /dev/null 2> "$TMP/err2" || RC=$?
[ "$RC" -eq 1 ] || fail "missing file exit $RC, want 1"
grep -q 'cannot read' "$TMP/err2" || fail "missing file message: $(cat "$TMP/err2")"

echo "SMOKE OK (bscreen: snap, pixel diff, overlay, suite baselines + FAIL detection, report)"
