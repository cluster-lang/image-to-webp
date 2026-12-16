#!/usr/bin/env bash
# End-to-end CLI tests for cluster-image-to-webp.
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 1

FIX="$ROOT/tests/fixtures"
BIN="${BIN:-$ROOT/bin/cluster-image-to-webp}"
if [ ! -x "$BIN" ]; then
    echo "Building $BIN ..."
    mkdir -p "$ROOT/bin"
    cl build "$ROOT/src/main.cl" --clil -o "$BIN" || exit 1
fi

TMP="$(mktemp -d /tmp/opencode/iw-cli-XXXXXX)"
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0
OUT=""
RC=0

ok() { PASS=$((PASS + 1)); }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $*"; }

assert_eq() {
    if [ "$1" = "$2" ]; then ok; else bad "$3 (got [$1] want [$2])"; fi
}
assert_contains() {
    case "$1" in
        *"$2"*) ok ;;
        *) bad "$3 (missing [$2] in output)" ;;
    esac
}
assert_not_contains() {
    case "$1" in
        *"$2"*) bad "$3 (unexpected [$2] in output)" ;;
        *) ok ;;
    esac
}
assert_file() {
    if [ -f "$1" ]; then ok; else bad "$2 (missing file $1)"; fi
}
assert_no_file() {
    if [ -e "$1" ]; then bad "$2 (unexpected file $1)"; else ok; fi
}
run_capture() {
    OUT=$("$BIN" "$@" 2>&1)
    RC=$?
}
img_info() {
    python3 - "$1" <<'PY'
import sys
from PIL import Image
try:
    im = Image.open(sys.argv[1])
    im.load()
    has_alpha = 1 if 'A' in im.getbands() else 0
    print(f"{im.format} {im.size[0]} {im.size[1]} {has_alpha}")
except Exception:
    print("ERROR")
PY
}
file_size() {
    stat -c%s "$1" 2>/dev/null || echo 0
}

echo "== help / version =="
run_capture --help
assert_eq "$RC" "0" "help exit 0"
assert_contains "$OUT" "Interactive wizard" "help mentions interactive wizard"
assert_contains "$OUT" "--lossless" "help mentions lossless"
run_capture --version
assert_eq "$RC" "0" "version exit 0"
assert_contains "$OUT" "cluster-image-to-webp 1.0.0" "version text"

echo "== single file conversion =="
mkdir -p "$TMP/single"
cp "$FIX/sample.png" "$TMP/single/pic.png"
run_capture "$TMP/single/pic.png" --no-color
assert_eq "$RC" "0" "single png exit 0"
assert_contains "$OUT" "1 converted" "single png summary"
assert_contains "$OUT" "Backend:" "single png backend line"
assert_file "$TMP/single/pic.webp" "single png default output"
assert_eq "$(img_info "$TMP/single/pic.webp")" "WEBP 320 240 0" "single png output format/dims"
assert_eq "$(img_info "$TMP/single/pic.png")" "PNG 320 240 0" "source png untouched"

echo "== supported input formats =="
for ext in png jpg gif bmp tiff webp; do
    mkdir -p "$TMP/fmt-$ext"
    cp "$FIX/sample.$ext" "$TMP/fmt-$ext/in.$ext"
    run_capture "$TMP/fmt-$ext/in.$ext" -o "$TMP/fmt-$ext/out.webp" --quiet
    assert_eq "$RC" "0" "convert $ext exit 0"
    assert_file "$TMP/fmt-$ext/out.webp" "convert $ext output exists"
    info="$(img_info "$TMP/fmt-$ext/out.webp")"
    case "$info" in
        WEBP*) ok ;;
        *) bad "convert $ext produced [$info]" ;;
    esac
done

echo "== alpha preservation =="
mkdir -p "$TMP/alpha"
cp "$FIX/alpha.png" "$TMP/alpha/alpha.png"
run_capture "$TMP/alpha/alpha.png" -o "$TMP/alpha/alpha.webp" --quiet
assert_eq "$RC" "0" "alpha png convert exit 0"
assert_eq "$(img_info "$TMP/alpha/alpha.webp")" "WEBP 96 72 1" "alpha preserved"

echo "== presets, quality, lossless =="
mkdir -p "$TMP/presets"
for p in tiny balanced best lossless; do
    run_capture "$FIX/sample.jpg" -o "$TMP/presets/$p.webp" -p "$p" --quiet
    assert_eq "$RC" "0" "preset $p exit 0"
done
sz_tiny=$(file_size "$TMP/presets/tiny.webp")
sz_bal=$(file_size "$TMP/presets/balanced.webp")
sz_best=$(file_size "$TMP/presets/best.webp")
sz_loss=$(file_size "$TMP/presets/lossless.webp")
if [ "$sz_tiny" -lt "$sz_bal" ]; then ok; else bad "tiny ($sz_tiny) should be smaller than balanced ($sz_bal)"; fi
if [ "$sz_bal" -lt "$sz_best" ]; then ok; else bad "balanced ($sz_bal) should be smaller than best ($sz_best)"; fi
if [ "$sz_loss" -gt "$sz_best" ]; then ok; else bad "lossless ($sz_loss) should be larger than best ($sz_best)"; fi
run_capture "$FIX/sample.png" -o "$TMP/presets/lossless_png.webp" -p lossless --quiet
assert_eq "$RC" "0" "lossless png exit 0"
if python3 - "$FIX/sample.png" "$TMP/presets/lossless_png.webp" <<'PY'
import sys
from PIL import Image, ImageChops
a = Image.open(sys.argv[1]).convert('RGB')
b = Image.open(sys.argv[2]).convert('RGB')
assert a.size == b.size
assert ImageChops.difference(a, b).getbbox() is None
PY
then ok; else bad "lossless output is not pixel-identical to source"; fi
run_capture "$FIX/sample.jpg" -o "$TMP/presets/q30.webp" -q 30 --quiet
assert_eq "$RC" "0" "custom quality 30 exit 0"
sz_q30=$(file_size "$TMP/presets/q30.webp")
if [ "$sz_q30" -lt "$sz_best" ]; then ok; else bad "quality 30 ($sz_q30) should be smaller than best $sz_best"; fi

echo "== resize / max width =="
run_capture "$FIX/sample.png" -o "$TMP/r100.webp" -w 100 --quiet
assert_eq "$RC" "0" "resize 100 exit 0"
assert_eq "$(img_info "$TMP/r100.webp")" "WEBP 100 75 0" "resize maintains aspect ratio"
run_capture "$FIX/sample.png" -o "$TMP/r5000.webp" --resize 5000 --quiet
assert_eq "$RC" "0" "resize 5000 exit 0"
assert_eq "$(img_info "$TMP/r5000.webp")" "WEBP 320 240 0" "no upscaling when width larger than source"

echo "== overwrite protection and force =="
mkdir -p "$TMP/ow"
cp "$FIX/sample.png" "$TMP/ow/x.png"
run_capture "$TMP/ow/x.png" --no-color
assert_eq "$RC" "0" "first conversion exit 0"
run_capture "$TMP/ow/x.png" --no-color
assert_eq "$RC" "0" "second run exit 0 (skipped)"
assert_contains "$OUT" "skipped (exists; use --force)" "existing output skipped"
run_capture "$TMP/ow/x.png" --force --no-color
assert_eq "$RC" "0" "force run exit 0"
assert_contains "$OUT" "1 converted" "force overwrites"

echo "== folder batch, nesting, collisions, filters =="
B="$TMP/batch"
mkdir -p "$B/nested/deep"
cp "$FIX/sample.png" "$B/photo.png"
cp "$FIX/sample.jpg" "$B/photo.jpg"
cp "$FIX/sample.gif" "$B/nested/pic.gif"
cp "$FIX/sample.bmp" "$B/nested/deep/deep.bmp"
printf 'not an image\n' > "$B/note.txt"
mkdir -p "$B/empty_dir"
run_capture "$B" --no-color
assert_eq "$RC" "0" "batch exit 0"
assert_contains "$OUT" "4 converted" "batch summary 4 converted"
assert_file "$TMP/batch_webp/photo.webp" "batch output photo.webp"
assert_file "$TMP/batch_webp/photo-2.webp" "batch collision resolved photo-2.webp"
assert_file "$TMP/batch_webp/nested/pic.webp" "batch nested mirrored"
assert_file "$TMP/batch_webp/nested/deep/deep.webp" "batch deep nested mirrored"
assert_no_file "$TMP/batch_webp/note.webp" "non-image ignored"
cnt=$(find "$TMP/batch_webp" -type f | wc -l | tr -d ' ')
assert_eq "$cnt" "4" "batch output file count"

mkdir -p "$TMP/batchout/sub"
cp "$FIX/sample.png" "$TMP/batchout/top.png"
cp "$FIX/sample.jpg" "$TMP/batchout/sub/sub.jpg"
run_capture "$TMP/batchout" -o "$TMP/custom_out" --quiet
assert_eq "$RC" "0" "batch custom output exit 0"
assert_file "$TMP/custom_out/top.webp" "custom output top"
assert_file "$TMP/custom_out/sub/sub.webp" "custom output sub mirrored"

mkdir -p "$TMP/flat/sub"
cp "$FIX/sample.gif" "$TMP/flat/top.gif"
cp "$FIX/sample.png" "$TMP/flat/sub/nested.png"
run_capture "$TMP/flat" --no-recursive --no-color
assert_eq "$RC" "0" "no-recursive exit 0"
assert_contains "$OUT" "1 converted" "no-recursive converts only top"
assert_file "$TMP/flat_webp/top.webp" "no-recursive top output"
assert_no_file "$TMP/flat_webp/sub/nested.webp" "no-recursive ignores subfolder"

mkdir -p "$TMP/inside"
cp "$FIX/sample.png" "$TMP/inside/a.png"
run_capture "$TMP/inside" -o "$TMP/inside/out" --quiet
assert_eq "$RC" "0" "output inside input first run exit 0"
run_capture "$TMP/inside" -o "$TMP/inside/out" --no-color
assert_eq "$RC" "0" "output inside input second run exit 0"
assert_contains "$OUT" "0 converted, 1 skipped" "output dir excluded from scan"
assert_no_file "$TMP/inside/out/out/a.webp" "no nested output recursion"

echo "== dry run =="
mkdir -p "$TMP/dry"
cp "$FIX/sample.gif" "$TMP/dry/anim.gif"
run_capture "$TMP/dry" --dry-run --no-color
assert_eq "$RC" "0" "dry run exit 0"
assert_contains "$OUT" "would convert" "dry run message"
assert_contains "$OUT" "1 planned" "dry run summary"
assert_no_file "$TMP/dry_webp" "dry run does not create output dir"

echo "== JSON mode =="
mkdir -p "$TMP/json"
cp "$FIX/sample.jpg" "$TMP/json/in.jpg"
"$BIN" "$TMP/json/in.jpg" -o "$TMP/json/out.webp" --json > "$TMP/json/report.json"
assert_eq "$?" "0" "json conversion exit 0"
if python3 - "$TMP/json/report.json" "$TMP/json/in.jpg" "$TMP/json/out.webp" <<'PY'
import json, os, sys
rep = json.load(open(sys.argv[1]))
src, dst = sys.argv[2], sys.argv[3]
assert rep["tool"] == "cluster-image-to-webp"
assert rep["version"] == "1.0.0"
assert rep["ok"] is True
assert rep["dry_run"] is False
assert rep["settings"]["preset"] == "balanced"
assert rep["settings"]["quality"] == 80
assert rep["settings"]["method"] == 4
assert rep["settings"]["lossless"] is False
s = rep["summary"]
assert s["total"] == 1 and s["converted"] == 1 and s["failed"] == 0
assert s["input_bytes"] == os.path.getsize(src)
assert s["output_bytes"] == os.path.getsize(dst)
assert s["saved_bytes"] == s["input_bytes"] - s["output_bytes"]
assert s["saved_percent"] == int(s["saved_bytes"] * 100 / s["input_bytes"])
assert len(rep["files"]) == 1
f = rep["files"][0]
assert f["input"] == os.path.realpath(src)
assert f["output"] == os.path.realpath(dst)
assert f["format"] == "JPEG" and f["width"] == 400 and f["height"] == 300
assert f["status"] == "converted"
assert f["output_bytes"] == os.path.getsize(dst)
PY
then ok; else bad "json report content validation"; fi

printf 'not an image\n' > "$TMP/json/bad.png"
"$BIN" "$TMP/json/bad.png" --json > "$TMP/json/bad.json"
assert_eq "$?" "1" "json failure exit 1"
if python3 - "$TMP/json/bad.json" <<'PY'
import json, sys
rep = json.load(open(sys.argv[1]))
assert rep["ok"] is False
assert rep["summary"]["failed"] == 1
assert rep["files"][0]["status"] == "failed"
assert rep["files"][0]["error"] != ""
PY
then ok; else bad "json failure report validation"; fi
assert_no_file "$TMP/json/bad.webp" "failed conversion leaves no partial output"

echo "== errors and exit codes =="
run_capture "$TMP/does-not-exist.png" --no-color
assert_eq "$RC" "1" "missing input exit 1"
assert_contains "$OUT" "input not found" "missing input message"
run_capture "$FIX/sample.png" --quality 999
assert_eq "$RC" "2" "quality out of range exit 2"
run_capture "$FIX/sample.png" --method 9
assert_eq "$RC" "2" "method out of range exit 2"
run_capture "$FIX/sample.png" --preset ultra
assert_eq "$RC" "2" "unknown preset exit 2"
run_capture "$FIX/sample.png" --unknown-flag
assert_eq "$RC" "2" "unknown flag exit 2"
run_capture --json
assert_eq "$RC" "2" "json without input exit 2"
mkdir -p "$TMP/self"
cp "$FIX/sample.webp" "$TMP/self/same.webp"
run_capture "$TMP/self/same.webp" -o "$TMP/self/same.webp" --force --no-color
assert_eq "$RC" "1" "refuse to overwrite input"
assert_contains "$OUT" "overwrite the input" "overwrite input message"
printf 'broken\n' > "$TMP/broken.png"
run_capture "$TMP/broken.png" -o "$TMP/broken.webp" --no-color
assert_eq "$RC" "1" "corrupt image exit 1"
assert_contains "$OUT" "FAILED" "corrupt image message"
assert_no_file "$TMP/broken.webp" "corrupt image no partial output"

echo "== output extension auto-added =="
mkdir -p "$TMP/noext"
cp "$FIX/sample.png" "$TMP/noext/pic.png"
run_capture "$TMP/noext/pic.png" -o "$TMP/noext/my-output" --quiet
assert_eq "$RC" "0" "output without extension exit 0"
assert_file "$TMP/noext/my-output.webp" "output without extension gets .webp appended"
assert_no_file "$TMP/noext/my-output" "raw extensionless output not created"
assert_eq "$(img_info "$TMP/noext/my-output.webp")" "WEBP 320 240 0" "extensionless output valid webp"
run_capture "$TMP/noext/pic.png" -o "$TMP/noext/converted.jpg" --quiet
assert_eq "$RC" "0" "output with other image ext exit 0"
assert_file "$TMP/noext/converted.webp" "other image ext replaced with .webp"
assert_no_file "$TMP/noext/converted.jpg" "non-webp extension output not created"
run_capture "$TMP/noext/pic.png" -o "$TMP/noext/kept.WEBP" --quiet
assert_eq "$RC" "0" "output with uppercase WEBP exit 0"
assert_file "$TMP/noext/kept.WEBP" "existing .webp extension preserved"

echo "== default .webp input name =="
mkdir -p "$TMP/webpin"
cp "$FIX/sample.webp" "$TMP/webpin/sample.webp"
run_capture "$TMP/webpin/sample.webp" --quiet
assert_eq "$RC" "0" "webp input conversion exit 0"
assert_file "$TMP/webpin/sample-optimized.webp" "webp input gets -optimized suffix"
assert_file "$TMP/webpin/sample.webp" "source webp preserved"

echo "== filenames with spaces and apostrophes =="
mkdir -p "$TMP/space"
cp "$FIX/sample.png" "$TMP/space/My 'Photo' (test).png"
run_capture "$TMP/space/My 'Photo' (test).png" --quiet
assert_eq "$RC" "0" "spaced filename exit 0"
assert_file "$TMP/space/My 'Photo' (test).webp" "spaced filename output"
assert_eq "$(img_info "$TMP/space/My 'Photo' (test).webp")" "WEBP 320 240 0" "spaced filename output valid"

echo "== quiet and no-color =="
mkdir -p "$TMP/quiet"
cp "$FIX/sample.png" "$TMP/quiet/q.png"
run_capture "$TMP/quiet/q.png" --quiet
assert_eq "$RC" "0" "quiet exit 0"
assert_eq "$OUT" "" "quiet prints nothing on success"
assert_file "$TMP/quiet/q.webp" "quiet still converts"
run_capture "$FIX/sample.png" -o "$TMP/nocolor.webp" --no-color --force
assert_not_contains "$OUT" "$(printf '\033')" "no-color emits no ANSI escapes"

echo "== interactive wizard (piped stdin) =="
mkdir -p "$TMP/inter"
cp "$FIX/sample.png" "$TMP/inter/pic.png"
printf '%s\n5\n120\n\nn\n' "$TMP/inter/pic.png" | "$BIN" --no-color > "$TMP/inter/out.txt" 2>&1
assert_eq "$?" "0" "interactive single exit 0"
assert_contains "$(cat "$TMP/inter/out.txt")" "Selected: small" "interactive preset applied"
assert_file "$TMP/inter/pic.webp" "interactive single output"
assert_eq "$(img_info "$TMP/inter/pic.webp")" "WEBP 120 90 0" "interactive resize applied"

mkdir -p "$TMP/iwdir"
cp "$FIX/sample.jpg" "$TMP/iwdir/a.jpg"
cp "$FIX/sample.gif" "$TMP/iwdir/b.gif"
printf '%s\nq72\n0\n\ny\n' "$TMP/iwdir" | "$BIN" --no-color > "$TMP/iwdir/out.txt" 2>&1
assert_eq "$?" "0" "interactive folder exit 0"
assert_contains "$(cat "$TMP/iwdir/out.txt")" "custom quality=72" "interactive custom quality"
assert_file "$TMP/iwdir_webp/a.webp" "interactive folder a.webp"
assert_file "$TMP/iwdir_webp/b.webp" "interactive folder b.webp"

echo
echo "CLI TESTS: $PASS passed, $FAIL failed"
if [ "$FAIL" -ne 0 ]; then
    exit 1
fi
exit 0
